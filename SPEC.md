# Shotbox: spec v1 (draft, waiting for Oscar's OK on PLAN.md)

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
   Arrow keys move the selection, Return copies.
4. **"Just taken" toast**: a new screenshot shows a thumbnail in the bottom-right that stays until you
   click, drag, or close it. Same actions as the panel. A newer shot replaces it. On/off in Settings.
5. **Finds the folder by itself**: reads the macOS screenshot location (`com.apple.screencapture
   location`, default Desktop). Only picks up screenshots (Spotlight's "is screen capture" flag, with a
   filename fallback), not every image on the Desktop. Folder can be changed in Settings.
6. **Settings**: folder, shortcut (changeable), toast on/off, open at login (on by default).
7. **First run**: asks for folder access once, with a plain sentence on why. Tip to turn off the macOS
   floating thumbnail (see open question 1).

## Not now
Text search in screenshots (OCR), markup/annotate, auto-tidy into folders, screen recordings (.mov),
screenshots taken straight to the clipboard, iCloud sync, more than 20 shots, App Store release.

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
- **Settings**: the 4 options above.
- **First-run sheet**: folder access + floating-thumbnail tip.

## Done means
- Take a screenshot: it shows in the toast and at the top of the panel within 1 second of the file landing.
- Click → ⌘V in TextEdit pastes the image. Drag into Finder and Slack drops the PNG file.
- Space opens Quick Look; Rename changes the file on disk; Delete puts it in the Trash.
- Toast stays until used/closed; with toast off, nothing pops up.
- Non-screenshot images in the same folder never appear.
- Changing the macOS screenshot folder (⌘⇧5 → Options) is picked up after relaunch at the latest.
- ⌥⇧S works from any app; survives a restart thanks to open at login.
- No network calls (checked with Little Snitch or `nettop`). Panel opens in under 200 ms with 20 shots.
- ShotboxCore unit tests pass (`swift test`): folder detection, screenshot filter, ordering, updates.

## Open questions for Oscar
1. **macOS's own thumbnail**: while it's showing, macOS hasn't saved the file yet, so Shotbox can only
   react once it disappears. Best result is turning it off (⌘⇧5 → Options → untick "Show Floating
   Thumbnail") so Shotbox's toast appears instantly. OK to suggest that on first run?
2. ⌥⇧S as the shortcut: fine, or do you already use it?
3. Should the toast also auto-copy the new screenshot to the clipboard, so ⌘V just works?
4. Is 20 the right number, or "everything from the last 7 days"?
