# Shotbox: design v1 (final, approved by Oscar 2026-12-07)

Native macOS 14+, SwiftUI. It should feel like part of macOS: system materials, SF Symbols, system
fonts and colours, automatic light/dark mode. No brand colours, no custom chrome.
Built from SPEC.md (final). Oscar's answers: first run suggests turning off the macOS floating
thumbnail; shortcut ⌥⇧S; auto-copy off by default with a setting; keep the newest 20 screenshots.

---

## 1. Tokens (SwiftUI, not Tailwind: this is a native app)

| Token | Value | Use |
|---|---|---|
| `space.xs` | 4 pt | icon to label, tile inner gap |
| `space.s` | 8 pt | grid gutter, button gaps |
| `space.m` | 12 pt | panel padding |
| `space.l` | 16 pt | toast padding, sheet sections |
| `radius.tile` | 8 pt | thumbnails |
| `radius.window` | 12 pt | panel, toast (matches macOS 14 popovers) |
| `thumb.panel` | 144 × 90 pt (16:10, aspect-fit inside, centred) | panel tiles |
| `thumb.toast` | 240 × 150 pt | toast image |
| Background | `.regularMaterial` | panel, toast |
| Tile fill | `Color(nsColor: .quaternaryLabelColor).opacity(0.5)` behind image | letterboxing |
| Selection | 2 pt stroke `Color.accentColor` + `.accentColor.opacity(0.12)` fill | keyboard/selected tile |
| Hover | `.primary.opacity(0.06)` fill | hovered tile |
| Success | `Color.green` (system) | "Copied" tick |
| Destructive | `Color.red` (system) | Delete only |
| Title | `.headline` (13 pt semibold) | panel header |
| Body | `.body` (13 pt) | sheet text, rename field |
| Caption | `.caption` (10 pt) + `.secondary` | "2 min ago" |
| Motion | `.spring(duration: 0.25)`; none when Reduce Motion is on | toast in/out, copied tick |

All colours are semantic system colours, so dark mode, increased contrast and accent colour just work.

---

## 2. Menu bar icon

- SF Symbol `photo.on.rectangle.angled`, template image (monochrome, follows the menu bar).
- New shot since the panel was last opened: small dot badge (6 pt, `accentColor`) bottom-right of the
  icon. Cleared when the panel opens.
- Click → panel. Right-click / ⌃-click → small menu: Settings…, Open Screenshot Folder, Quit Shotbox.
- Accessibility label: "Shotbox, recent screenshots" (+ ", new screenshot" when badged).

---

## 3. Panel (the main screen)

`MenuBarExtra(.window)` anchored to the icon. Fixed width **480 pt**; height fits content, max 560 pt
then scrolls. Same panel opens from ⌥⇧S (anchored to the icon either way, so it's always in one place).

```
┌──────────────────────────────────────────────┐
│ Recent screenshots                 [⌂]  [⚙]  │  header 36 pt: title · Open folder · Settings
├──────────────────────────────────────────────┤
│ ┌────────┐ ┌────────┐ ┌────────┐             │  3-column grid, 144×90 tiles,
│ │ ▓▓▓▓▓▓ │ │ ▓▓▓▓▓▓ │ │ ▓▓▓▓▓▓ │             │  8 pt gutter, 12 pt padding
│ └────────┘ └────────┘ └────────┘             │
│  Just now   2 min ago  Yesterday             │  caption under each tile, 1 line
│ ┌────────┐ ┌────────┐ ┌────────┐             │
│ │ ▓▓▓▓▓▓ │ │ ▓▓▓▓▓▓ │ │ ▓▓▓▓▓▓ │             │  up to 20 tiles = 7 rows, scrolls
│ └────────┘ └────────┘ └────────┘             │
├──────────────────────────────────────────────┤
│ Click to copy · Drag into any app · Space to │  footer hint 28 pt, .caption .secondary
│ preview                                      │  (hidden after 10 opens)
└──────────────────────────────────────────────┘
```

Newest is top-left, reading order left→right, top→bottom.

### Tile (`ShotTile`)
- Thumbnail, aspect-fit, `radius.tile`. Caption below: relative time ("Just now", "2 min ago",
  "Yesterday 14:02", then "3 Dec"). Filename is in the tooltip (`.help`) and accessibility label, not shown,
  because screenshot names are long and identical-looking.
- **Hover**: hover fill, plus a row of 3 small icon buttons over the top-right corner on a
  `.ultraThinMaterial` capsule: `eye` (Quick Look), `folder` (Reveal), `ellipsis` (menu: Rename…, Copy,
  Reveal in Finder, Move to Trash). Icons 13 pt, hit area 24×24.
- **Click** = copy. The thumbnail dims slightly and a green `checkmark.circle.fill` (28 pt) fades in
  centred with the label "Copied" for 1.2 s. Panel stays open (you might want a second one); VoiceOver
  announces "Copied".
- **Drag** = drags the file URL (real PNG) with the thumbnail as drag image. Panel stays open during the
  drag, closes after a successful drop into another app.
- **Right-click** = same menu as `ellipsis`.
- **Selected** (keyboard): selection stroke. First tile is selected when the panel opens.
- **Rename**: caption turns into a text field with the filename minus extension, all selected.
  Return saves, Esc cancels. Error (name taken / invalid) shows red caption text under the field:
  "A file with that name already exists." Field keeps focus.
- **Delete**: no confirm dialog (it's the Trash, so it's undoable). Tile shrinks out (0.2 s), grid closes
  the gap, and a bar appears in the footer: "Moved to Trash · Undo" for 5 s. Undo puts it back.

### Keyboard (whole panel)
| Key | Action |
|---|---|
| ← → ↑ ↓ | move selection |
| Return or ⌘C | copy selected |
| Space | Quick Look (Space again or Esc closes it) |
| ⌘R | reveal in Finder |
| F2 or ⌘⏎ | rename |
| ⌘⌫ | move to Trash |
| ⌘, | settings |
| Esc | close panel |

Focus ring follows the selection; every action is also in the right-click menu, so nothing is
keyboard- or mouse-only.

### States
- **Loading** (first launch, index building; usually < 200 ms so only shown after 150 ms): 6 tile-sized
  placeholders with a soft shimmer (static grey when Reduce Motion is on). No spinner.
- **Empty**: centred in a 220 pt tall area: SF Symbol `camera.viewfinder` 40 pt `.tertiary`,
  title "No screenshots yet" (`.headline`), body "Take one with ⌘⇧4 and it shows up here."
  (`.secondary`), and a link-style button "Screenshot folder: Desktop ▸ Change" (opens Settings).
- **Error: no folder access**: `lock.fill` icon, "Shotbox can't see your screenshot folder",
  body "Give it access so it can show your screenshots.", primary button "Allow access…" (opens the
  folder picker, same as first run).
- **Error: folder missing** (deleted or on an unplugged drive): `questionmark.folder`, "Can't find
  ~/Pictures/Shots", button "Choose folder…". Falls back to nothing, never silently to Desktop.
- **File vanished** between listing and click: tile shows "No longer available" caption and fades out
  within 1 s (watcher catches up). Copy does nothing; no alert.
- **Fewer than 3**: grid stays left-aligned; panel height shrinks to fit.

---

## 4. "Just taken" toast

Borderless `NSPanel`, non-activating (never steals focus from what you're typing in), floating level,
all Spaces, bottom-right of the screen with the mouse pointer, **16 pt** from the right and bottom of the
visible frame (above the Dock). Size 272 × 214 pt.

```
                              ┌──────────────────────────┐
                              │ ┌──────────────────────┐ │ (✕) close, top-left corner,
                              │ │                      │ │     on hover only (like macOS)
                              │ │   thumbnail 240×150  │ │
                              │ │                      │ │
                              │ └──────────────────────┘ │
                              │  [⧉ Copy] [▢ Reveal] [⌘] │ 32 pt bar: Copy · Reveal · ellipsis
                              └──────────────────────────┘
```

- **Appears**: slides in 24 pt from the right + fades (spring 0.25 s); fade only with Reduce Motion.
  No sound: macOS already plays one.
- **Stays** until used or closed. No timer.
- **Auto-copy on** (Settings): the image is copied as the toast appears, and the Copy button starts in its
  "Copied ✓" state (green tick, label "Copied"). Clicking it again re-copies. Auto-copy off: clipboard is
  never touched until you click or press a copy key.
- **Click image** = copy (same "Copied" tick as the panel), toast stays 1.2 s then slides out.
- **Drag image** out = drops the file; toast slides out after a successful drop.
- **Close** (✕, or ⌘W / Esc only if you've clicked into it): slides out. Screenshot stays in the panel.
- **Ellipsis**: Quick Look, Rename…, Move to Trash.
- **Newer shot** while showing: image cross-fades to the new one (no second toast stacking). A small
  "+1" pill top-right for a moment tells you the previous one is in the panel.
- **Multiple displays**: shows on the display where the mouse is.
- **Full-screen apps**: still shows (floating, all Spaces).
- VoiceOver: announces "New screenshot. Copy, Reveal, More, Close." Toast is reachable from the
  menu bar icon too, so no one is stuck if they can't hit the corner.
- **Off in Settings**: nothing appears; the menu bar badge dot still shows.

---

## 5. Settings

Standard `Settings` scene, single pane, `Form` with `.formStyle(.grouped)`, 460 pt wide.

```
General
  Screenshot folder     ~/Desktop                       [Change…]
                        Found from your macOS screenshot settings.
  Shortcut              [ ⌥⇧S ]  (click, then press keys)  [Reset]
  Open at login         [■]

New screenshots
  Show "just taken" thumbnail   [■]
                                Stays in the corner until you use or close it.
  Auto-copy new screenshots     [□]   (off by default)
                                Puts each new screenshot on the clipboard, so ⌘V just works.
                                Works even when the thumbnail is off.

About
  Shotbox 1.0 · Everything stays on your Mac.
```

- Folder row: path shown with `~`, truncated in the middle. If it differs from the macOS setting,
  helper text reads "macOS saves screenshots to ~/Desktop. Shotbox is watching a different folder."
  with a "Use macOS folder" button.
- Shortcut recorder states: idle (shows keys), recording ("Type shortcut…", accent stroke),
  conflict ("⌥⇧S is used by another app" in red under it, old shortcut kept).
- Changes apply immediately, no Save button.

---

## 6. First-run sheet

Single small window, centred, 420 pt wide, shown once. Two steps, one screen each, dots at the bottom.

**Step 1: Folder access**
```
        [camera.viewfinder 48pt]
     Keep your screenshots handy
  Shotbox shows your recent screenshots from
  your menu bar, so they don't disappear after
  a few seconds. It needs to see the folder they
  are saved in. Nothing leaves your Mac.

  Folder: ~/Desktop
                         [Choose another…] [Allow access]   ← primary
```
If access is denied: same screen, text changes to "Shotbox can't work without this folder. You can
allow it later from the menu bar icon." Button: "Not now" closes; the panel shows the no-access state.

**Step 2: macOS thumbnail tip** (skipped automatically if the macOS floating thumbnail is already off,
i.e. `com.apple.screencapture show-thumbnail` is `false`)
```
     Make Shotbox even faster
  macOS waits about 5 seconds before saving a
  screenshot while its own corner preview is up.
  Turn that preview off and Shotbox shows the new
  shot straight away.

  1. Press ⌘⇧5   2. Options   3. Untick "Show Floating Thumbnail"
  [small illustration of the Options menu with the item highlighted]

                     [Maybe later]  [Open screenshot options]  ← opens the Screenshot app (⌘⇧5) for you
```
Last step ends with "You're all set. Press ⌥⇧S any time." and a Done button; the panel then opens once
so the user sees where things are.

---

## 7. Accessibility checklist (for Frontend and Tester)

- Every tile: label "Screenshot, 2 minutes ago, Screenshot 2026-12-07 at 16.40.12", hint "Click to copy".
  Actions exposed as accessibility custom actions (Quick Look, Reveal, Rename, Move to Trash).
- All icon buttons have labels and `.help` tooltips.
- Full keyboard use (table above); visible focus/selection at all times.
- Respects Reduce Motion, Reduce Transparency (materials fall back to solid `windowBackgroundColor`),
  Increase Contrast, and Dynamic Type isn't a macOS thing, but layout must not clip at Large text size
  in Accessibility settings.
- Contrast: only system label colours on materials; no text on top of thumbnails except the "Copied"
  badge, which sits on its own solid capsule.

---

## 8. Components for Frontend

| Component | Used in | Notes |
|---|---|---|
| `ShotTile` | panel | thumbnail, caption, hover actions, selection, copy tick, rename field |
| `ShotGrid` | panel | `LazyVGrid` 3 × 144 pt, keyboard selection, states |
| `CopiedBadge` | tile, toast | green tick + "Copied", 1.2 s |
| `HoverActions` | tile, toast | material capsule of icon buttons |
| `EmptyState` | panel | icon, title, body, optional button (reused for both errors) |
| `UndoBar` | panel footer | "Moved to Trash · Undo", 5 s |
| `ToastWindow` | toast | non-activating NSPanel + SwiftUI content |
| `ShortcutRecorder` | settings | idle / recording / conflict |
| `OnboardingSheet` | first run | 2 steps + done |

Mockups are the ASCII layouts above; the token table in section 1 is the source of truth for sizes.

## 9. Decisions (final)
- 20 screenshots kept in the panel; no "Keep" setting in v1.
- Shortcut ⌥⇧S by default, changeable in Settings.
- Auto-copy off by default; switch in Settings → New screenshots.
- First run has two steps: folder access, then the macOS thumbnail tip (both skippable).
- Settings has 5 options: folder, shortcut, open at login, show "just taken" thumbnail, auto-copy.
