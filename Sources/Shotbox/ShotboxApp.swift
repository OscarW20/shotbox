#if os(macOS)
import AppKit

/// Menu bar app: no Dock icon (LSUIElement in the bundle, .accessory here for `swift run`).
@main
@MainActor
enum ShotboxApp {
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
#endif
