import Foundation

/// Identifies a file or folder on disk (device + inode). Survives renames within a volume.
struct FileID: Hashable, Sendable {
    let device: UInt64
    let inode: UInt64

    init?(path: String) {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        device = UInt64(bitPattern: Int64(info.st_dev))
        inode = UInt64(info.st_ino)
    }

    init(device: UInt64, inode: UInt64) { self.device = device; self.inode = inode }

    /// "device:inode", for storing in UserDefaults.
    var stringValue: String { "\(device):\(inode)" }

    init?(string: String) {
        let parts = string.split(separator: ":")
        guard parts.count == 2, let d = UInt64(parts[0]), let i = UInt64(parts[1]) else { return nil }
        self.init(device: d, inode: i)
    }
}

/// Backup for when the screenshot mark can't be written (e.g. a volume without extended attributes):
/// remembers renamed screenshots by file ID in UserDefaults, so they still show after a restart.
struct RenamedScreenshotStore {
    static let key = "ShotboxCore.renamedScreenshotIDs"
    static let maxCount = 200
    let defaults: UserDefaults

    var ids: Set<FileID> {
        Set((defaults.stringArray(forKey: Self.key) ?? []).compactMap(FileID.init(string:)))
    }

    func remember(_ id: FileID) {
        var list = (defaults.stringArray(forKey: Self.key) ?? []).filter { $0 != id.stringValue }
        list.append(id.stringValue)
        defaults.set(Array(list.suffix(Self.maxCount)), forKey: Self.key)
    }
}

/// Extended attribute Shotbox puts on a screenshot it renames, so it still counts as a screenshot
/// under a name like "Jira bug.png" even when Spotlight has nothing to say (also after a relaunch).
enum ScreenshotMark {
    static let name = "app.shotbox.screenshot"

    /// Returns false if the attribute couldn't be written.
    @Sendable static func set(on url: URL) -> Bool {
        var one: UInt8 = 1
        return setxattr(url.path, name, &one, 1, 0, 0) == 0
    }

    static func isSet(on url: URL) -> Bool {
        getxattr(url.path, name, nil, 0, 0, 0) >= 0
    }
}
