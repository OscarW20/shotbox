#if os(macOS)
import AppKit
import Carbon.HIToolbox
import Observation

/// A global shortcut: Carbon key code + Carbon modifier mask, plus the key's label for display.
struct KeyCombo: Equatable, Codable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var key: String

    static let `default` = KeyCombo(keyCode: UInt32(kVK_ANSI_S),
                                    carbonModifiers: UInt32(optionKey | shiftKey), key: "S")

    /// "⌥⇧S", in the standard macOS modifier order.
    var display: String {
        var s = ""
        if carbonModifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + key
    }

    /// From a key-down event while recording. Nil unless ⌃, ⌥ or ⌘ is held (a bare letter can't be global).
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        guard mods & UInt32(controlKey | optionKey | cmdKey) != 0 else { return nil }
        self.keyCode = UInt32(event.keyCode)
        self.carbonModifiers = mods
        self.key = KeyCombo.label(for: event)
    }

    init(keyCode: UInt32, carbonModifiers: UInt32, key: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.key = key
    }

    private static func label(for event: NSEvent) -> String {
        switch Int(event.keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_F1...kVK_F20:
            let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                         kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
            if let i = fKeys.firstIndex(of: Int(event.keyCode)) { return "F\(i + 1)" }
            return "?"
        default:
            return (event.charactersIgnoringModifiers ?? "?").uppercased()
        }
    }
}

/// Settings, stored in UserDefaults. Changes apply immediately (no Save button).
@MainActor
@Observable
final class Preferences {
    @ObservationIgnored private let defaults = UserDefaults.standard

    var customFolderPath: String? { didSet { defaults.set(customFolderPath, forKey: Keys.customFolder) } }
    var hotKey: KeyCombo {
        didSet { defaults.set(try? JSONEncoder().encode(hotKey), forKey: Keys.hotKey) }
    }
    var showToast: Bool { didSet { defaults.set(showToast, forKey: Keys.showToast) } }
    var autoCopy: Bool { didSet { defaults.set(autoCopy, forKey: Keys.autoCopy) } }
    var onboardingDone: Bool { didSet { defaults.set(onboardingDone, forKey: Keys.onboardingDone) } }
    /// The footer hint hides after 10 opens.
    var panelOpens: Int { didSet { defaults.set(panelOpens, forKey: Keys.panelOpens) } }

    var customFolder: URL? {
        customFolderPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    init() {
        defaults.register(defaults: [Keys.showToast: true, Keys.autoCopy: false])
        customFolderPath = defaults.string(forKey: Keys.customFolder)
        if let data = defaults.data(forKey: Keys.hotKey),
           let combo = try? JSONDecoder().decode(KeyCombo.self, from: data) {
            hotKey = combo
        } else {
            hotKey = .default
        }
        showToast = defaults.bool(forKey: Keys.showToast)
        autoCopy = defaults.bool(forKey: Keys.autoCopy)
        onboardingDone = defaults.bool(forKey: Keys.onboardingDone)
        panelOpens = defaults.integer(forKey: Keys.panelOpens)
    }

    private enum Keys {
        static let customFolder = "customFolderPath"
        static let hotKey = "hotKey"
        static let showToast = "showToast"
        static let autoCopy = "autoCopy"
        static let onboardingDone = "onboardingDone"
        static let panelOpens = "panelOpens"
    }
}

/// Whether macOS's own floating thumbnail is on (`com.apple.screencapture show-thumbnail`, default on).
enum SystemThumbnail {
    static var isOn: Bool {
        let value = CFPreferencesCopyAppValue("show-thumbnail" as CFString, "com.apple.screencapture" as CFString)
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        return true
    }

    /// Opens the Screenshot app (same as ⌘⇧5), where Options → Show Floating Thumbnail lives.
    static func openOptions() {
        let app = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
        NSWorkspace.shared.openApplication(at: app, configuration: .init())
    }
}
#endif
