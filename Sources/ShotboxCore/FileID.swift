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
}

/// Extended attribute Shotbox puts on a screenshot it renames, so it still counts as a screenshot
/// under a name like "Jira bug.png" even when Spotlight has nothing to say (also after a relaunch).
enum ScreenshotMark {
    static let name = "app.shotbox.screenshot"

    static func set(on url: URL) {
        var one: UInt8 = 1
        _ = setxattr(url.path, name, &one, 1, 0, 0)
    }

    static func isSet(on url: URL) -> Bool {
        getxattr(url.path, name, nil, 0, 0, 0) >= 0
    }
}
