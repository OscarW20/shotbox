#if os(macOS)
import AppKit
import Observation
import ShotboxCore

/// Shared state and actions for the panel, toast and settings. One instance, owned by AppDelegate.
@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let prefs: Preferences
    let library: ScreenshotLibrary

    /// First scan finished (the panel shows placeholders until then).
    var loaded = false
    /// A shot landed since the panel was last opened (menu bar dot).
    var hasNewShot = false

    // Panel UI state
    var selection: URL?
    var copiedID: URL?
    var renamingID: URL?
    var renameError: String?
    var vanishedID: URL?
    /// Why the last Undo failed, shown in the footer. Cleared on the next trash or a successful retry.
    var undoError: String?
    /// The shortcut couldn't be registered (another app owns it).
    var hotKeyConflict = false

    // Wired up by AppDelegate.
    @ObservationIgnored var openSettings: () -> Void = {}
    @ObservationIgnored var closePanel: () -> Void = {}
    @ObservationIgnored var showToast: (Screenshot) -> Void = { _ in }
    @ObservationIgnored var onHasNewShotChange: () -> Void = {}

    @ObservationIgnored private var undoTask: Task<Void, Never>?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?

    init(prefs: Preferences) {
        self.prefs = prefs
        library = ScreenshotLibrary(folder: ScreenshotFolder.resolve(customFolder: prefs.customFolder))
        library.onNewScreenshot = { [weak self] shot in self?.handleNew(shot) }
    }

    func start() async {
        await library.start()
        loaded = true
    }

    // MARK: New screenshots

    private func handleNew(_ shot: Screenshot) {
        if prefs.autoCopy { Clipboard.copy(shot.url) }
        if prefs.showToast { showToast(shot) }
        hasNewShot = true
        onHasNewShotChange()
    }

    // MARK: Actions (shared by tiles, keyboard, toast)

    @discardableResult
    func copy(_ shot: Screenshot) -> Bool {
        guard Clipboard.copy(shot.url) else {
            vanishedID = shot.id
            return false
        }
        copiedID = shot.id
        Announce.say("Copied")
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, self?.copiedID == shot.id else { return }
            self?.copiedID = nil
        }
        return true
    }

    func reveal(_ shot: Screenshot) {
        NSWorkspace.shared.activateFileViewerSelecting([shot.url])
        closePanel()
    }

    func quickLook(_ shot: Screenshot) { QuickLook.shared.toggle(shot.url) }

    func beginRename(_ shot: Screenshot) {
        renameError = nil
        renamingID = shot.id
        selection = shot.id
    }

    func cancelRename() {
        renamingID = nil
        renameError = nil
    }

    /// True when done (saved or unchanged); false keeps the field open with `renameError`.
    @discardableResult
    func commitRename(_ shot: Screenshot, to name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == shot.name { cancelRename(); return true }
        do {
            let renamed = try library.rename(shot, to: trimmed)
            if selection == shot.id { selection = renamed.id }
            cancelRename()
            return true
        } catch {
            renameError = error.localizedDescription
            return false
        }
    }

    func trash(_ shot: Screenshot) {
        let shots = library.shots
        let index = shots.firstIndex(of: shot)
        do {
            try library.moveToTrash(shot)
        } catch {
            NSSound.beep()
            return
        }
        // Keep a sensible selection: the next tile, or the previous one at the end.
        if selection == shot.id, let index {
            let rest = library.shots
            selection = rest.isEmpty ? nil : rest[min(index, rest.count - 1)].id
        }
        undoError = nil
        Announce.say("Moved to Trash")
        scheduleUndoClear()
    }

    /// Puts the last trashed shot back. On failure the pending Undo is left as the library leaves it
    /// (kept when a retry can work), the error is shown, and the bar stays up for another 5 s.
    func undoTrash() {
        undoTask?.cancel()
        do {
            if let restored = try library.undoTrash() {
                selection = restored.id
                Announce.say("Put back")
            }
            undoError = nil
            library.clearUndo()
        } catch {
            undoError = "Couldn't put it back. \(error.localizedDescription)"
            Announce.say(undoError ?? "")
            NSSound.beep()
            scheduleUndoClear()
        }
    }

    private func scheduleUndoClear() {
        undoTask?.cancel()
        let pending = library.pendingUndo
        undoTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self, self.library.pendingUndo == pending else { return }
            self.library.clearUndo()
            self.undoError = nil
        }
    }

    // MARK: Folder

    var folderIsSystem: Bool { prefs.customFolder == nil }

    func setCustomFolder(_ url: URL?) async {
        prefs.customFolderPath = url?.standardizedFileURL.path
        await library.setFolder(ScreenshotFolder.resolve(customFolder: prefs.customFolder))
    }

    func chooseFolder() async {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Use Folder"
        panel.message = "Choose the folder your screenshots are saved in."
        panel.directoryURL = library.folder
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Picking the macOS folder itself means "follow macOS".
        let isSystem = url.standardizedFileURL == ScreenshotFolder.systemLocation().standardizedFileURL
        await setCustomFolder(isSystem ? nil : url)
    }
}
#endif
