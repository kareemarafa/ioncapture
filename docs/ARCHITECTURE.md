# IonCapture — Architecture

## Decision summary (from research phase, 2026-08-15)

Three open-source CleanShot X alternatives were cloned and evaluated in parallel
(Snapzy 2.7k★ BSD-3, better-shot 2.2k★ BSD-3, Capso 1.1k★ BUSL-1.1):

- **Adopt-as-foundation: rejected for all three.** Snapzy/Capso are 140k/59k-line
  codebases dominated by features we exclude (editor, recording, OCR, cloud).
  Capso's BUSL-1.1 license *forbids* deriving a screen-capture product from it
  until 2029 — concepts only, never code.
- **Fresh project, port patterns from Snapzy (BSD-3, attribution kept in
  `THIRD_PARTY_LICENSES.md`).** Key reference files are noted per-module below.

## Build system

Pure SwiftPM — no `.xcodeproj`. Full Xcode 27 exists at `/Applications/Xcode.app`
but `xcode-select` points at CLT; everything runs via
`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build|test`.
`Scripts/build-app.sh` assembles `IonCapture.app` (binary + `Info.plist` + icon),
then codesigns so the Screen Recording TCC grant survives rebuilds.

- Platform: macOS 14+ (`SCScreenshotManager` direct, no SCStream fallback).
- Swift 6 language mode, strict concurrency, `@MainActor` app layer.
- Tests: XCTest (swift-testing macros are flaky under mixed toolchains).

## Targets

```
Package.swift
├─ IonCaptureCore   (library, UI-free, ≥80% unit-tested)
├─ IonCapture       (executable, AppKit + SwiftUI)
└─ IonCaptureCoreTests
```

### IonCaptureCore (pure logic — everything testable lives here)
- `Settings/` — `AppSettings` (Codable, immutable struct + `with(...)` copies),
  `SettingsStore` protocol + UserDefaults impl, `ImageFormat` (png/jpeg+quality).
- `Naming/` — `FilenameTemplate` (`IonCapture %y-%m-%d at %H.%M.%S`), collision
  suffixing (`... 2.png`).
- `Geometry/` — `SelectionGeometry`: point→rect drag math, rect normalization,
  pixel alignment for Retina scales, multi-display coordinate conversion
  (Cocoa bottom-left ↔ CG top-left flip). Ref: Snapzy `pixelAlignedRect`.
- `History/` — `CaptureHistory` (ring buffer of recent capture URLs, Codable,
  prunes missing files).
- `Hotkeys/` — `HotkeyAction` enum (ids/names only; recorder UI is app-side).

### IonCapture (app shell — thin, delegates to Core)
- `App/` — `main.swift` (NSApplication + AppDelegate, `LSUIElement`),
  `StatusItemController` (menu bar, recent-captures submenu).
- `Capture/` — `CaptureEngine` (ScreenCaptureKit wrapper: fullscreen / window /
  area via `SCContentFilter` + `sourceRect`, `pointPixelScale` Retina handling;
  ref: Capso concept + Snapzy `ScreenCaptureManager` impl), `PermissionGuard`
  (`CGPreflightScreenCaptureAccess` / request + deep-link to System Settings).
- `Overlay/` — `SelectionOverlayController` (one borderless non-activating
  `.screenSaver`-level NSPanel per NSScreen, all-Spaces; ESC via local+global
  monitors), `SelectionOverlayView` (CALayer drawing: dim, marching rect,
  W×H readout, crosshair), window-picking mode (hover highlight via
  `SCShareableContent` window list hit-testing).
- `PostCapture/` — `PostCaptureRouter` (fan-out: save / clipboard / notification
  / sound / QAO; ref: Snapzy `PostCaptureActionHandler`, constructor-injected),
  `QuickAccessPanel` (floating thumbnail, drag-out `NSFilePromiseProvider`,
  Copy/Save/Close buttons, auto-dismiss timer).
- `Preferences/` — SwiftUI `Settings`-style window: General / Shortcuts /
  Advanced tabs; `KeyboardShortcuts.Recorder` for hotkeys; `SMAppService`
  launch-at-login.
- `Updates/` — `UpdateController` owns Sparkle: gentle reminders (menu item +
  notification), "Restart to Update" for a menu bar app that rarely quits, and
  the two preferences, which Sparkle persists itself. Does nothing in builds
  without `SUPublicEDKey` (`UpdateConfiguration` in Core).

## Dependencies (exactly two)
- `sindresorhus/KeyboardShortcuts` (MIT) — Carbon hotkey registration +
  recorder UI. Battle-tested, SPM-native, no transitive deps.

- `sparkle-project/Sparkle` (MIT) — the updater, and the only network client.
  Embedded without its XPC services, which only sandboxed apps use.

No other networking code; no analytics.

## Updates
- Feed: `appcast.xml` attached to the latest GitHub release (`SUFeedURL`).
- `SUEnableAutomaticChecks` is deliberately unset, so Sparkle asks for consent
  on the second launch and contacts nothing before that.
- Signature checks are strict: signed feed, bound to this bundle identifier,
  and archives verified before extraction. The cost is that a lost key can only
  be replaced through a notarized Developer ID build.

## Capture flow

```
hotkey/menu → PermissionGuard → mode
  area:   OverlayController.begin(.area) → user drags → rect (pts, display)
  window: OverlayController.begin(.window) → click → SCWindow
  full:   display under cursor
→ CaptureEngine.capture(target) → CGImage (pixel-aligned, Retina)
→ PostCaptureRouter: encode via ImageFormat → save (FilenameTemplate) /
  clipboard / QAO / notification → CaptureHistory.record
```

## TCC / signing
Screen Recording permission keyed to bundle ID + signature. Build script signs
with a stable identity when available (`security find-identity`), else ad-hoc
(re-grant needed after rebuilds — documented in README).
