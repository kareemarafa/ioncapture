# IonCapture

**A free, open-source CleanShot X alternative for macOS — screenshots, OCR,
scrolling capture, and a full annotation editor. Your captures stay on your
Mac: no cloud, no accounts, no analytics.**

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
- **Updates** — menu → Check for Updates…, or let IonCapture check and install
  them automatically. It asks first; see [Privacy notes](#privacy-notes).

## Install (end users)

Download `IonCapture-<version>.dmg`, open it, drag **IonCapture** into
**Applications**. First launch: **right-click → Open** (the build isn't
notarized by Apple yet), then grant Screen Recording access in
System Settings → Privacy & Security → Screen & System Audio Recording
and relaunch. Runs on macOS 14+, Apple Silicon and Intel.

Version 0.4.3 and older can't update themselves: install the next version by
hand once, and updates work from then on.

## Release (maintainers)

1. In `Resources/Info.plist`, bump `CFBundleShortVersionString` **and**
   `CFBundleVersion`. The updater compares `CFBundleVersion`, so it must go up.
2. Write the release notes in a Markdown file; the updater shows them.
3. Build the DMG and the signed update feed:

   ```sh
   Scripts/make-dmg.sh                 # → build/IonCapture-<version>.dmg (universal)
   Scripts/make-appcast.sh notes.md    # → build/appcast.xml
   ```
4. Publish both files on a release tagged `v<version>`. Installed copies read
   the feed from the **latest** release, so a release without `appcast.xml`
   stops updates for everyone:

   ```sh
   gh release create v<version> --title "IonCapture <version>" --notes-file notes.md \
       build/IonCapture-<version>.dmg build/appcast.xml
   ```

### Update signing key

Updates are signed with an Ed25519 key, and installed copies reject anything
else. Create it once, after a first `swift build` has fetched Sparkle:

```sh
.build/artifacts/sparkle/Sparkle/bin/generate_keys --account ioncapture
```

The private key stays in the login Keychain. Add the printed public key to
`Resources/Info.plist` as `SUPublicEDKey`; `make-dmg.sh` refuses to run without
it. **Back the private key up**: `generate_keys --account ioncapture -x <file>`
writes it unencrypted, so export it outside this repository, move it into a
password manager, and delete the file. If the key is lost, the only way to
replace it is a notarized build signed with a Developer ID certificate from the
same Apple team. Without one, everyone has to reinstall by hand.

### Signing and notarization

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

Your captures, and the text recognized in them, never leave this Mac. The only
network code is the updater ([Sparkle](https://sparkle-project.org)):

- It contacts nothing until you agree to automatic checks (IonCapture asks on
  its second launch) or choose **Check for Updates…**. Change your mind any
  time in Preferences → General → Updates.
- A check downloads a small file from this repository's GitHub releases, at
  most once a day in the background. As with any download, GitHub sees your IP
  address, plus the app version and preferred language. No system profile or
  usage data is sent.
- Updates must be signed by the developer. Unsigned or altered ones are not
  installed.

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

[MIT](LICENSE). Ported patterns and dependencies keep their original
notices in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
Contributions welcome — the roadmap of open items lives in
[docs/ROADMAP.md](docs/ROADMAP.md).
