# Window layouts menu bar app (display name: Focus Tiles)

Personal native macOS menu bar app: launches apps and snaps their windows into saved layouts.

## Commands

- `swift run App --snapshot <folder> [bundle IDs]`: draw each screen to PNGs with sample data
  (debug only). `docs/` is a static one-page site using these images, served by GitHub Pages; no external requests.
- `swift build`: compile
- `swift test`: unit tests (needs Xcode)
- `scripts/build.sh`: release build, bundle and sign into `build/`
- `scripts/build.sh --adhoc`: compile and bundle check without a certificate
- `scripts/install.sh`: build and copy to `~/Applications`
- Logs: `log stream --info --predicate 'subsystem == "com.dlog.windowlayouts"'`

## Architecture

- `Sources/Core`: pure logic, no AppKit. `Models`, `ScreenGeometry` (the only coordinate
  conversion), `WindowMatcher`, `Visibility` (which apps to hide), `DisplaySetup` (dock/undock keys), `TileEditing` (snapping, presets), `ProfileMerge` (import), `Snapping` (window actions, drag zones), `ProfileValidator` (strict JSON).
- `Sources/App`: `AppModel` (state and actions), `LayoutStore` (only file access),
  `AXWindow` (Accessibility wrapper), `Capture`, `RestoreEngine` (one `AppWorker` actor per
  app, each on its own queue), `AppHider`, `HotkeyCenter` (Carbon hotkeys), `EditorView`, `ImportPreviewView`, `LoginItem`, `Theme` (all colours and shared controls), `MainWindowView` (the app window: layouts, snapping, dimming, monitors, general),
  `SnapController` (manual snapping; settings in UserDefaults),
  `FocusDimmer` (dims behind the focused window), `FocusSession` (timed hiding),
  `AppRules` (per-app placement on new windows; the one opt-in exception to "no auto tiling"),
  `AppCatalog` (app lookup by bundle ID), other views.
- Display name, bundle ID and version: `scripts/config.sh`. Never change the bundle ID.
- SwiftPM plus a bundling script; no Xcode project.

## Hard constraints

- Public APIs only. No disabling SIP, no private Spaces APIs. Desktops are simulated by
  hiding and showing apps.
- Fully generic: never hardcode an app, keep a supported-apps list, or ask which apps are used.
- Everything is done in the GUI; no hand-edited config.
- No iCloud, network calls, telemetry or auto-updater.
- No third-party dependencies without asking first.
- Positions are fractions of the screen's visible frame, never pixels.
- App Sandbox off, hardened runtime on, stable signing identity.
- Store JSON in Application Support behind `LayoutStore`. Log with `os.Logger`; never log
  or store window titles.
- Identify apps by bundle ID only. A profile never contains paths, commands, URLs or scripts.
  Imported files are untrusted: validate everything through `ProfileValidator`.

## Undocumented attribute names

`AXFullScreen` and `AXEnhancedUserInterface` are read and set through the public
Accessibility API but are not in its headers.

## Phases

Stop at the end of each phase, list what to test by hand, and wait for approval.

1. Capture and restore (done, tested by hand)
2. Desktops: hide other layouts' apps, move shared apps, show active layout, hotkeys (done, tested by hand)
3. Editor with visual preview, import/export with preview, launch at login (built)
4. Rectangle-style manual snapping, written from scratch (built)
5. Switch layouts when displays are connected or removed (built)
   Each layout can hold its own arrangement per monitor setup (schema version 2; version 1
   files still load). `Layout.windows(for:)` picks the one to use.
6. Focus Filter, so turning on a Focus can select a layout (built; `FocusFilter.swift` must stay
   self-contained because `scripts/build.sh` compiles it alone for App Intents metadata)

Also built: dimming, focus sessions, per-app rules.
A glow border around the active window was tried and removed: too much.
Not possible with public APIs: keeping another app's window always on top.

Restoring browser tabs, folders or documents stays out of scope.

Out of scope: real Spaces, automatic tiling of new windows, App Store, restoring documents or tabs.
- When `docs/style.css` or `docs/site.js` changes, update its `?v=` in `docs/index.html`
  (first 8 characters of `shasum`), or browsers keep the old copy.
