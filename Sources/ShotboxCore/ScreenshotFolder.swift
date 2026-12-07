import Foundation

/// Where macOS saves screenshots, and which folder Shotbox should watch.
public enum ScreenshotFolder {
    /// Reads a value from another app's preferences. Swappable in tests.
    public typealias PreferenceReader = @Sendable (_ key: String, _ domain: String) -> String?

    public static let systemReader: PreferenceReader = { key, domain in
        CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? String
    }

    /// The folder macOS saves screenshots to (`com.apple.screencapture location`),
    /// or `~/Desktop` when none is set. `~` is expanded.
    public static func systemLocation(
        read: PreferenceReader = systemReader,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        let desktop = home.appendingPathComponent("Desktop", isDirectory: true)
        guard let raw = read("location", "com.apple.screencapture")?
            .trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return desktop }
        var path = raw
        if path == "~" { path = home.path }
        else if path.hasPrefix("~/") { path = home.path + String(path.dropFirst(1)) }
        guard path.hasPrefix("/") else { return desktop }
        return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    }

    /// Custom screenshot name prefix (`com.apple.screencapture name`), if the user set one.
    public static func systemNamePrefix(read: PreferenceReader = systemReader) -> String? {
        guard let name = read("name", "com.apple.screencapture")?
            .trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    /// The folder to watch: the user's choice from Settings if set, otherwise the macOS one.
    /// A chosen folder that's gone is returned as-is (the app shows "folder missing";
    /// it never silently falls back to Desktop).
    public static func resolve(
        customFolder: URL?,
        read: PreferenceReader = systemReader,
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        customFolder?.standardizedFileURL ?? systemLocation(read: read, home: home)
    }

    /// Whether a folder can be used right now.
    public enum Status: Equatable, Sendable {
        case ok
        case missing
        case noAccess
    }

    public static func status(of folder: URL, fileManager: FileManager = .default) -> Status {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else {
            return .missing
        }
        do {
            _ = try fileManager.contentsOfDirectory(atPath: folder.path)
            return .ok
        } catch let error as NSError
            where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError
            || error.domain == NSPOSIXErrorDomain && (error.code == Int(EPERM) || error.code == Int(EACCES)) {
            return .noAccess
        } catch {
            return .noAccess
        }
    }

    /// Path for display, with the home folder shown as `~`.
    public static func displayPath(_ folder: URL,
                                   home: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        let path = folder.standardizedFileURL.path
        let homePath = home.standardizedFileURL.path
        if path == homePath { return "~" }
        if path.hasPrefix(homePath + "/") { return "~" + path.dropFirst(homePath.count) }
        return path
    }
}
