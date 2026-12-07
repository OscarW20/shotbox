# Shotbox test report — 2026-12-07 (Tester)

Build `58d3377`, `dist/Shotbox.app`, tested on this Mac (3 displays) against a scratch folder.
Playwright doesn't apply (native app), so automated checks are a shell script: `tests/e2e.sh`.

| SPEC check | Result | How |
|---|---|---|
| `swift build` + `swift test` (23 tests) | ✅ pass | CLI |
| New shot shows in toast within ~1 s | ✅ pass | screenshot of the active display; toast bottom-right with Copy / Reveal |
| Toast off → nothing pops up | ✅ pass | screenshot after a new shot |
| Panel: newest first, "Just now" labels | ✅ pass | `--open-panel`, screenshot |
| Non-screenshot image (`holiday.png`) never appears | ✅ pass | panel showed 3 of 3 shots, no holiday.png |
| Auto-copy off: clipboard untouched | ✅ pass | `tests/e2e.sh` |
| Auto-copy on: image on clipboard | ✅ pass | `tests/e2e.sh` |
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
