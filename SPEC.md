# Shotbox: spec v1 (final, approved by Oscar 2026-12-07)

## Goal
For Oscar (and any Mac user) who takes a screenshot, gets distracted, and then can't find it once the
5-second corner thumbnail disappears. Shotbox is a small menu bar app that keeps recent screenshots one
click or one shortcut away, ready to copy, drag or open. Local only: no network, no accounts.

## Must have
1. **Panel**: menu bar icon or ⌥⇧S opens a panel with the last 20 screenshots, newest first
   (thumbnail + "2 min ago"). Esc or clicking away closes it.
2. **Use a shot**: click = copy the image to the clipboard (brief "Copied" tick). Drag a thumbnail
   into any app (Slack, Jira, Figma, Mail, Finder) and it drops the real file.
3. **Actions per shot**: Space = Quick Look; Reveal in Finder; Rename (inline); Delete (moves to Trash).
   Arrow keys move the selection, Return copies. After Delete, an "Undo" bar shows for 5 s and puts
   the file back from the Trash.
4. **"Just taken" toast**: a new screenshot shows a thumbnail in the bottom-right that stays until you
   click, drag, or close it. Same actions as the panel. A newer shot replaces it. On/off in Settings.
5. **Finds the folder by itself**: reads the macOS screenshot location (`com.apple.screencapture
   location`, default Desktop). Only picks up screenshots (Spotlight's "is screen capture" flag, with a
   filename fallback), not every image on the Desktop. Folder can be changed in Settings.
6. **Settings**: folder, shortcut (default ⌥⇧S, changeable), toast on/off (on), auto-copy new
   screenshots to the clipboard (off), open at login (on).
7. **First run**: two steps. (a) Ask for folder access once, with a plain sentence on why. (b) Suggest
   turning off the macOS floating thumbnail, with a button that opens the ⌘⇧5 options. Skippable.
   Why: while the macOS thumbnail shows, the file isn't saved yet, so Shotbox can only react after it goes.

## Not now
Text search in screenshots (OCR), markup/annotate, auto-tidy into folders, screen recordings (.mov),
screenshots taken straight to the clipboard, iCloud sync, more than 20 shots or a time-based limit,
App Store release.

## User flows
1. **Paste a fresh shot**: ⌘⇧4 → toast appears and stays → drag it into Slack (or click to copy, ⌘V).
2. **Find one from earlier**: ⌥⇧S → arrow to the shot → Return → ⌘V in Jira.
3. **Clean up**: ⌥⇧S → select a bad shot → Delete → it goes to Trash and leaves the list.

## Data
No database, no Supabase (nothing leaves the Mac). The list is built from the folder on launch and kept
up to date by watching it; nothing is copied. Settings live in UserDefaults. If a file is renamed,
moved or deleted outside Shotbox, the list updates within ~1 second.

## Screens
- **Panel**: grid/list of 20 thumbnails, hover actions, empty state ("No screenshots yet: try ⌘⇧4").
- **Toast**: one floating thumbnail with copy / reveal / close, bottom-right, above other windows.
- **Settings**: the 5 options above.
- **First-run sheet**: folder access + floating-thumbnail tip.

## Done means
- Take a screenshot: it shows in the toast and at the top of the panel within 1 second of the file landing.
- Click → ⌘V in TextEdit pastes the image. Drag into Finder and Slack drops the PNG file.
- Space opens Quick Look; Rename changes the file on disk; Delete puts it in the Trash and Undo restores it.
- With auto-copy on, ⌘V right after a screenshot pastes it; with it off (default), the clipboard is untouched.
- Toast stays until used/closed; with toast off, nothing pops up.
- Non-screenshot images in the same folder never appear.
- Changing the macOS screenshot folder (⌘⇧5 → Options) is picked up after relaunch at the latest.
- ⌥⇧S works from any app; survives a restart thanks to open at login.
- No network calls (checked with Little Snitch or `nettop`). Panel opens in under 200 ms with 20 shots.
- ShotboxCore unit tests pass (`swift test`): folder detection, screenshot filter, ordering, updates.

## Decisions (Oscar approved the defaults, 2026-12-07)
1. First run suggests turning off the macOS floating thumbnail, with a button to open the setting.
2. Shortcut is ⌥⇧S, changeable in Settings.
3. Auto-copy new screenshots: off by default, available as a setting.
4. Keep the last 20 screenshots.

No open questions.
