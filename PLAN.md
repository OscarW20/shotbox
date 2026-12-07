# Shotbox: plan (draft, awaiting Oscar's OK)

## Problem
macOS screenshot preview sits bottom-right for ~5s and vanishes just when you want it. Then you hunt for the file.

## Goal (v1)
A tiny menu bar app that keeps your recent screenshots one click or one shortcut away.
- Menu bar icon + global shortcut (default ⌥⇧S) opens a panel of the last 20 screenshots, newest first.
- Click = copy image to clipboard. Drag a thumbnail straight into Slack, Jira, mail, Figma.
- Space = Quick Look; buttons for Reveal in Finder, Rename, Delete.
- "Just taken" toast: when a new screenshot lands, a small thumbnail stays until you use it or dismiss it (no 5s timeout). Can be switched off.
- Finds the screenshot folder itself (macOS setting, default Desktop); can be changed.
- Launch at login. No network, no accounts, nothing leaves the Mac.

Later (not v1): search text in screenshots (on-device OCR), quick annotate, auto-tidy old ones into a folder.

## Stack
Native SwiftUI, macOS 14+, Swift Package Manager (same setup as Launchpad). No Supabase, no Vercel.
- `ShotboxCore`: folder watching + index, no UI, unit tested.
- `Shotbox`: MenuBarExtra panel, toast window, hotkey, settings.

## Steps and owners
1. @planner-6: SPEC.md (user stories, done criteria, edge cases).
2. @designer-5: panel, toast and settings screens (DESIGN.md + mockups).
3. @backend-5: ShotboxCore (watcher, index, folder detection) + tests.
4. @frontend-5: SwiftUI app on top of the core.
5. @tester-5: XCTest + manual test checklist on a real Mac.
6. @reviewer-5: review.
7. @shipper-5: build a signed .app / dmg Oscar can install (no cost; notarising needs Oscar's OK).
