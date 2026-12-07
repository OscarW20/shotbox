import Foundation
#if canImport(CoreServices)
import CoreServices
#endif

/// Decides which files in the folder are screenshots, so other images on the Desktop never show.
/// Uses Spotlight's "is screen capture" flag, with a filename fallback (Spotlight can lag behind
/// a brand-new file, and some folders aren't indexed).
public struct ScreenshotFilter: Sendable {
    /// Image types macOS can save screenshots as. `.mov` recordings are out of scope for v1.
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "bmp", "pdf"]

    /// Default name prefixes macOS uses, across a few common languages.
    public static let defaultPrefixes: [String] = [
        "Screenshot", "Screen Shot", "Bildschirmfoto", "Capture d’écran", "Capture d'écran",
        "Schermata", "Captura de pantalla", "Captura de Tela", "Schermafbeelding", "Skärmavbild",
        "Skjermbilde", "Skærmbillede", "Näyttökuva", "Zrzut ekranu", "スクリーンショット", "截屏", "螢幕截圖", "스크린샷",
    ]

    /// Asks Spotlight whether a file is a screen capture: true / false / nil (unknown).
    public typealias SpotlightCheck = @Sendable (URL) -> Bool?

    public static let spotlight: SpotlightCheck = { url in
        #if canImport(CoreServices)
        guard let item = MDItemCreateWithURL(nil, url as CFURL),
              let value = MDItemCopyAttribute(item, "kMDItemIsScreenCapture" as CFString) else { return nil }
        return (value as? NSNumber)?.boolValue
        #else
        return nil
        #endif
    }

    public var prefixes: [String]
    public var spotlightCheck: SpotlightCheck

    /// - Parameter customPrefix: the user's `com.apple.screencapture name`, if set.
    public init(customPrefix: String? = ScreenshotFolder.systemNamePrefix(),
                spotlightCheck: @escaping SpotlightCheck = ScreenshotFilter.spotlight) {
        var prefixes = Self.defaultPrefixes
        if let customPrefix, !customPrefix.isEmpty { prefixes.insert(customPrefix, at: 0) }
        self.prefixes = prefixes
        self.spotlightCheck = spotlightCheck
    }

    /// Hidden files (macOS writes `.Screenshot…` first, then renames) and non-images are skipped.
    public func isScreenshot(_ url: URL) -> Bool {
        let filename = url.lastPathComponent
        guard !filename.hasPrefix("."),
              Self.imageExtensions.contains(url.pathExtension.lowercased()) else { return false }
        if ScreenshotMark.isSet(on: url) || spotlightCheck(url) == true { return true }
        return nameLooksLikeScreenshot(url.deletingPathExtension().lastPathComponent)
    }

    /// "Screenshot 2026-12-07 at 16.39.12", "Screen Shot 2020-…", "Screenshot 2026-12-07 at 16.39.12 (2)".
    /// The prefix must be followed by a space and a digit, so "Screenshot ideas.png" doesn't count.
    public func nameLooksLikeScreenshot(_ name: String) -> Bool {
        for prefix in prefixes {
            guard name.hasPrefix(prefix) else { continue }
            let rest = name.dropFirst(prefix.count)
            guard let first = rest.first else { continue }
            let afterSpace = (first == " " || first == "\u{00A0}" || first == "_") ? rest.dropFirst() : rest
            if let next = afterSpace.first, next.isNumber { return true }
        }
        return false
    }
}
