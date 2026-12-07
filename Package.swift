// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Shotbox",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ShotboxCore", targets: ["ShotboxCore"]),
        .executable(name: "Shotbox", targets: ["Shotbox"]),
    ],
    targets: [
        // No UI. Folder detection, screenshot filter, watcher, the newest-20 list and file actions.
        .target(name: "ShotboxCore"),
        // The menu bar app: panel, toast, hotkey, settings, first run. AppKit + SwiftUI.
        // Swift 5 language mode: AppKit/Carbon/QuickLook callbacks aren't Sendable-annotated yet.
        .executableTarget(
            name: "Shotbox",
            dependencies: ["ShotboxCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "ShotboxCoreTests", dependencies: ["ShotboxCore"]),
    ]
)
