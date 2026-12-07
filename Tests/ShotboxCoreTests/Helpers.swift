import Foundation
@testable import ShotboxCore

/// A fresh temp folder per test, deleted afterwards.
final class TempFolder {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("shotbox-tests-\(UUID().uuidString)", isDirectory: true)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }

    /// Writes a tiny file and sets its creation date.
    @discardableResult
    func add(_ name: String, created: Date = Date()) throws -> URL {
        let file = url.appendingPathComponent(name)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: file)
        try FileManager.default.setAttributes([.creationDate: created, .modificationDate: created],
                                              ofItemAtPath: file.path)
        return file
    }
}

/// Filename-only filter, so tests don't depend on Spotlight.
let nameFilter = ScreenshotFilter(customPrefix: nil, spotlightCheck: { _ in nil })

func shotName(_ i: Int) -> String { String(format: "Screenshot 2026-12-07 at 10.%02d.00.png", i) }

/// Polls until `condition` holds or the timeout passes.
@MainActor
func waitUntil(timeout: TimeInterval = 5, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return condition()
}

/// A UserDefaults suite of its own, so tests never touch real settings.
func scratchDefaults() -> UserDefaults {
    let name = "shotbox-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

/// FileManager whose next `moveItem` fails, to test error paths.
final class FlakyFileManager: FileManager, @unchecked Sendable {
    var failNextMove = false
    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if failNextMove {
            failNextMove = false
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }
}
