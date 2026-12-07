#if os(macOS)
import AppKit
import Carbon.HIToolbox
import ShotboxCore
import SwiftUI

/// DESIGN.md §5: one grouped page, changes apply immediately.
struct SettingsView: View {
    @Bindable var model: AppModel
    @Bindable var prefs: Preferences
    @State private var openAtLogin = LoginItem.isEnabled

    var body: some View {
        Form {
            Section("General") {
                LabeledContent("Screenshot folder") {
                    VStack(alignment: .trailing, spacing: T.xs) {
                        HStack {
                            Text(ScreenshotFolder.displayPath(model.library.folder))
                                .lineLimit(1).truncationMode(.middle)
                                .foregroundStyle(model.library.status == .ok ? .primary : Color.red)
                            Button("Change…") { Task { await model.chooseFolder() } }
                        }
                        folderHelp
                    }
                }
                LabeledContent("Shortcut") {
                    ShortcutRecorder(model: model, prefs: prefs)
                }
                Toggle("Open at login", isOn: $openAtLogin)
                    .disabled(!LoginItem.isAvailable)
                    .onChange(of: openAtLogin) { _, on in
                        LoginItem.set(on)
                        openAtLogin = LoginItem.isEnabled
                    }
                if !LoginItem.isAvailable {
                    Text("Available when Shotbox runs from Shotbox.app.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("New screenshots") {
                Toggle(isOn: $prefs.showToast) {
                    Text("Show \u{201C}just taken\u{201D} thumbnail")
                    Text("Stays in the corner until you use or close it.")
                }
                Toggle(isOn: $prefs.autoCopy) {
                    Text("Auto-copy new screenshots")
                    Text("Puts each new screenshot on the clipboard, so ⌘V just works. Works even when the thumbnail is off.")
                }
            }
            Section("About") {
                Text("Shotbox \(appVersion) · Everything stays on your Mac.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { openAtLogin = LoginItem.isEnabled }
    }

    @ViewBuilder private var folderHelp: some View {
        let system = ScreenshotFolder.systemLocation()
        if model.library.status == .missing {
            Text("This folder can't be found.").font(.caption).foregroundStyle(.red)
        } else if model.folderIsSystem || model.library.folder == system.standardizedFileURL {
            Text("Found from your macOS screenshot settings.").font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .trailing, spacing: 2) {
                Text("macOS saves screenshots to \(ScreenshotFolder.displayPath(system)). Shotbox is watching a different folder.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                Button("Use macOS folder") { Task { await model.setCustomFolder(nil) } }
                    .buttonStyle(.link).font(.caption)
            }
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
}

/// Click, then press keys. States: idle, recording, conflict (old shortcut kept).
struct ShortcutRecorder: View {
    let model: AppModel
    @Bindable var prefs: Preferences
    @State private var recording = false
    @State private var conflict: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .trailing, spacing: T.xs) {
            HStack {
                Button(action: toggleRecording) {
                    Text(recording ? "Type shortcut…" : prefs.hotKey.display)
                        .monospacedDigit()
                        .frame(minWidth: 96)
                        .padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(recording ? Color.accentColor : .clear, lineWidth: 1.5))
                }
                .accessibilityLabel(recording ? "Recording shortcut. Press the new keys." : "Shortcut \(prefs.hotKey.display). Click to change.")
                Button("Reset") {
                    stop()
                    apply(.default)
                }
                .disabled(prefs.hotKey == .default)
            }
            if let conflict {
                Text(conflict).font(.caption).foregroundStyle(.red)
            } else if recording {
                Text("Press keys with ⌘, ⌥ or ⌃. Esc cancels.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .onDisappear(perform: stop)
    }

    private func toggleRecording() {
        recording ? stop() : start()
    }

    private func start() {
        conflict = nil
        recording = true
        HotKeyCenter.shared.unregister() // so pressing the current one records instead of firing
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stop()
                return nil
            }
            guard let combo = KeyCombo(event: event) else {
                NSSound.beep()
                return nil
            }
            stop(restore: false)
            apply(combo)
            return nil
        }
    }

    private func stop() { stop(restore: true) }

    private func stop(restore: Bool) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording, restore { HotKeyCenter.shared.register(prefs.hotKey) }
        recording = false
    }

    private func apply(_ combo: KeyCombo) {
        if HotKeyCenter.shared.register(combo) {
            prefs.hotKey = combo
            conflict = nil
            model.hotKeyConflict = false
        } else {
            conflict = "\(combo.display) is used by another app"
            HotKeyCenter.shared.register(prefs.hotKey)
        }
    }
}
#endif
