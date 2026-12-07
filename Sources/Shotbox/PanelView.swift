#if os(macOS)
import AppKit
import ShotboxCore
import SwiftUI

/// Design tokens (DESIGN.md §1).
enum T {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let tileRadius: CGFloat = 8
    static let windowRadius: CGFloat = 12
    static let thumb = CGSize(width: 144, height: 90)
    static let toastThumb = CGSize(width: 240, height: 150)
    static let panelWidth: CGFloat = 480
    static let panelMaxHeight: CGFloat = 560
    static let headerHeight: CGFloat = 36
    static let footerHeight: CGFloat = 28
    static let captionHeight: CGFloat = 16
    static let rowSpacing: CGFloat = 12
    static let columns = 3
    static var spring: Animation? { reduceMotion ? nil : .spring(duration: 0.25) }
    static let tileFill = Color(nsColor: .quaternaryLabelColor).opacity(0.5)
}

// MARK: - Panel

struct PanelView: View {
    @Bindable var model: AppModel

    private var library: ScreenshotLibrary { model.library }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            footer
        }
        .frame(width: T.panelWidth)
        .background(PanelBackground())
        .clipShape(RoundedRectangle(cornerRadius: T.windowRadius, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: T.s) {
            Text("Recent screenshots").font(.headline)
            Spacer()
            IconButton(symbol: "folder", label: "Open screenshot folder") {
                NSWorkspace.shared.open(library.folder)
                model.closePanel()
            }
            IconButton(symbol: "gearshape", label: "Settings") { model.openSettings() }
        }
        .padding(.horizontal, T.m)
        .frame(height: T.headerHeight)
    }

    @ViewBuilder private var content: some View {
        switch library.status {
        case .noAccess:
            EmptyState(symbol: "lock.fill", title: "Shotbox can't see your screenshot folder",
                       message: "Give it access so it can show your screenshots.",
                       button: "Allow access…") { Task { await model.chooseFolder() } }
        case .missing:
            EmptyState(symbol: "questionmark.folder",
                       title: "Can't find \(ScreenshotFolder.displayPath(library.folder))",
                       message: "The folder may have been moved, renamed or be on a drive that's unplugged.",
                       button: "Choose folder…") { Task { await model.chooseFolder() } }
        case .ok:
            if !model.loaded {
                LoadingGrid()
            } else if library.shots.isEmpty {
                EmptyState(symbol: "camera.viewfinder", title: "No screenshots yet",
                           message: "Take one with ⌘⇧4 and it shows up here.",
                           button: "Screenshot folder: \(folderName) ▸ Change",
                           linkStyle: true) { model.openSettings() }
            } else {
                ShotGrid(model: model)
            }
        }
    }

    private var folderName: String {
        let path = ScreenshotFolder.displayPath(library.folder)
        return path == "~/Desktop" ? "Desktop" : path
    }

    @ViewBuilder private var footer: some View {
        if library.pendingUndo != nil || model.undoError != nil {
            Divider()
            UndoBar(error: model.undoError, canRetry: library.pendingUndo != nil) { model.undoTrash() }
        } else if model.prefs.panelOpens <= 10, !library.shots.isEmpty {
            Divider()
            Text("Click to copy · Drag into any app · Space to preview")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: T.footerHeight)
        }
    }
}

/// Frosted panel background; solid when Reduce Transparency is on.
struct PanelBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var body: some View {
        if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            Rectangle().fill(.regularMaterial)
        }
    }
}

// MARK: - Grid

struct ShotGrid: View {
    @Bindable var model: AppModel

    private let columns = Array(repeating: GridItem(.fixed(T.thumb.width), spacing: T.s, alignment: .top),
                                count: T.columns)

    var body: some View {
        let shots = model.library.shots
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: T.rowSpacing) {
                    ForEach(shots) { shot in
                        ShotTile(shot: shot, model: model)
                            .id(shot.id)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .padding(.vertical, T.m)
                .padding(.horizontal, (T.panelWidth - CGFloat(T.columns) * T.thumb.width
                                       - CGFloat(T.columns - 1) * T.s) / 2)
                .animation(T.spring, value: shots)
            }
            .scrollIndicators(.automatic)
            .frame(height: gridHeight(count: shots.count))
            .onChange(of: model.selection) { _, id in
                guard let id else { return }
                withAnimation(T.spring) { proxy.scrollTo(id) }
            }
        }
    }

    /// Fits the content, up to the panel's max height, then scrolls.
    private func gridHeight(count: Int) -> CGFloat {
        let rows = max(1, Int(ceil(Double(count) / Double(T.columns))))
        let rowHeight = T.thumb.height + T.xs + T.captionHeight
        let content = CGFloat(rows) * rowHeight + CGFloat(rows - 1) * T.rowSpacing + 2 * T.m
        let maxGrid = T.panelMaxHeight - T.headerHeight - T.footerHeight - 2
        return min(content, maxGrid)
    }
}

// MARK: - Tile

struct ShotTile: View {
    let shot: Screenshot
    @Bindable var model: AppModel
    @State private var image: NSImage?
    @State private var hovering = false
    @State private var renameText = ""
    @FocusState private var renameFocused: Bool

    private var selected: Bool { model.selection == shot.id }
    private var renaming: Bool { model.renamingID == shot.id }
    private var vanished: Bool { model.vanishedID == shot.id }

    var body: some View {
        VStack(spacing: T.xs) {
            thumbnail
            caption
        }
        .frame(width: T.thumb.width)
        .opacity(vanished ? 0.35 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 1), value: vanished)
        .onHover { hovering = $0 }
        .help(shot.filename)
        .task(id: shot.url) {
            image = await ThumbnailCache.shared.thumbnail(
                for: shot.url, size: CGSize(width: T.thumb.width * 2, height: T.thumb.height * 2))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Screenshot, \(RelativeTime.spoken(for: shot.createdAt)), \(shot.name)")
        .accessibilityHint("Click to copy")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.copy(shot) }
        .accessibilityAction(named: "Quick Look") { model.quickLook(shot) }
        .accessibilityAction(named: "Reveal in Finder") { model.reveal(shot) }
        .accessibilityAction(named: "Rename") { model.beginRename(shot) }
        .accessibilityAction(named: "Move to Trash") { model.trash(shot) }
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous).fill(T.tileFill)
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            }
            if selected {
                RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous).fill(Color.accentColor.opacity(0.12))
            } else if hovering {
                RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous).fill(Color.primary.opacity(0.06))
            }
            DragClickArea(url: shot.url, dragImage: image,
                          onClick: {
                              model.selection = shot.id
                              model.copy(shot)
                          },
                          onDropped: { model.closePanel() },
                          menu: { tileMenu })
            if model.copiedID == shot.id {
                CopiedBadge().allowsHitTesting(false)
            }
        }
        .frame(width: T.thumb.width, height: T.thumb.height)
        .clipShape(RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous))
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .overlay(alignment: .topTrailing) {
            if hovering, !renaming {
                HoverActions(actions: [
                    .init(symbol: "eye", label: "Quick Look") { model.quickLook(shot) },
                    .init(symbol: "folder", label: "Show in Finder") { model.reveal(shot) },
                    .init(symbol: "ellipsis", label: "More") { showMenu() },
                ])
                .padding(T.xs)
            }
        }
    }

    @ViewBuilder private var caption: some View {
        if renaming {
            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: $renameText)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .focused($renameFocused)
                    .onSubmit { model.commitRename(shot, to: renameText) }
                    .onExitCommand { model.cancelRename() }
                    .onAppear {
                        renameText = shot.name
                        renameFocused = true
                    }
                    .accessibilityLabel("New name")
                if let error = model.renameError {
                    Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if vanished {
            Text("No longer available").font(.caption).foregroundStyle(.secondary)
                .frame(height: T.captionHeight)
        } else {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(RelativeTime.string(for: shot.createdAt, now: context.date))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .frame(height: T.captionHeight)
            }
        }
    }

    private var tileMenu: NSMenu {
        let menu = NSMenu()
        menu.addItem(ClosureMenuItem("Copy", symbol: "doc.on.doc", key: "c") { model.copy(shot) })
        menu.addItem(ClosureMenuItem("Quick Look", symbol: "eye", key: " ", modifiers: []) { model.quickLook(shot) })
        menu.addItem(ClosureMenuItem("Show in Finder", symbol: "folder", key: "r") { model.reveal(shot) })
        menu.addItem(ClosureMenuItem("Rename…", symbol: "pencil") { model.beginRename(shot) })
        menu.addItem(.separator())
        let trash = ClosureMenuItem("Move to Trash", symbol: "trash", key: "\u{8}") { model.trash(shot) }
        menu.addItem(trash)
        return menu
    }

    private func showMenu() {
        guard let event = NSApp.currentEvent, let view = event.window?.contentView else { return }
        NSMenu.popUpContextMenu(tileMenu, with: event, for: view)
    }
}

// MARK: - Small components

struct CopiedBadge: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 28)).foregroundStyle(.white, .green)
            Text("Copied").font(.caption.weight(.semibold))
        }
        .padding(.horizontal, T.s).padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: T.tileRadius, style: .continuous))
        .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
        .accessibilityHidden(true)
    }
}

struct HoverActions: View {
    struct Action: Identifiable {
        let symbol: String
        let label: String
        let run: () -> Void
        var id: String { symbol }
    }
    let actions: [Action]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(actions) { action in
                Button(action: action.run) {
                    Image(systemName: action.symbol).font(.system(size: 13))
                        .frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(action.label)
                .accessibilityLabel(action.label)
            }
        }
        .padding(.horizontal, 2)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var button: String?
    var linkStyle = false
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: T.s) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(title).font(.headline).multilineTextAlignment(.center)
            Text(message).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let button {
                if linkStyle {
                    Button(button, action: action).buttonStyle(.link).font(.caption)
                } else {
                    Button(button, action: action).buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(.horizontal, T.l * 2)
        .frame(maxWidth: .infinity, minHeight: 220)
    }
}

struct UndoBar: View {
    var error: String?
    var canRetry = true
    let undo: () -> Void
    var body: some View {
        HStack(spacing: T.xs) {
            if let error {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red).accessibilityHidden(true)
                Text(error).foregroundStyle(.red).lineLimit(2).truncationMode(.middle)
            } else {
                Text("Moved to Trash").foregroundStyle(.secondary)
            }
            if canRetry {
                Text("·").foregroundStyle(.tertiary)
                Button(error == nil ? "Undo" : "Try again", action: undo).buttonStyle(.link)
            }
        }
        .font(.caption)
        .padding(.horizontal, T.m)
        .frame(maxWidth: .infinity, minHeight: T.footerHeight)
        .transition(.opacity)
    }
}

/// Placeholder tiles while the first scan runs; only shown if it takes longer than 150 ms.
struct LoadingGrid: View {
    @State private var visible = false
    @State private var pulse = false

    var body: some View {
        let columns = Array(repeating: GridItem(.fixed(T.thumb.width), spacing: T.s), count: T.columns)
        LazyVGrid(columns: columns, spacing: T.rowSpacing) {
            ForEach(0..<6, id: \.self) { _ in
                VStack(spacing: T.xs) {
                    RoundedRectangle(cornerRadius: T.tileRadius).fill(T.tileFill)
                        .frame(width: T.thumb.width, height: T.thumb.height)
                    RoundedRectangle(cornerRadius: 3).fill(T.tileFill).frame(width: 60, height: 8)
                        .frame(height: T.captionHeight)
                }
            }
        }
        .padding(T.m)
        .opacity(visible ? (pulse ? 0.5 : 1) : 0)
        .accessibilityLabel("Loading screenshots")
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            visible = true
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true }
        }
    }
}
#endif
