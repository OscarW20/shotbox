# Shotbox test report — 2026-12-07 (Tester)

Build `58d3377`, `dist/Shotbox.app`, tested on this Mac (3 displays) against a scratch folder.
Playwright doesn't apply (native app), so automated checks are a shell script: `Tests/e2e.sh`.

| SPEC check | Result | How |
|---|---|---|
| `swift build` + `swift test` (23 tests) | ✅ pass | CLI |
| New shot shows in toast within ~1 s | ✅ pass | screenshot of the active display; toast bottom-right with Copy / Reveal |
| Toast off → nothing pops up | ✅ pass | screenshot after a new shot |
| Panel: newest first, "Just now" labels | ✅ pass | `--open-panel`, screenshot |
| Non-screenshot image (`holiday.png`) never appears | ✅ pass | panel showed 3 of 3 shots, no holiday.png |
| Auto-copy off: clipboard untouched | ✅ pass | `Tests/e2e.sh` |
| Auto-copy on: image on clipboard | ✅ pass | `Tests/e2e.sh` |
| No network | ✅ pass | `lsof -i` on the process: no sockets |
| ⌥⇧S from another app | ⏳ manual | synthetic keypresses are blocked here |
| Drag out of panel / toast into Finder, Slack | ⏳ manual | needs a real mouse |
| Hover on panel/toast (earlier crash) | ⏳ manual | needs a real mouse |
| Click → ⌘V in TextEdit, Space Quick Look, Rename, Trash + Undo in the UI | ⏳ manual | core covered by unit tests |
| 20-shot cap, panel < 200 ms, open at login after restart | ⏳ manual | not measured |

Note: the panel and toast open on the display with the active app, not necessarily the main one.

## Manual checklist for Oscar (2 min)
1. `open dist/Shotbox.app`, take a screenshot (⌘⇧4) and wait for the macOS thumbnail to go.
2. Hover the toast, then drag it into Slack. Expected: no crash, file drops.
3. Switch to Chrome, press ⌥⇧S. Expected: panel opens.
4. Hover a tile, click it, ⌘V into TextEdit. Expected: image pastes.
5. Space → Quick Look. Delete → Undo. Expected: file returns from Trash.

## Update — e2e script made safe (review blocker)
- Test settings go in as launch arguments, so your saved Shotbox preferences are never written or deleted (checked: `defaults export` identical before and after).
- The whole clipboard is saved and restored by `Tests/clipboard.js`, including images and files (checked with a multi-format image on the clipboard).
- Cleanup runs on any exit, including Ctrl-C (checked: clipboard restored, no Shotbox left running, temp folder removed). A Shotbox you had running is relaunched.
- Test images are made from a system icon, so no Screen Recording permission is needed.
- Re-run on build `411b576`: 4 passed, 0 failed.
- The first commit missed the script (`tests/` vs `Tests/` case); it's tracked now.

## Update 2 — clipboard backup can't be lost (review blocker 2)
- `Tests/clipboard.js` checks every write; a failed backup leaves no manifest. Restore loads and checks the whole backup *before* clearing the clipboard, verifies the clipboard afterwards, and never deletes the backup.
- `Tests/e2e.sh` deletes the backup only after a verified restore. If restore fails it keeps the backup, prints the one-line command to restore it, and exits 3.
- New `Tests/clipboard-selftest.sh` (your own clipboard is backed up and restored around it): 6 passed, 0 failed —
  round trip keeps an image clipboard; failed backup write is reported; damaged backup fails without touching the clipboard; missing backup fails; e2e.sh with a broken restore exits 3 and keeps the backup; a normal e2e.sh run passes (4/4) and restores the image clipboard.
