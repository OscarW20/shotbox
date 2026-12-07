#if os(macOS)
import AppKit
import Carbon.HIToolbox
import ImageIO
import QuickLookThumbnailing
import QuickLookUI
import ServiceManagement

// MARK: - Global shortcut (Carbon hot key: works from any app, no Accessibility permission needed)

@MainActor
final class HotKeyCenter {
    static let shared = HotKeyCenter()
    var onPress: (() -> Void)?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    /// Registers the shortcut, replacing the old one. False if another app already owns it.
    @discardableResult
    func register(_ combo: KeyCombo) -> Bool {
        installHandlerIfNeeded()
        unregister()
        let id = EventHotKeyID(signature: OSType(0x5348_4258), id: 1) // 'SHBX'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, id,
                                         GetEventDispatcherTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        hotKeyRef = ref
        return true
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKeyCenter.shared.onPress?() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
    }
}

// MARK: - Clipboard

enum Clipboard {
    /// Puts the screenshot on the clipboard as a file and as image data, so it pastes into
    /// Slack, Figma, Messages, Finder and image editors alike. False if the file is gone.
    @discardableResult
    static func copy(_ url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        let ext = url.pathExtension.lowercased()
        if ext == "png", let data = try? Data(contentsOf: url) {
            item.setData(data, forType: .png)
        } else if let image = NSImage(contentsOf: url), let tiff = image.tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
        let board = NSPasteboard.general
        board.clearContents()
        return board.writeObjects([item])
    }
}

// MARK: - Thumbnails (Quick Look thumbnailing, cached)

@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, NSImage>()

    func thumbnail(for url: URL, size: CGSize) async -> NSImage? {
        let key = "\(url.path)|\(Int(size.width))x\(Int(size.height))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let maxPixels = Int(max(size.width, size.height) * scale)
        // ImageIO is fast and reliable for image files; Quick Look covers the rest (PDF).
        var image = await Task.detached(priority: .userInitiated) {
            Self.imageIOThumbnail(url, maxPixels: maxPixels)
        }.value
        if image == nil {
            let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: scale,
                                                       representationTypes: .all)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    nonisolated private static func imageIOThumbnail(_ url: URL, maxPixels: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: .zero)
    }
}

// MARK: - Quick Look (Space)

@MainActor
final class QuickLook: NSObject, @preconcurrency QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLook()
    private(set) var url: URL?

    var isVisible: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible }

    func toggle(_ url: URL) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible {
            panel.orderOut(nil)
            if self.url == url { return }
        }
        self.url = url
        NSApp.activate()
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func close() { if isVisible { QLPreviewPanel.shared().orderOut(nil) } }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { url == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { url as NSURL? }
}

// MARK: - Open at login (SMAppService: only works from the .app bundle, see scripts/build-app.sh)

enum LoginItem {
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    @discardableResult
    static func set(_ on: Bool) -> Bool {
        guard isAvailable else { return false }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Accessibility announcements

enum Announce {
    static func say(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}

/// "Just now", "2 min ago", "Today 14:02", "Yesterday 14:02", then "3 Dec".
enum RelativeTime {
    static func string(for date: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "Just now" }
        if seconds < 3600 { return "\(Int(seconds / 60)) min ago" }
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return "Today \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday \(time)" }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }

    /// For VoiceOver: "2 minutes ago".
    static func spoken(for date: Date, now: Date = Date()) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: now)
    }
}

var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
#endif
