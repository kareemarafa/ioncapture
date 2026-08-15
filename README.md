# IonCapture

**A free, open-source CleanShot X alternative for macOS — screenshots, OCR,
scrolling capture, and a full annotation editor. 100% local: no cloud, no
accounts, no analytics, not a single line of network code.**

A native Swift menu bar app (macOS 14+, Apple Silicon + Intel) built on
ScreenCaptureKit. Your screen never leaves your Mac.

## Features

- **Capture Area** — crosshair overlay with drag selection, live W×H readout,
  works across multiple displays. `⌃⇧A`
- **Capture Window** — hover to highlight, click to capture. `⌃⇧W`
- **Capture Fullscreen** — display under the cursor, or every display. `⌃⇧F`
- **Capture Previous Area** — instantly repeats the last selection. `⌃⇧R`
- **All-In-One** — one hotkey, switch Area/Window/Fullscreen in-overlay,
  Enter repeats the previous area. `⌃⇧C`
- **Scrolling Capture** — auto-scrolls and stitches long content into one
  tall image (needs Accessibility access). `⌃⇧L`
- **Copy Text (OCR)** — on-device text recognition straight to the
  clipboard, auto language detection. `⌃⇧O`
- **Pinned screenshots** — keep any capture floating above all windows.
- **Frozen selection with magnifier loupe**, self-timer with on-screen
  countdown for every mode, window captures with shadow/padding/background.
- **Quick Access Overlay** — CleanShot-style floating thumbnail after capture:
  drag it into any app (Finder-style file drag), or Copy / Save / Reveal / Close.
- **Annotation editor** — click the thumbnail (or its pencil button, or
  menu → Annotate Last Capture): Select, Arrow (straight/curved), Line,
  Rectangle, Filled Rectangle, Ellipse, smoothed Pen, Highlighter, Text
  (plain/boxed/outlined), numbered Counters, Pixelate (randomized), Blur,
  Spotlight, and aspect-lockable Crop, plus a Background frame tool
  (color/gradient fills, padding, shadow, aspect presets) — with an 8-color
  palette, three stroke weights, move/resize handles, undo/redo (⌘Z/⇧⌘Z),
  Copy (⌘C), Save (⌘S) and Save As….
- **Recent captures** in the menu bar; **Preferences** for save location,
  PNG/JPEG, filename template, hotkeys (fully customizable recorders),
  Retina downscaling, sounds, notifications, launch at login.

## Install (end users)

Download `IonCapture-<version>.dmg`, open it, drag **IonCapture** into
**Applications**. First launch: **right-click → Open** (the build isn't
notarized by Apple yet), then grant Screen Recording access in
System Settings → Privacy & Security → Screen & System Audio Recording
and relaunch. Runs on macOS 14+, Apple Silicon and Intel.

## Release (maintainers)

```sh
Scripts/make-dmg.sh    # → build/IonCapture-<version>.dmg (universal binary)
```

Bump `CFBundleShortVersionString` in `Resources/Info.plist` per release.
The script automatically upgrades to warning-free distribution when
credentials exist:
- a **Developer ID Application** certificate in the keychain (requires the
  paid Apple Developer Program) → app + DMG are signed with it;
- `IONCAPTURE_NOTARY_PROFILE=<profile>` (stored via
  `xcrun notarytool store-credentials`) → DMG is notarized and stapled.

Without those it produces an unsigned-for-distribution DMG with
right-click→Open instructions included.

## Build

Requires Xcode 27 (the build script points `DEVELOPER_DIR` at
`/Applications/Xcode.app` automatically — no `xcode-select` change needed).

```sh
Scripts/build-app.sh            # → build/IonCapture.app
open build/IonCapture.app
```

First run: grant **Screen Recording** access in System Settings →
Privacy & Security → Screen & System Audio Recording, then relaunch.
The script signs with your Apple Development identity when present so the
permission grant survives rebuilds (ad-hoc fallback otherwise).

## Verify

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test   # unit tests (Core)
open -W build/IonCapture.app --args --selftest                        # end-to-end capture check
```

## Privacy notes

Everything stays on this Mac — the app contains no networking code at all.
One OS-level caveat: with "Copy to clipboard" enabled (the default), macOS
Universal Clipboard may sync the copied image to your other Apple devices;
macOS offers no public opt-out. IonCapture marks clipboard writes with the
standard transient/concealed types so well-behaved clipboard managers skip
them, saves files owner-only (0600), and cleans its temp captures on quit.

## Architecture

See `docs/ARCHITECTURE.md`. Core logic (settings, geometry, filename
templating, history, stitching) lives in the UI-free `IonCaptureCore`
module with unit tests; the app layer is AppKit + SwiftUI on
ScreenCaptureKit (macOS 14+). Selected patterns ported from
BSD-3-licensed projects — see `THIRD_PARTY_LICENSES.md`.

## License

[MIT](LICENSE). Ported patterns and the one dependency keep their original
notices in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
Contributions welcome — the roadmap of open items lives in
[docs/ROADMAP.md](docs/ROADMAP.md).
