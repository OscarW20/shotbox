// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Shotbox",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ShotboxCore", targets: ["ShotboxCore"]),
    ],
    targets: [
        // No UI. Folder detection, screenshot filter, watcher, the newest-20 list and file actions.
        .target(name: "ShotboxCore"),
        .testTarget(name: "ShotboxCoreTests", dependencies: ["ShotboxCore"]),
    ]
)
