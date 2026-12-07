# ShotboxCore: public API

Swift Package library, macOS 14+, no UI. `import ShotboxCore`.
Build and test: `swift build` / `swift test` (inside an agent sandbox add `--disable-sandbox`).

The app (Frontend) adds an executable target `Shotbox` to `Package.swift` that depends on `ShotboxCore`.

## Quick start

```swift
let folder = ScreenshotFolder.resolve(customFolder: settings.customFolder) // nil = macOS setting
let library = ScreenshotLibrary(folder: folder)            // keeps the newest 20
library.onNewScreenshot = { shot in toast.show(shot) }     // also where auto-copy goes
await library.start()                                      // loads + starts watching
// SwiftUI: library is @Observable, read library.shots / library.status / library.pendingUndo
```

## `Screenshot` (struct, Identifiable, Hashable, Sendable)
| Member | |
|---|---|
| `url: URL` | the file; also the `id`. A rename gives a new value |
| `createdAt: Date` | file creation date (falls back to modification date). Use for "2 min ago" |
| `name` | filename without extension (rename field) |
| `filename` | filename with extension (tooltip, accessibility label) |

## `ScreenshotFolder` (enum, static functions)
| Member | |
|---|---|
| `systemLocation()` | macOS screenshot folder (`com.apple.screencapture location`), `~` expanded; `~/Desktop` if unset |
| `systemNamePrefix()` | custom screenshot name prefix if the user set one, else nil |
| `resolve(customFolder:)` | the folder to watch: the Settings choice if set, else `systemLocation()`. A chosen folder that's gone is returned as-is (never silently Desktop) |
| `status(of:) -> Status` | `.ok`, `.missing`, `.noAccess` |
| `displayPath(_:)` | path with home shown as `~` (Settings row, "Can't find ~/Pictures/Shots") |

Settings "Use macOS folder": compare `resolve(customFolder:)` with `systemLocation()`.
Persisting the custom folder (UserDefaults) is the app's job.

## `ScreenshotLibrary` (@MainActor, @Observable class)
| Member | |
|---|---|
| `init(folder:limit: = 20, filter: = ScreenshotFilter(), fileManager:, debounce: = 0.2)` | |
| `shots: [Screenshot]` | newest first, at most `limit`. Updates within ~0.2 s of any change in the folder |
| `folder: URL` | the watched folder |
| `status: ScreenshotFolder.Status` | drives the panel's error states (missing / no access) |
| `pendingUndo: TrashedScreenshot?` | non-nil while the last Trash can be undone (show the Undo bar) |
| `onNewScreenshot: ((Screenshot) -> Void)?` | called once per screenshot that lands after `start()`. Not for files already there, folder switches, or renames |
| `start() async` | first load + watch. Safe to call again |
| `stop()` | stop watching |
| `reload() async` | rescan now. Call after first-run access is granted or the Mac wakes. If the folder is deleted, renamed or replaced, the watcher re-arms on the current folder by itself; while it's `.missing` the library re-checks every 2 s |
| `setFolder(_:) async` | switch folder from Settings; existing shots there don't fire `onNewScreenshot` |
| `rename(_:to:) throws -> Screenshot` | renames on disk, keeps the extension, updates `shots` in place. Tags the file (xattr `app.shotbox.screenshot`) so it still counts as a screenshot under any name, also after a relaunch. If the volume won't take the tag, the file ID is remembered in UserDefaults (`ShotboxCore.renamedScreenshotIDs`, last 200) instead |
| `moveToTrash(_:) throws` | to the Trash, removed from `shots`, sets `pendingUndo` |
| `undoTrash() throws -> Screenshot?` | puts it back (as "name 2.png" if the name was taken meanwhile); nil if nothing to undo. On `.failed` `pendingUndo` is kept so "Try again" works; on `.notFound` (gone from the Trash) it's cleared |
| `clearUndo()` | call when the 5 s Undo bar hides; the file stays in the Trash |

Errors are `ScreenshotLibrary.ActionError` (`LocalizedError`, plain-English messages):
`.invalidName`, `.nameTaken(String)`, `.notFound`, `.failed(String)`.

## `ScreenshotFilter` (struct, Sendable)
Which files count as screenshots: image types only (png, jpg, heic, tiff, gif, bmp, pdf; no `.mov`),
hidden files skipped, Spotlight's `kMDItemIsScreenCapture` = true, or a filename like
`Screenshot 2026-12-07 at 16.39.12.png` (default macOS prefixes in common languages, plus the user's
custom prefix), or tagged by a Shotbox rename. Screenshots renamed in Finder stay in the list for the
session (tracked by inode). "Screenshot ideas.png" doesn't count. `isScreenshot(_ url:) -> Bool`.

## `FolderScanner` / `FolderWatcher`
Lower level, used by the library. `FolderScanner.scan(folder:filter:limit:)` lists screenshots newest
first. `FolderWatcher(folder:debounce:onChange:)` calls back on the main actor after folder changes.

## Notes for the app
- The macOS floating thumbnail: the file only lands when it goes away, so `onNewScreenshot` fires then.
- Reading the Desktop triggers the macOS folder-access prompt the first time; call `reload()` after.
- Nothing here touches the network or the clipboard.
