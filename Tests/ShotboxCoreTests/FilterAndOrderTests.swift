import Foundation
import Testing
@testable import ShotboxCore

@Suite struct FilterTests {
    func url(_ name: String) -> URL { URL(fileURLWithPath: "/tmp/\(name)") }

    @Test func acceptsMacOSNames() {
        for name in ["Screenshot 2026-12-07 at 16.39.12.png", "Screen Shot 2020-01-02 at 9.00.00 AM.png",
                     "Screenshot 2026-12-07 at 16.39.12 (2).png", "Bildschirmfoto 2026-12-07 um 10.00.00.png",
                     "Screenshot 2026-12-07 at 16.39.12.JPG"] {
            #expect(nameFilter.isScreenshot(url(name)), "\(name)")
        }
    }

    @Test func rejectsOtherFiles() {
        for name in ["holiday.png", "Screenshot ideas.png", "Screenshot 2026-12-07.txt",
                     ".Screenshot 2026-12-07 at 16.39.12.png", "Screen Recording 2026-12-07 at 1.mov",
                     "MyScreenshot 2026.png"] {
            #expect(!nameFilter.isScreenshot(url(name)), "\(name)")
        }
    }

    @Test func spotlightFlagAcceptsAnyName() {
        let filter = ScreenshotFilter(customPrefix: nil, spotlightCheck: { _ in true })
        #expect(filter.isScreenshot(url("whatever.png")))
        #expect(!filter.isScreenshot(url("whatever.mov")))
    }

    @Test func customPrefix() {
        let filter = ScreenshotFilter(customPrefix: "Grab", spotlightCheck: { _ in nil })
        #expect(filter.isScreenshot(url("Grab 2026-12-07 at 10.00.00.png")))
        #expect(filter.isScreenshot(url("Screenshot 2026-12-07 at 10.00.00.png")))
    }
}

@Suite struct ScanOrderTests {
    @Test func newestFirstCappedAndFiltered() throws {
        let tmp = try TempFolder()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<25 { try tmp.add(shotName(i), created: base.addingTimeInterval(Double(i) * 60)) }
        try tmp.add("holiday.png", created: base.addingTimeInterval(100_000))
        try FileManager.default.createDirectory(at: tmp.url.appendingPathComponent("Screenshot 2030 folder.png"),
                                                withIntermediateDirectories: true)

        let shots = try FolderScanner.scan(folder: tmp.url, filter: nameFilter, limit: 20)
        #expect(shots.count == 20)
        #expect(shots.first?.filename == shotName(24))
        #expect(shots.last?.filename == shotName(5))
        #expect(shots.map(\.createdAt) == shots.map(\.createdAt).sorted(by: >))
    }

    @Test func tiesBrokenByName() throws {
        let tmp = try TempFolder()
        let same = Date(timeIntervalSince1970: 1_800_000_000)
        try tmp.add(shotName(1), created: same)
        try tmp.add(shotName(2), created: same)
        let shots = try FolderScanner.scan(folder: tmp.url, filter: nameFilter, limit: 20)
        #expect(shots.map(\.filename) == [shotName(2), shotName(1)])
    }

    @Test func emptyFolder() throws {
        let tmp = try TempFolder()
        #expect(try FolderScanner.scan(folder: tmp.url, filter: nameFilter, limit: 20).isEmpty)
    }
}
