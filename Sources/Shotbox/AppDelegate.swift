#if os(macOS)
import AppKit
import ShotboxCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let prefs = Preferences()
    private lazy var model = AppModel(prefs: prefs)
    private var panel: PanelController!
    private var toast: ToastController!
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        panel = PanelController(model: model)
        toast = ToastController(app: model)

        model.openSettings = { [weak self] in self?.showSettings() }
        model.closePanel = { [weak self] in self?.panel.close() }
        model.showToast = { [weak self] shot in self?.toast.show(shot) }
        model.onHasNewShotChange = { [weak self] in
            guard let self else { return }
            // Opening the panel clears the dot, so a shot that lands while it's open doesn't badge.
            if self.panel.isShown { self.model.hasNewShot = false }
            self.panel.updateBadge()
        }
        toast.renameInPanel = { [weak self] shot in
            guard let self else { return }
            self.panel.show()
            self.model.beginRename(shot)
        }

        HotKeyCenter.shared.onPress = { [weak self] in self?.panel.toggle() }
        model.hotKeyConflict = !HotKeyCenter.shared.register(prefs.hotKey)

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.model.library.reload() }
        }

        if prefs.onboardingDone {
            Task {
                await model.start()
                // For testing / scripting: `open Shotbox.app --args --open-panel`.
                if CommandLine.arguments.contains("--open-panel") {
                    try? await Task.sleep(for: .seconds(1))
                    panel.show()
                }
            }
        } else {
            LoginItem.set(true) // SPEC: open at login is on by default
            showOnboarding()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Windows

    private func showSettings() {
        panel.close()
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(model: model, prefs: prefs))
            host.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: host)
            window.title = "Shotbox Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        let view = OnboardingView(model: model) { [weak self] in self?.finishOnboarding() }
        let host = NSHostingController(rootView: view)
        host.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: host)
        window.title = "Welcome to Shotbox"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        onboardingWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func finishOnboarding() {
        onboardingWindow?.delegate = nil
        onboardingWindow?.close()
        onboardingWindow = nil
        completeOnboarding()
        panel.show() // once, so you see where things are
    }

    private func completeOnboarding() {
        prefs.onboardingDone = true
        if !model.loaded { Task { await model.start() } }
    }

    // Closing the welcome window early counts as "skip": the panel shows the no-access state if needed.
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === onboardingWindow else { return }
        onboardingWindow = nil
        completeOnboarding()
    }

    // A menu bar app has no visible menu, but text fields still need ⌘A/⌘C/⌘V/⌘Z key equivalents.
    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(ClosureMenuItem("Settings…", key: ",") { [weak self] in self?.showSettings() })
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Shotbox", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }
}
#endif
