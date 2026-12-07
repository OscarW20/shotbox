#if os(macOS)
import AppKit
import SwiftUI

/// Transparent AppKit layer over a thumbnail: click = `onClick`, drag = drags the real file out
/// (so it drops into Slack, Jira, Figma, Finder…), right-click = `menu`. Unlike SwiftUI's
/// `onDrag`, this knows when a drop succeeded, so the panel/toast can close afterwards.
struct DragClickArea: NSViewRepresentable {
    var url: URL
    var dragImage: NSImage?
    var onClick: () -> Void
    var onDropped: () -> Void = {}
    var menu: () -> NSMenu? = { nil }

    func makeNSView(context: Context) -> DragClickNSView { DragClickNSView() }

    func updateNSView(_ view: DragClickNSView, context: Context) {
        view.url = url
        view.dragImage = dragImage
        view.onClick = onClick
        view.onDropped = onDropped
        view.menuProvider = menu
    }
}

final class DragClickNSView: NSView, NSDraggingSource {
    var url: URL?
    var dragImage: NSImage?
    var onClick: () -> Void = {}
    var onDropped: () -> Void = {}
    var menuProvider: () -> NSMenu? = { nil }
    private var downPoint: NSPoint?
    private var dragging = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false) // the SwiftUI tile carries the label and actions
    }
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        downPoint = convert(event.locationInWindow, from: nil)
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragging, let start = downPoint, let url else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard hypot(p.x - start.x, p.y - start.y) > 3 else { return }
        dragging = true
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        let image = dragImage ?? NSWorkspace.shared.icon(forFile: url.path)
        let size = fit(image.size, in: bounds.size)
        let origin = NSPoint(x: p.x - size.width / 2, y: p.y - size.height / 2)
        item.setDraggingFrame(NSRect(origin: origin, size: size), contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer { downPoint = nil }
        guard !dragging, downPoint != nil else { return }
        onClick()
    }

    override func menu(for event: NSEvent) -> NSMenu? { menuProvider() }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .generic] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragging = false
        downPoint = nil
        if operation != [] { onDropped() }
    }

    private func fit(_ size: NSSize, in box: NSSize) -> NSSize {
        guard size.width > 0, size.height > 0 else { return box }
        let s = min(box.width / size.width, box.height / size.height)
        return NSSize(width: size.width * s, height: size.height * s)
    }
}

/// NSMenu built from closures (AppKit menus need target/action).
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, symbol: String? = nil, key: String = "",
         modifiers: NSEvent.ModifierFlags = .command, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func run() { handler() }
}
#endif
