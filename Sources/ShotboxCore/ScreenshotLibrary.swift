import Foundation
import Observation

/// The newest-N screenshots in the watched folder, kept up to date, plus rename / Trash / Undo.
/// Observe `shots` and `status` from SwiftUI. All work happens on the main actor; the folder
/// scan itself runs off the main thread.
@MainActor
@Observable
public final class ScreenshotLibrary {
    public static let defaultLimit = 20

    /// Newest first, at most `limit`.
    public private(set) var shots: [Screenshot] = []
    public private(set) var folder: URL
    public private(set) var status: ScreenshotFolder.Status = .ok
    /// The last shot moved to the Trash, while it can still be undone.
    public private(set) var pendingUndo: TrashedScreenshot?

    public let limit: Int
    /// Called once per screenshot that appears after the library started (for the toast / auto-copy).
    /// Renames done through the library and files that already existed don't trigger it.
    @ObservationIgnored public var onNewScreenshot: ((Screenshot) -> Void)?

    @ObservationIgnored private var filter: ScreenshotFilter
    @ObservationIgnored private let fileManager: FileManager
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var known: Set<URL> = []
    @ObservationIgnored private var knownIDs: Set<FileID> = []
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private let retryInterval: TimeInterval
    @ObservationIgnored private let markFile: @Sendable (URL) -> Bool
    @ObservationIgnored private let renamedStore: RenamedScreenshotStore
    @ObservationIgnored private var newestSeen: Date = .distantPast
    @ObservationIgnored private var hasLoaded = false
    @ObservationIgnored private var scanGeneration = 0
    @ObservationIgnored private let debounce: TimeInterval

    public convenience init(folder: URL, limit: Int = ScreenshotLibrary.defaultLimit,
                filter: ScreenshotFilter = ScreenshotFilter(),
                fileManager: FileManager = .default, debounce: TimeInterval = 0.2,
                retryInterval: TimeInterval = 2, defaults: UserDefaults = .standard) {
        self.init(folder: folder, limit: limit, filter: filter, fileManager: fileManager, debounce: debounce,
                  retryInterval: retryInterval, defaults: defaults, markFile: ScreenshotMark.set(on:))
    }

    init(folder: URL, limit: Int, filter: ScreenshotFilter, fileManager: FileManager, debounce: TimeInterval,
         retryInterval: TimeInterval, defaults: UserDefaults, markFile: @escaping @Sendable (URL) -> Bool) {
        self.markFile = markFile
        self.renamedStore = RenamedScreenshotStore(defaults: defaults)
        self.retryInterval = retryInterval
        self.folder = folder.standardizedFileURL
        self.limit = limit
        self.filter = filter
        self.fileManager = fileManager
        self.debounce = debounce
    }

    // MARK: Lifecycle

    /// Loads the folder and starts watching it. Safe to call again.
    public func start() async {
        startWatching()
        await reload()
    }

    public func stop() {
        watcher?.stop()
        watcher = nil
        retryTask?.cancel()
        retryTask = nil
    }

    /// Switches to another folder (from Settings). Existing shots there don't count as new.
    public func setFolder(_ newFolder: URL) async {
        stop()
        folder = newFolder.standardizedFileURL
        shots = []
        known = []
        knownIDs = []
        newestSeen = .distantPast
        hasLoaded = false
        pendingUndo = nil
        await start()
    }

    /// Re-reads the folder. Called by the watcher; call it yourself after the app wakes or regains access.
    public func reload() async {
        scanGeneration += 1
        let generation = scanGeneration
        let folder = self.folder, filter = self.filter, limit = self.limit, alsoAccept = knownIDs.union(renamedStore.ids)
        let status = ScreenshotFolder.status(of: folder)
        let result = status == .ok
            ? await Task.detached {
                try? FolderScanner.scan(folder: folder, filter: filter, limit: limit, alsoAccept: alsoAccept)
            }.value
            : nil
        guard generation == scanGeneration, folder == self.folder else { return } // a newer scan won
        self.status = result == nil && status == .ok ? .noAccess : status

        // The folder was deleted, renamed away or replaced: drop the old watcher and re-arm on the
        // current folder once it's there. While it's missing, check again every few seconds.
        if let watcher, !watcher.isWatchingCurrentFolder {
            watcher.stop()
            self.watcher = nil
        }
        if self.status == .ok, watcher == nil { startWatching() }
        if self.status == .missing { scheduleRetry() } else { retryTask?.cancel(); retryTask = nil }

        if let result { knownIDs = result.ids }
        apply(result?.shots ?? [])
    }

    private func scheduleRetry() {
        guard retryTask == nil else { return }
        let interval = retryInterval
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.retryTask = nil
            await self.reload()
        }
    }

    private func startWatching() {
        let watcher = FolderWatcher(folder: folder, debounce: debounce) { [weak self] in
            Task { await self?.reload() }
        }
        self.watcher = watcher.start() ? watcher : nil
    }

    private func apply(_ newShots: [Screenshot]) {
        if hasLoaded {
            let previousNewest = newestSeen
            let fresh = newShots
                .filter { !known.contains($0.url) && $0.createdAt > previousNewest }
                .sorted { $0.createdAt < $1.createdAt }
            for shot in fresh { onNewScreenshot?(shot) }
        }
        hasLoaded = true
        shots = newShots
        known.formUnion(newShots.map(\.url))
        if let newest = newShots.first?.createdAt, newest > newestSeen { newestSeen = newest }
    }

    // MARK: Actions

    public enum ActionError: LocalizedError, Equatable {
        case invalidName
        case nameTaken(String)
        case notFound
        case failed(String)

        public var errorDescription: String? {
            switch self {
            case .invalidName: "That name can't be used for a file."
            case .nameTaken(let name): "There's already a file called “\(name)”."
            case .notFound: "The screenshot isn't there any more."
            case .failed(let message): message
            }
        }
    }

    /// Renames the file on disk, keeping its extension. Returns the renamed shot.
    @discardableResult
    public func rename(_ shot: Screenshot, to newName: String) throws -> Screenshot {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("."), !trimmed.contains("/"), !trimmed.contains(":"),
              trimmed != "..", trimmed.utf8.count <= 250 else { throw ActionError.invalidName }
        guard fileManager.fileExists(atPath: shot.url.path) else { throw ActionError.notFound }
        let ext = shot.url.pathExtension
        let target = shot.url.deletingLastPathComponent()
            .appendingPathComponent(ext.isEmpty ? trimmed : "\(trimmed).\(ext)").standardizedFileURL
        if target == shot.url { return shot }
        // Allow changing only the case of the name on a case-insensitive volume.
        let caseOnly = target.path.lowercased() == shot.url.path.lowercased()
        if !caseOnly, fileManager.fileExists(atPath: target.path) {
            throw ActionError.nameTaken(target.lastPathComponent)
        }
        do { try fileManager.moveItem(at: shot.url, to: target) }
        catch { throw ActionError.failed(error.localizedDescription) }
        // Keep it counting as a screenshot under any name, across relaunches: tag the file, and if the
        // volume won't take the tag, remember its file ID instead.
        let id = FileID(path: target.path)
        if let id { knownIDs.insert(id) }
        if !markFile(target), let id { renamedStore.remember(id) }
        let renamed = Screenshot(url: target, createdAt: shot.createdAt)
        known.insert(target)
        if let index = shots.firstIndex(of: shot) { shots[index] = renamed }
        return renamed
    }

    /// Moves the file to the Trash and removes it from the list. Undo with `undoTrash()`.
    /// Only the most recent Trash can be undone; the UI drops it after 5 s with `clearUndo()`.
    public func moveToTrash(_ shot: Screenshot) throws {
        guard fileManager.fileExists(atPath: shot.url.path) else {
            shots.removeAll { $0 == shot }
            throw ActionError.notFound
        }
        var trashed: NSURL?
        do { try fileManager.trashItem(at: shot.url, resultingItemURL: &trashed) }
        catch { throw ActionError.failed(error.localizedDescription) }
        shots.removeAll { $0 == shot }
        pendingUndo = TrashedScreenshot(original: shot, trashURL: (trashed as URL?) ?? shot.url)
    }

    /// Puts the last trashed shot back where it was. Returns it, or nil if there's nothing to undo.
    /// On `.failed` the pending undo is kept so the user can try again; on `.notFound` (the file is
    /// gone from the Trash) it's cleared, since a retry can't work.
    @discardableResult
    public func undoTrash() throws -> Screenshot? {
        guard let pending = pendingUndo else { return nil }
        guard fileManager.fileExists(atPath: pending.trashURL.path) else {
            pendingUndo = nil
            throw ActionError.notFound
        }
        var target = pending.original.url
        if fileManager.fileExists(atPath: target.path) {
            // Something took its name meanwhile: restore as "name 2.png".
            let base = pending.original.name, ext = target.pathExtension, dir = target.deletingLastPathComponent()
            var n = 2
            repeat {
                target = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
                n += 1
            } while fileManager.fileExists(atPath: target.path)
        }
        do { try fileManager.moveItem(at: pending.trashURL, to: target) }
        catch { throw ActionError.failed(error.localizedDescription) } // pendingUndo kept for a retry
        pendingUndo = nil
        let restored = Screenshot(url: target, createdAt: pending.original.createdAt)
        known.insert(restored.url)
        if let id = FileID(path: target.path) { knownIDs.insert(id) }
        if restored.url.deletingLastPathComponent().standardizedFileURL == folder {
            shots = Array((shots.filter { $0.url != restored.url } + [restored]).sortedNewestFirst().prefix(limit))
        }
        return restored
    }

    /// Forget the pending undo (the 5 s Undo bar went away). The file stays in the Trash.
    public func clearUndo() { pendingUndo = nil }
}

/// A screenshot that was moved to the Trash by Shotbox.
public struct TrashedScreenshot: Equatable, Sendable {
    public let original: Screenshot
    public let trashURL: URL
}
