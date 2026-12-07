import Foundation

/// Lists the screenshots in a folder (top level only), newest first.
public enum FolderScanner {
    public static func scan(folder: URL, filter: ScreenshotFilter, limit: Int,
                            fileManager: FileManager = .default) throws -> [Screenshot] {
        let keys: [URLResourceKey] = [.creationDateKey, .contentModificationDateKey, .isRegularFileKey]
        let urls = try fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                       options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants])
        var shots: [Screenshot] = []
        for url in urls {
            // Cheap checks first, Spotlight only for candidates.
            guard ScreenshotFilter.imageExtensions.contains(url.pathExtension.lowercased()),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  filter.isScreenshot(url) else { continue }
            let date = values.creationDate ?? values.contentModificationDate ?? .distantPast
            shots.append(Screenshot(url: url, createdAt: date))
        }
        return Array(shots.sortedNewestFirst().prefix(max(0, limit)))
    }
}
