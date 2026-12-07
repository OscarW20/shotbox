#if os(macOS)
import AppKit
import Carbon.HIToolbox
import ShotboxCore
import SwiftUI

/// Borderless panel that can take keyboard focus without activating the app (so the app you were
/// in stays frontmost) and grows/shrinks from a fixed top edge.
final class FloatingPanel: NSPanel {
    var anchorTop: CGFloat?
    var keyable = true

    override var canBecomeKey: Bool { keyable }
    override var canBecomeMain: Bool { false }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        var rect = frameRect
        if let anchorTop { rect.origin.y = anchorTop - rect.height }
        super.setFrame(rect, display: flag)
    }

    static func make(keyable: Bool) -> FloatingPanel {
        let panel = FloatingPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: true)
        panel.keyable = keyable
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .utilityWindow
        return panel
    }
}

/// Menu bar icon + the Recent screenshots panel, its keyboard handling and closing rules.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let model: AppModel
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = FloatingPanel.make(keyable: true)
    private let badge = NSView()
    private var keyMonitor: Any?
    private var clickMonitor: Any?

    var isShown: Bool { panel.isVisible }

    init(model: AppModel) {
        self.model = model
        super.init()
        setUpStatusItem()
        setUpPanel()
    }

    // MARK: Status item

    private func setUpStatusItem() {
        guard let button = statusItem.button else { return }
        let image = NSImage(systemSymbolName: "photo.on.rectangle.angled", accessibilityDescription: nil)
        image?.isTemplate = true
        button.image = image
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        badge.wantsLayer = true
        badge.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        badge.layer?.cornerRadius = 3
        badge.isHidden = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 6),
            badge.heightAnchor.constraint(equalToConstant: 6),
            badge.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -2),
            badge.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -3),
        ])
        updateBadge()
    }

    func updateBadge() {
        badge.isHidden = !model.hasNewShot
        badge.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        statusItem.button?.setAccessibilityLabel(model.hasNewShot
            ? "Shotbox, recent screenshots, new screenshot" : "Shotbox, recent screenshots")
        statusItem.button?.toolTip = "Shotbox"
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showStatusMenu()
        } else {
            toggle()
        }
    }

    private func showStatusMenu() {
        close()
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem("Settings…", key: ",") { [weak self] in self?.model.openSettings() })
        menu.addItem(ClosureMenuItem("Open Screenshot Folder") { [weak self] in
            guard let self else { return }
            NSWorkspace.shared.open(self.model.library.folder)
        })
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem("Quit Shotbox", key: "q") { NSApp.terminate(nil) })
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    // MARK: Panel

    private func setUpPanel() {
        let host = NSHostingController(rootView: PanelView(model: model))
        host.sizingOptions = [.preferredContentSize]
        panel.contentViewController = host
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        panel.delegate = self
        panel.setAccessibilityLabel("Recent screenshots")
    }

    func toggle() { isShown ? close() : show() }

    func show() {
        model.hasNewShot = false
        updateBadge()
        model.prefs.panelOpens = min(model.prefs.panelOpens + 1, 1000)
        model.selection = model.library.shots.first?.id
        model.vanishedID = nil
        model.cancelRename()
        position()
        panel.makeKeyAndOrderFront(nil)
        installMonitors()
        Task { await model.library.reload() }
    }

    func close() {
        guard panel.isVisible else { return }
        model.cancelRename()
        panel.orderOut(nil)
        removeMonitors()
    }

    private func position() {
        let size = panel.contentViewController?.view.fittingSize ?? NSSize(width: T.panelWidth, height: 300)
        var top: CGFloat
        var midX: CGFloat
        var screen: NSScreen?
        let iconRect = statusItem.button.flatMap { button in
            button.window.map { $0.convertToScreen(button.convert(button.bounds, to: nil)) }
        }
        let iconScreen = iconRect.flatMap { rect in
            NSScreen.screens.first { $0.frame.contains(NSPoint(x: rect.midX, y: rect.midY)) }
        }
        if let iconRect, let iconScreen {
            top = iconRect.minY - 4
            midX = iconRect.midX
            screen = iconScreen
        } else {
            // Icon hidden (e.g. behind the notch) or not placed yet: top-right of the screen with the mouse.
            screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
            let visible = screen?.visibleFrame ?? .zero
            top = visible.maxY - 4
            midX = visible.maxX - size.width / 2 - 8
        }
        let visible = screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var x = midX - size.width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        panel.anchorTop = top
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: true)
    }

    // Close when you click or switch elsewhere, but not while Quick Look is up.
    func windowDidResignKey(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.panel.isVisible, !self.panel.isKeyWindow else { return }
            if QuickLook.shared.isVisible { return }
            if NSApp.modalWindow != nil { return }
            self.close()
        }
    }

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event) ?? event
        }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                QuickLook.shared.close()
                self?.close()
            }
        }
    }

    private func removeMonitors() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        keyMonitor = nil
        clickMonitor = nil
    }

    // MARK: Keyboard (DESIGN.md §3)

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard panel.isVisible else { return event }
        let fromQuickLook = QuickLook.shared.isVisible && event.window !== panel
        if fromQuickLook {
            // Space / Esc in Quick Look close it and hand focus back to the panel.
            if Int(event.keyCode) == kVK_Space || Int(event.keyCode) == kVK_Escape {
                QuickLook.shared.close()
                panel.makeKeyAndOrderFront(nil)
                return nil
            }
            return event
        }
        guard event.window === panel else { return event }
        if model.renamingID != nil { return event } // the rename field gets every key

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmd = flags.contains(.command)
        let shots = model.library.shots
        let current = shots.first { $0.id == model.selection } ?? shots.first

        func move(_ delta: Int) {
            guard !shots.isEmpty else { return }
            let index = current.flatMap { shots.firstIndex(of: $0) } ?? 0
            let next = index + delta
            guard shots.indices.contains(next) else { return }
            model.selection = shots[next].id
        }

        switch Int(event.keyCode) {
        case kVK_Escape: close()
        case kVK_LeftArrow: move(-1)
        case kVK_RightArrow: move(1)
        case kVK_UpArrow: move(-T.columns)
        case kVK_DownArrow: move(T.columns)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard let current else { return nil }
            cmd ? model.beginRename(current) : { model.copy(current) }()
        case kVK_Space: if let current { model.quickLook(current) }
        case kVK_F2: if let current { model.beginRename(current) }
        case kVK_Delete where cmd: if let current { model.trash(current) }
        case kVK_ANSI_C where cmd: if let current { model.copy(current) }
        case kVK_ANSI_R where cmd: if let current { model.reveal(current) }
        case kVK_ANSI_Z where cmd: if model.library.pendingUndo != nil { model.undoTrash() }
        case kVK_ANSI_Comma where cmd: model.openSettings()
        case kVK_ANSI_W where cmd: close()
        default: return event
        }
        return nil
    }
}
#endif
