import Foundation

/// Lists the screenshots in a folder (top level only), newest first.
public enum FolderScanner {
    public static func scan(folder: URL, filter: ScreenshotFilter, limit: Int,
                            fileManager: FileManager = .default) throws -> [Screenshot] {
        try scan(folder: folder, filter: filter, limit: limit, alsoAccept: [], fileManager: fileManager).shots
    }

    /// `alsoAccept`: files already known to be screenshots (renamed outside Shotbox this session).
    /// Also returns the file IDs of every screenshot found.
    static func scan(folder: URL, filter: ScreenshotFilter, limit: Int, alsoAccept: Set<FileID>,
                     fileManager: FileManager = .default) throws -> (shots: [Screenshot], ids: Set<FileID>) {
        var ids: Set<FileID> = []
        let keys: [URLResourceKey] = [.creationDateKey, .contentModificationDateKey, .isRegularFileKey]
        let urls = try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                       options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants])
        var shots: [Screenshot] = []
        for url in urls {
            // Cheap checks first, Spotlight only for candidates.
            guard ScreenshotFilter.imageExtensions.contains(url.pathExtension.lowercased()),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true, !url.lastPathComponent.hasPrefix(".") else { continue }
            let id = FileID(path: url.path)
            guard filter.isScreenshot(url) || id.map(alsoAccept.contains) == true else { continue }
            if let id { ids.insert(id) }
            let date = values.creationDate ?? values.contentModificationDate ?? .distantPast
            shots.append(Screenshot(url: url, createdAt: date))
        }
        return (Array(shots.sortedNewestFirst().prefix(max(0, limit))), ids)
    }
}
