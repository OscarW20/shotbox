# Shotbox

A small macOS menu bar app that keeps your recent screenshots on hand, so they don't vanish after
the 5-second corner thumbnail. Local only. See SPEC.md, DESIGN.md and CORE_API.md.

## Build and run

```sh
swift build && swift test          # library + app; add --disable-sandbox inside an agent sandbox
scripts/build-app.sh               # makes dist/Shotbox.app (needed for "Open at login")
scripts/build-app.sh --install     # same, then copies it to ~/Applications
open dist/Shotbox.app
```

For testing: `dist/Shotbox.app/Contents/MacOS/Shotbox --open-panel` opens the panel once it has loaded.
Reset to a fresh first run with `defaults delete com.oscarw.shotbox`.

## App layout (`Sources/Shotbox`)

| File | What |
|---|---|
| `ShotboxApp.swift` | entry point (accessory app, no Dock icon) |
| `AppDelegate.swift` | wires the panel, toast, hotkey, settings and first-run windows |
| `AppModel.swift` | shared state and actions: copy, reveal, Quick Look, rename, Trash + Undo, folder |
| `PanelController.swift` | menu bar icon + badge, the panel window, its keyboard shortcuts and closing rules |
| `PanelView.swift` | design tokens, grid, tiles, empty/error/loading states, Undo bar |
| `Toast.swift` | the "just taken" toast: non-activating panel that never takes focus |
| `SettingsView.swift` | Settings page and shortcut recorder |
| `OnboardingView.swift` | first run: folder access, then the macOS thumbnail tip |
| `DragClickView.swift` | click-to-copy / drag-the-file-out layer (knows when a drop succeeded) |
| `Services.swift` | global hotkey (Carbon), clipboard, thumbnails, Quick Look, open at login, relative times |
| `Preferences.swift` | UserDefaults-backed settings, `KeyCombo`, macOS floating-thumbnail check |

## Notes
- The ⌥⇧S hotkey uses Carbon `RegisterEventHotKey`: works from any app, needs no Accessibility permission.
- The app isn't sandboxed; reading the Desktop asks for macOS folder access once (first run, "Allow access").
- Open at login uses `SMAppService` and only works from the `.app` bundle, not `swift run`.
