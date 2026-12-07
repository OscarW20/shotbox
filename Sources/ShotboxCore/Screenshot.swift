import Foundation

/// One screenshot file on disk. Identity is the file URL, so a rename gives a new value.
public struct Screenshot: Identifiable, Hashable, Sendable {
    public let url: URL
    /// When the file was created (falls back to modification date).
    public let createdAt: Date

    public var id: URL { url }
    /// Filename without extension, e.g. "Screenshot 2026-12-07 at 16.39.12".
    public var name: String { url.deletingPathExtension().lastPathComponent }
    /// Filename with extension.
    public var filename: String { url.lastPathComponent }

    public init(url: URL, createdAt: Date) {
        self.url = url.standardizedFileURL
        self.createdAt = createdAt
    }
}

extension Array where Element == Screenshot {
    /// Newest first; ties broken by filename (descending) so the order is stable.
    func sortedNewestFirst() -> [Screenshot] {
        sorted {
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.filename.localizedStandardCompare($1.filename) == .orderedDescending
        }
    }
}
