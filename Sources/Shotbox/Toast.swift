#if os(macOS)
import AppKit
import Carbon.HIToolbox
import Observation
import ShotboxCore
import SwiftUI

@MainActor
@Observable
final class ToastModel {
    var shot: Screenshot?
    var copied = false
    var plusOne = false
    /// Green tick over the image after a click-to-copy.
    var flash = false
}

/// The "just taken" thumbnail (DESIGN.md §4): bottom-right, never steals focus, stays until used.
@MainActor
final class ToastController {
    static let size = NSSize(width: 272, height: 214)
    private let app: AppModel
    private let state = ToastModel()
    private let panel = FloatingPanel.make(keyable: true)
    private var keyMonitor: Any?
    private var plusOneTask: Task<Void, Never>?
    private var hideTask: Task<Void, Never>?
    /// True while the fade-out runs; a shot arriving then must cancel it and slide back in.
    private var hiding = false

    /// Asks the panel to open with this shot in rename mode.
    var renameInPanel: (Screenshot) -> Void = { _ in }

    init(app: AppModel) {
        self.app = app
        let view = ToastView(state: state, app: app,
                             close: { [weak self] in self?.hide() },
                             copy: { [weak self] in self?.copy() },
                             dropped: { [weak self] in self?.hide() },
                             rename: { [weak self] in
                                 guard let self, let shot = self.state.shot else { return }
                                 self.hide()
                                 self.renameInPanel(shot)
                             },
                             trash: { [weak self] in
                                 guard let self, let shot = self.state.shot else { return }
                                 self.app.trash(shot)
                                 self.hide()
                             })
        let host = NSHostingView(rootView: view)
        host.sizingOptions = [] // fixed size; don't let SwiftUI resize (and move) the window
        host.frame = NSRect(origin: .zero, size: Self.size)
        panel.setContentSize(Self.size)
        panel.contentView = host
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setAccessibilityLabel("New screenshot")
    }

    var isShown: Bool { panel.isVisible }

    func show(_ shot: Screenshot) {
        hideTask?.cancel()
        // Replacing during a fade-out: stop it, or its completion would clear this new shot.
        let wasHiding = hiding
        if hiding {
            animationTask?.cancel()
            hiding = false
        }
        let wasShown = panel.isVisible && state.shot != nil && !wasHiding
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            state.shot = shot
            state.copied = app.prefs.autoCopy
            state.plusOne = wasShown
            state.flash = false
        }
        if wasShown {
            plusOneTask?.cancel()
            plusOneTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                withAnimation { self?.state.plusOne = false }
            }
        } else {
            slideIn()
        }
        Announce.say("New screenshot. Copy, Reveal, More, Close.")
    }

    func hide() {
        guard panel.isVisible, !hiding else { return }
        hideTask?.cancel()
        hiding = true
        removeKeyMonitor()
        let end = panel.frame.offsetBy(dx: reduceMotion ? 0 : 24, dy: 0)
        animate(to: end, alpha: 0, duration: 0.2) { [weak self] in
            guard let self, self.hiding else { return }
            self.hiding = false
            self.panel.orderOut(nil)
            self.state.shot = nil
        }
    }

    /// Slide + fade by stepping the frame (animating an NSPanel's frame through `animator()` ends
    /// at the wrong place for this borderless panel).
    private var animationTask: Task<Void, Never>?
    private func animate(to target: NSRect, alpha: CGFloat, duration: Double, done: @escaping () -> Void = {}) {
        animationTask?.cancel()
        let from = panel.frame, fromAlpha = panel.alphaValue
        let steps = max(1, Int(duration * 60))
        animationTask = Task { [weak self] in
            for i in 1...steps {
                guard let self, !Task.isCancelled else { return }
                let t = Double(i) / Double(steps)
                let e = 1 - pow(1 - t, 3) // ease out
                self.panel.setFrameOrigin(NSPoint(x: from.minX + (target.minX - from.minX) * e,
                                                  y: from.minY + (target.minY - from.minY) * e))
                self.panel.alphaValue = fromAlpha + (alpha - fromAlpha) * e
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard !Task.isCancelled else { return }
            done()
        }
    }

    private func copy() {
        guard let shot = state.shot else { return }
        guard Clipboard.copy(shot.url) else { NSSound.beep(); return }
        withAnimation(T.spring) {
            state.copied = true
            state.flash = true
        }
        Announce.say("Copied")
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    private func slideIn() {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let final = NSRect(x: visible.maxX - Self.size.width - 16, y: visible.minY + 16,
                           width: Self.size.width, height: Self.size.height)
        panel.alphaValue = 0
        panel.setFrame(final.offsetBy(dx: reduceMotion ? 0 : 24, dy: 0), display: true)
        panel.orderFrontRegardless() // shown, but never made key: your typing stays where it was
        installKeyMonitor()
        animate(to: final, alpha: 1, duration: 0.25)
    }

    /// Esc / ⌘W close the toast, but only once you've clicked into it (it's key then).
    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            let cmd = event.modifierFlags.contains(.command)
            switch Int(event.keyCode) {
            case kVK_Escape: self.hide()
            case kVK_ANSI_W where cmd: self.hide()
            case kVK_ANSI_C where cmd: self.copy()
            case kVK_Space: if let shot = self.state.shot { self.app.quickLook(shot) }
            default: return event
            }
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}

struct ToastView: View {
    @Bindable var state: ToastModel
    let app: AppModel
    let close: () -> Void
    let copy: () -> Void
    let dropped: () -> Void
    let rename: () -> Void
    let trash: () -> Void
    /// The thumbnail and the shot it belongs to. Only shown (and dragged) when it matches the
    /// current shot, so a replaced toast never shows one screenshot while copying another.
    @State private var loaded: (url: URL, image: NSImage)?
    @State private var hovering = false

    private var image: NSImage? {
        guard let loaded, loaded.url == state.shot?.url else { return nil }
        return loaded.image
    }

    var body: some View {
        VStack(spacing: 0) {
            thumbnail
                .padding([.horizontal, .top], T.l)
            HStack(spacing: T.s) {
                Button(action: copy) {
                    Label(state.copied ? "Copied" : "Copy",
                          systemImage: state.copied ? "checkmark.circle.fill" : "doc.on.doc")
                        .foregroundStyle(state.copied ? Color.green : Color.primary)
                }
                .help(state.copied ? "Copy again" : "Copy to clipboard")
                Button { if let shot = state.shot { app.reveal(shot) }; close() } label: {
                    Label("Reveal", systemImage: "folder")
                }
                .help("Show in Finder")
                Spacer(minLength: 0)
                Menu {
                    Button("Quick Look") { if let shot = state.shot { app.quickLook(shot) } }
                    Button("Rename…", action: rename)
                    Divider()
                    Button("Move to Trash", role: .destructive, action: trash)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
                .accessibilityLabel("More")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.primary)
            .font(.callout)
            .padding(.horizontal, T.l)
            .frame(height: 32)
            .padding(.bottom, T.xs)
        }
        .frame(width: ToastController.size.width, height: ToastController.size.height)
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: T.windowRadius, style: .continuous))
        .overlay(alignment: .topLeading) {
            if hovering {
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 18))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                }
                .buttonStyle(.plain)
                .padding(6)
                .help("Close")
                .accessibilityLabel("Close")
            }
        }
        .overlay(alignment: .topTrailing) {
            if state.plusOne {
                Text("+1").font(.caption.weight(.semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.thickMaterial, in: Capsule())
                    .padding(T.s)
                    .transition(.opacity)
                    .accessibilityLabel("Previous screenshot is in the panel")
            }
        }
        .onHover { hovering = $0 }
        .task(id: state.shot?.url) {
            guard let url = state.shot?.url else { return }
            let thumb = await ThumbnailCache.shared.thumbnail(
                for: url, size: CGSize(width: T.toastThumb.width * 2, height: T.toastThumb.height * 2))
            guard url == state.shot?.url, let thumb else { return }
            loaded = (url, thumb)
        }
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous).fill(T.tileFill)
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            }
            if let shot = state.shot {
                DragClickArea(url: shot.url, dragImage: image, onClick: copy, onDropped: dropped)
            }
            if state.flash {
                CopiedBadge()
            }
        }
        .frame(width: T.toastThumb.width, height: T.toastThumb.height)
        .clipShape(RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.shot.map { "New screenshot, \($0.name)" } ?? "New screenshot")
        .accessibilityHint("Click to copy")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { copy() }
    }
}
#endif
