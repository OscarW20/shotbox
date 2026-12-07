import Foundation
import Testing
@testable import ShotboxCore

@MainActor
@Suite(.serialized) struct LibraryTests {
    func makeLibrary(_ tmp: TempFolder) -> ScreenshotLibrary {
        ScreenshotLibrary(folder: tmp.url, filter: nameFilter, debounce: 0.05)
    }

    @Test func loadsExistingWithoutNewEvents() async throws {
        let tmp = try TempFolder()
        try tmp.add(shotName(1), created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        var newOnes: [Screenshot] = []
        lib.onNewScreenshot = { newOnes.append($0) }
        await lib.start()
        defer { lib.stop() }
        #expect(lib.shots.map(\.filename) == [shotName(1)])
        #expect(lib.status == .ok)
        #expect(newOnes.isEmpty)
    }

    @Test func watcherPicksUpNewShotAndIgnoresOthers() async throws {
        let tmp = try TempFolder()
        try tmp.add(shotName(1), created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        var newOnes: [Screenshot] = []
        lib.onNewScreenshot = { newOnes.append($0) }
        await lib.start()
        defer { lib.stop() }

        try tmp.add("holiday.png")
        try tmp.add(shotName(2))
        #expect(await waitUntil { lib.shots.count == 2 })
        #expect(lib.shots.first?.filename == shotName(2))
        #expect(await waitUntil { newOnes.count == 1 })
        #expect(newOnes.map(\.filename) == [shotName(2)])
    }

    @Test func externalDeleteAndRenameUpdateTheList() async throws {
        let tmp = try TempFolder()
        let a = try tmp.add(shotName(1), created: Date().addingTimeInterval(-120))
        let b = try tmp.add(shotName(2), created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        var newOnes: [Screenshot] = []
        lib.onNewScreenshot = { newOnes.append($0) }
        await lib.start()
        defer { lib.stop() }

        try FileManager.default.removeItem(at: a)
        #expect(await waitUntil { lib.shots.count == 1 })
        let renamed = tmp.url.appendingPathComponent(shotName(9))
        try FileManager.default.moveItem(at: b, to: renamed)
        #expect(await waitUntil { lib.shots.first?.filename == shotName(9) })
        #expect(newOnes.isEmpty) // an older file under a new name isn't a new screenshot
    }

    @Test func keepsOnlyNewestTwenty() async throws {
        let tmp = try TempFolder()
        let base = Date().addingTimeInterval(-3600)
        for i in 0..<20 { try tmp.add(shotName(i), created: base.addingTimeInterval(Double(i))) }
        let lib = makeLibrary(tmp)
        await lib.start()
        defer { lib.stop() }
        #expect(lib.shots.count == 20)
        try tmp.add(shotName(30))
        #expect(await waitUntil { lib.shots.first?.filename == shotName(30) })
        #expect(lib.shots.count == 20)
        #expect(!lib.shots.contains { $0.filename == shotName(0) })
    }

    @Test func renameKeepsExtensionAndChecksName() async throws {
        let tmp = try TempFolder()
        try tmp.add(shotName(1))
        try tmp.add("Taken.png")
        let lib = makeLibrary(tmp)
        await lib.start()
        defer { lib.stop() }
        let shot = try #require(lib.shots.first)

        #expect(throws: ScreenshotLibrary.ActionError.invalidName) { try lib.rename(shot, to: "a/b") }
        #expect(throws: ScreenshotLibrary.ActionError.invalidName) { try lib.rename(shot, to: "  ") }
        #expect(throws: ScreenshotLibrary.ActionError.nameTaken("Taken.png")) { try lib.rename(shot, to: "Taken") }

        let renamed = try lib.rename(shot, to: "Jira bug")
        #expect(renamed.filename == "Jira bug.png")
        #expect(FileManager.default.fileExists(atPath: renamed.url.path))
        #expect(!FileManager.default.fileExists(atPath: shot.url.path))
        #expect(lib.shots.first == renamed)
    }

    @Test func missingFolderStatus() async throws {
        let tmp = try TempFolder()
        let lib = ScreenshotLibrary(folder: tmp.url.appendingPathComponent("gone"), filter: nameFilter)
        await lib.start()
        #expect(lib.status == .missing)
        #expect(lib.shots.isEmpty)
    }

    @Test func setFolderSwitchesWithoutNewEvents() async throws {
        let one = try TempFolder(), two = try TempFolder()
        try one.add(shotName(1))
        try two.add(shotName(2)); try two.add(shotName(3))
        let lib = makeLibrary(one)
        var newOnes: [Screenshot] = []
        lib.onNewScreenshot = { newOnes.append($0) }
        await lib.start()
        defer { lib.stop() }
        await lib.setFolder(two.url)
        #expect(lib.shots.count == 2)
        #expect(newOnes.isEmpty)
        try two.add(shotName(4))
        #expect(await waitUntil { newOnes.count == 1 })
    }

    @Test func renamedShotSurvivesReloadAndRelaunchWithoutSpotlight() async throws {
        let tmp = try TempFolder()
        try tmp.add(shotName(1), created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        await lib.start()
        defer { lib.stop() }
        let renamed = try lib.rename(try #require(lib.shots.first), to: "Jira bug")
        await lib.reload()
        #expect(lib.shots == [renamed])

        let relaunched = makeLibrary(tmp) // fresh instance, like after a restart
        await relaunched.start()
        defer { relaunched.stop() }
        #expect(relaunched.shots.map(\.filename) == ["Jira bug.png"])
    }

    @Test func shotRenamedInFinderStaysInTheList() async throws {
        let tmp = try TempFolder()
        let file = try tmp.add(shotName(1), created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        await lib.start()
        defer { lib.stop() }
        try FileManager.default.moveItem(at: file, to: tmp.url.appendingPathComponent("bug.png"))
        #expect(await waitUntil { lib.shots.first?.filename == "bug.png" })
        #expect(lib.shots.count == 1)
    }

    @Test func followsAFolderThatWasDeletedAndRecreated() async throws {
        let parent = try TempFolder()
        let folder = parent.url.appendingPathComponent("Shots", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let lib = ScreenshotLibrary(folder: folder, filter: nameFilter, debounce: 0.05, retryInterval: 0.1)
        var newOnes: [Screenshot] = []
        lib.onNewScreenshot = { newOnes.append($0) }
        await lib.start()
        defer { lib.stop() }

        try FileManager.default.removeItem(at: folder)
        #expect(await waitUntil { lib.status == .missing })
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(await waitUntil { lib.status == .ok })
        try Data([1]).write(to: folder.appendingPathComponent(shotName(5)))
        #expect(await waitUntil { lib.shots.first?.filename == shotName(5) })
        #expect(await waitUntil { newOnes.count == 1 })
    }

    @Test func followsAFolderReplacedInPlace() async throws {
        let parent = try TempFolder()
        let folder = parent.url.appendingPathComponent("Shots", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let lib = ScreenshotLibrary(folder: folder, filter: nameFilter, debounce: 0.05, retryInterval: 0.1)
        await lib.start()
        defer { lib.stop() }

        // Swap in a new folder with the same name in one go (old one renamed away).
        let fresh = parent.url.appendingPathComponent("Shots-new", isDirectory: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: folder, to: parent.url.appendingPathComponent("Shots-old"))
        try FileManager.default.moveItem(at: fresh, to: folder)
        try await Task.sleep(nanoseconds: 300_000_000)
        try Data([1]).write(to: folder.appendingPathComponent(shotName(6)))
        #expect(await waitUntil { lib.shots.first?.filename == shotName(6) })
    }

    @Test func startsOnAMissingFolderAndPicksItUpLater() async throws {
        let parent = try TempFolder()
        let folder = parent.url.appendingPathComponent("Later", isDirectory: true)
        let lib = ScreenshotLibrary(folder: folder, filter: nameFilter, debounce: 0.05, retryInterval: 0.1)
        await lib.start()
        defer { lib.stop() }
        #expect(lib.status == .missing)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(await waitUntil { lib.status == .ok })
        try Data([1]).write(to: folder.appendingPathComponent(shotName(7)))
        #expect(await waitUntil { lib.shots.count == 1 })
    }

    /// Uses the real Trash; deletes the trashed test file afterwards.
    @Test func failedUndoKeepsPendingSoRetryWorks() async throws {
        let tmp = try TempFolder()
        try tmp.add("Screenshot 2026-12-07 at 10.00.00 shotbox-test-\(UUID().uuidString).png",
                    created: Date().addingTimeInterval(-60))
        let fm = FlakyFileManager()
        let lib = ScreenshotLibrary(folder: tmp.url, filter: nameFilter, fileManager: fm, debounce: 0.05,
                                    defaults: scratchDefaults())
        await lib.start()
        defer { lib.stop() }
        let shot = try #require(lib.shots.first)
        try lib.moveToTrash(shot)
        let pending = try #require(lib.pendingUndo)

        fm.failNextMove = true
        #expect(throws: ScreenshotLibrary.ActionError.self) { try lib.undoTrash() }
        #expect(lib.pendingUndo == pending) // still there to retry
        #expect(FileManager.default.fileExists(atPath: pending.trashURL.path))

        let restored = try #require(try lib.undoTrash())
        #expect(restored.url == shot.url)
        #expect(lib.pendingUndo == nil)
        #expect(lib.shots == [restored])
    }

    /// Uses the real Trash.
    @Test func undoClearsPendingWhenTheFileIsGoneFromTheTrash() async throws {
        let tmp = try TempFolder()
        try tmp.add("Screenshot 2026-12-07 at 10.00.00 shotbox-test-\(UUID().uuidString).png",
                    created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        await lib.start()
        defer { lib.stop() }
        try lib.moveToTrash(try #require(lib.shots.first))
        let pending = try #require(lib.pendingUndo)
        try FileManager.default.removeItem(at: pending.trashURL) // emptied the Trash meanwhile
        #expect(throws: ScreenshotLibrary.ActionError.notFound) { try lib.undoTrash() }
        #expect(lib.pendingUndo == nil)
    }

    @Test func renamedShotSurvivesRelaunchWhenTheMarkCantBeWritten() async throws {
        let tmp = try TempFolder()
        try tmp.add(shotName(1), created: Date().addingTimeInterval(-60))
        let suite = "shotbox-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func library(_ defaults: UserDefaults) -> ScreenshotLibrary {
            ScreenshotLibrary(folder: tmp.url, limit: 20, filter: nameFilter, fileManager: .default, debounce: 0.05,
                              retryInterval: 2, defaults: defaults, markFile: { _ in false })
        }
        let lib = library(defaults)
        await lib.start()
        let renamed = try lib.rename(try #require(lib.shots.first), to: "Jira bug")
        lib.stop()
        #expect(!ScreenshotMark.isSet(on: renamed.url))

        let relaunched = library(defaults)
        await relaunched.start()
        defer { relaunched.stop() }
        #expect(relaunched.shots.map(\.filename) == ["Jira bug.png"])

        let withoutBackup = library(scratchDefaults()) // proves the remembered ID is what kept it
        await withoutBackup.start()
        defer { withoutBackup.stop() }
        #expect(withoutBackup.shots.isEmpty)
    }

    @Test func markWriteReportsFailure() throws {
        #expect(!ScreenshotMark.set(on: URL(fileURLWithPath: "/nonexistent/shotbox-\(UUID().uuidString).png")))
        let tmp = try TempFolder()
        let file = try tmp.add(shotName(1))
        #expect(ScreenshotMark.set(on: file))
        #expect(ScreenshotMark.isSet(on: file))
    }

    /// Uses the real Trash; deletes the trashed test file afterwards. (round trip)
    @Test func trashAndUndo() async throws {
        let tmp = try TempFolder()
        try tmp.add("Screenshot 2026-12-07 at 10.00.00 shotbox-test-\(UUID().uuidString).png",
                    created: Date().addingTimeInterval(-60))
        let lib = makeLibrary(tmp)
        await lib.start()
        defer { lib.stop() }
        let shot = try #require(lib.shots.first)

        try lib.moveToTrash(shot)
        #expect(lib.shots.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: shot.url.path))
        let pending = try #require(lib.pendingUndo)
        #expect(FileManager.default.fileExists(atPath: pending.trashURL.path))

        let restored = try #require(try lib.undoTrash())
        #expect(restored.url == shot.url)
        #expect(lib.shots == [restored])
        #expect(lib.pendingUndo == nil)
        #expect(try lib.undoTrash() == nil)

        try lib.moveToTrash(restored)
        let second = try #require(lib.pendingUndo)
        lib.clearUndo()
        #expect(try lib.undoTrash() == nil)
        try? FileManager.default.removeItem(at: second.trashURL)
    }
}
