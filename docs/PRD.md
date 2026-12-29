# IonCapture — Product Requirements (v1)

A native macOS menu bar screenshot utility replicating **CleanShot X's basic capture features**.
Strictly local: **no cloud, no accounts, no post-capture editor.** The only network
access is the opt-in updater, added after v1.

## Goals

Fast, keyboard-driven screen capture that stays out of the way, with a CleanShot-style
Quick Access Overlay for grabbing the result without an editor.

## v1 Features

### Capture modes
| Mode | Behavior | Default hotkey |
|---|---|---|
| Capture Area | Full-screen dimmed overlay, crosshair + drag selection, live W×H readout, Esc cancels | ⌘⇧4-style: ⌃⇧A |
| Capture Window | Hover highlights window under cursor, click captures it | ⌃⇧W |
| Capture Fullscreen | Captures the display under the cursor (pref: all displays) | ⌃⇧F |
| Capture Previous Area | Repeats the last area selection instantly | ⌃⇧R |
| Timed Capture | 3s / 10s delay, then fullscreen capture | menu only |

### Menu bar app
- `NSStatusItem` only — no Dock icon (`LSUIElement`).
- Menu: capture actions, recent captures (last 10, click to reveal in Finder), Preferences, Quit.

### Post-capture (no editor)
- **Quick Access Overlay**: floating thumbnail in bottom-left corner; draggable into
  other apps (drag-and-drop file promise), buttons: Copy, Save/Reveal, Close.
  Auto-dismiss after configurable delay. Optional (can be disabled).
- Copy to clipboard and/or save to disk (both configurable).
- Notification + capture sound (each toggleable).

### Preferences (SwiftUI window)
- Save location (default `~/Desktop`), file format (PNG/JPEG + quality),
  filename template (`IonCapture <date> at <time>`), retina scale option (1x downsample toggle).
- After-capture behavior: show overlay / copy / save toggles, overlay auto-dismiss delay.
- Customizable global hotkeys (recorder UI).
- Launch at login (`SMAppService`).
- Show mouse cursor in fullscreen captures (toggle).

### Permissions
- Screen Recording (TCC) — detect, explain, deep-link to System Settings pane.

## Non-goals (v1)
- Cloud upload, share links, accounts, analytics. (Update checks were a v1 non-goal
  too; an opt-in updater was added later.)
- Annotation/editor mode after capture.
- Scrolling capture, OCR, screen recording (video/GIF), GIF export, desktop-icon hiding,
  wallpaper tool, self-destructing files. (Recording is the most likely v2 item.)

## Constraints
- Swift 6 / SwiftUI + AppKit hybrid, ScreenCaptureKit for capture. macOS 14+ target.
- Buildable headlessly: `xcodebuild` via `DEVELOPER_DIR=/Applications/Xcode.app/...` or SPM.
- Core logic (settings, filename templating, capture geometry, history) in a
  UI-free module with unit tests (≥80% of that module).

## Success criteria
- App builds, launches as menu bar item, all capture modes produce correct PNG/JPEG
  files at Retina resolution on multi-display setups, hotkeys work globally,
  overlay drag-out works, no network activity apart from
  update checks the user agreed to.
