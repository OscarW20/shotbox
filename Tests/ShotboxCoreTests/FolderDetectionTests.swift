import Foundation
import Testing
@testable import ShotboxCore

@Suite struct FolderDetectionTests {
    let home = URL(fileURLWithPath: "/Users/test", isDirectory: true)

    func reader(_ values: [String: String]) -> ScreenshotFolder.PreferenceReader {
        { key, domain in domain == "com.apple.screencapture" ? values[key] : nil }
    }

    @Test func defaultsToDesktopWhenUnset() {
        #expect(ScreenshotFolder.systemLocation(read: reader([:]), home: home).path == "/Users/test/Desktop")
    }

    @Test func emptyOrRelativeFallsBackToDesktop() {
        #expect(ScreenshotFolder.systemLocation(read: reader(["location": "  "]), home: home).path == "/Users/test/Desktop")
        #expect(ScreenshotFolder.systemLocation(read: reader(["location": "Pictures"]), home: home).path == "/Users/test/Desktop")
    }

    @Test func expandsTilde() {
        let url = ScreenshotFolder.systemLocation(read: reader(["location": "~/Desktop/screenshots"]), home: home)
        #expect(url.path == "/Users/test/Desktop/screenshots")
    }

    @Test func absolutePathKept() {
        let url = ScreenshotFolder.systemLocation(read: reader(["location": "/Volumes/Shots/"]), home: home)
        #expect(url.path == "/Volumes/Shots")
    }

    @Test func customFolderWins() {
        let custom = URL(fileURLWithPath: "/tmp/mine")
        let url = ScreenshotFolder.resolve(customFolder: custom, read: reader(["location": "/elsewhere"]), home: home)
        #expect(url.path == "/tmp/mine")
        #expect(ScreenshotFolder.resolve(customFolder: nil, read: reader(["location": "/elsewhere"]), home: home).path == "/elsewhere")
    }

    @Test func namePrefix() {
        #expect(ScreenshotFolder.systemNamePrefix(read: reader([:])) == nil)
        #expect(ScreenshotFolder.systemNamePrefix(read: reader(["name": "Shot"])) == "Shot")
    }

    @Test func displayPath() {
        #expect(ScreenshotFolder.displayPath(URL(fileURLWithPath: "/Users/test/Desktop"), home: home) == "~/Desktop")
        #expect(ScreenshotFolder.displayPath(URL(fileURLWithPath: "/Users/testing"), home: home) == "/Users/testing")
        #expect(ScreenshotFolder.displayPath(URL(fileURLWithPath: "/Volumes/X"), home: home) == "/Volumes/X")
    }

    @Test func status() throws {
        let tmp = try TempFolder()
        #expect(ScreenshotFolder.status(of: tmp.url) == .ok)
        #expect(ScreenshotFolder.status(of: tmp.url.appendingPathComponent("nope")) == .missing)
        let file = try tmp.add("x.png")
        #expect(ScreenshotFolder.status(of: file) == .missing)
    }
}
