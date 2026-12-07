#if os(macOS)
import AppKit
import ShotboxCore
import SwiftUI

/// DESIGN.md §6: folder access, then the macOS floating-thumbnail tip (skipped if it's already off), then done.
struct OnboardingView: View {
    enum Step { case access, tip, done }

    @Bindable var model: AppModel
    let finish: () -> Void
    @State private var step: Step = .access
    @State private var denied = false
    @State private var working = false

    var body: some View {
        VStack(spacing: T.l) {
            Group {
                switch step {
                case .access: accessStep
                case .tip: tipStep
                case .done: doneStep
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
            dots
        }
        .padding(24)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Step 1

    private var accessStep: some View {
        VStack(spacing: T.m) {
            Image(systemName: "camera.viewfinder").font(.system(size: 48)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Keep your screenshots handy").font(.title2.weight(.semibold))
            Text(denied
                 ? "Shotbox can't work without this folder. You can allow it later from the menu bar icon."
                 : "Shotbox shows your recent screenshots from your menu bar, so they don't disappear after a few seconds. It needs to see the folder they are saved in. Nothing leaves your Mac.")
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text("Folder: \(ScreenshotFolder.displayPath(model.library.folder))")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                if denied {
                    Button("Not now") { nextAfterAccess() }
                }
                Button("Choose another…") { Task { await choose() } }
                Button("Allow access") { Task { await allow() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(working)
            }
        }
    }

    private func allow() async {
        working = true
        defer { working = false }
        await model.start() // first read of the folder: macOS asks for access here
        if model.library.status == .noAccess {
            denied = true
        } else {
            nextAfterAccess()
        }
    }

    private func choose() async {
        await model.chooseFolder()
        await allow()
    }

    private func nextAfterAccess() {
        withAnimation(T.spring) { step = SystemThumbnail.isOn ? .tip : .done }
    }

    // MARK: Step 2

    private var tipStep: some View {
        VStack(spacing: T.m) {
            Text("Make Shotbox even faster").font(.title2.weight(.semibold))
            Text("macOS waits about 5 seconds before saving a screenshot while its own corner preview is up. Turn that preview off and Shotbox shows the new shot straight away.")
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: T.l) {
                Text("1. Press ⌘⇧5")
                Text("2. Options")
                Text("3. Untick \u{201C}Show Floating Thumbnail\u{201D}")
            }
            .font(.callout)
            OptionsMenuIllustration()
            HStack {
                Spacer()
                Button("Maybe later") { withAnimation(T.spring) { step = .done } }
                Button("Open screenshot options") {
                    SystemThumbnail.openOptions()
                    withAnimation(T.spring) { step = .done }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: Done

    private var doneStep: some View {
        VStack(spacing: T.m) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("You're all set.").font(.title2.weight(.semibold))
            Text("Press \(model.prefs.hotKey.display) any time, or click the icon in the menu bar.")
                .multilineTextAlignment(.center)
            HStack {
                Spacer()
                Button("Done", action: finish).keyboardShortcut(.defaultAction)
            }
        }
    }

    private var dots: some View {
        let steps: [Step] = SystemThumbnail.isOn || step == .tip ? [.access, .tip, .done] : [.access, .done]
        return HStack(spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, s in
                Circle().fill(s == step ? Color.primary : Color.secondary.opacity(0.4)).frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A small drawing of the Screenshot app's Options menu with the item to untick highlighted.
struct OptionsMenuIllustration: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            row("Show Mouse Pointer", checked: false, highlighted: false)
            row("Remember Last Selection", checked: true, highlighted: false)
            row("Show Floating Thumbnail", checked: true, highlighted: true)
        }
        .font(.callout)
        .padding(6)
        .frame(width: 260)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Screenshot options menu, with Show Floating Thumbnail highlighted")
    }

    private func row(_ title: String, checked: Bool, highlighted: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark").opacity(checked ? 1 : 0).font(.caption.weight(.bold))
            Text(title)
            Spacer()
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .foregroundStyle(highlighted ? Color.white : Color.primary)
        .background(highlighted ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 4))
    }
}
#endif
