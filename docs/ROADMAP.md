# IonCapture vs CleanShot X — feature gap & priorities

Source: cleanshot.com/features, checked 2026-08-15. Cloud is a permanent
non-goal (IonCapture is local-only by design).

## Already at parity (or close)

| CleanShot feature | IonCapture status |
|---|---|
| Area / window / fullscreen capture | ✅ |
| Quick Access Overlay (drag, actions, stacking) | ✅ incl. vertical stacking, context menu, multi-display follow |
| Annotate: arrow, line, rect, ellipse, pencil, highlighter, text, counter, pixelate, crop | ✅ (single style each) |
| Background/padding on captures | ✅ partial — capture-time white pad + shadow (30px) |
| Timer capture | ✅ partial — 3s/10s, fullscreen only |
| Capture previous area | ✅ (their All-In-One remembers last selection) |
| Capture history | ✅ partial — last 10 in menu bar |
| Customization (hotkeys, format, filename, save location…) | ✅ |
| Cloud | 🚫 excluded by design |

## Missing — prioritized

### P0 — core pillars (define a real CleanShot alternative)
1. **Screen recording (video + GIF)** — area/window/fullscreen via
   SCStream + AVAssetWriter; system audio + mic optional. Biggest gap;
   largest effort. Their extras (click highlight, keystroke overlay, camera
   bubble, trim editor) are follow-ups, not v1.
2. **OCR / copy text from screen** — Vision `VNRecognizeTextRequest`,
   fully on-device (matches our privacy stance). Low effort, huge utility.
3. **Pin / floating screenshots** — capture → borderless always-on-top
   window ("keep reference visible"). Low effort, high utility.
4. **Scrolling capture** — capture + auto-scroll + stitch. Marquee feature
   but the hardest single item (per-app scrolling heuristics, seam
   stitching). Worth doing after 1–3.

### P1 — editor depth
5. **Blur (smooth/gaussian)** next to pixelate; **randomized pixelate**
   (anti-recovery hardening).
6. **Spotlight tool** (dim everything except emphasis area).
7. **Filled rectangle**, **arrow styles** (incl. curved), **text styles**,
   **pencil auto-smoothing** (Catmull-Rom).
8. **Background tool in editor** — padding slider, plain color/gradient/
   custom image, aspect presets for social, auto-balance.
9. **Crop with aspect-ratio lock + edge snapping.**

### P2 — capture polish
10. **Magnifier/loupe** in the crosshair overlay (pixel-precise selection).
11. **Freeze screen** during selection (capture moving content).
12. **Window capture options** — include shadow, padding, desktop/custom
    background behind the window.
13. **All-In-One mode** — one hotkey, switch modes in-overlay, fixed-size /
    aspect-locked selection input.
14. **Timer for all modes** + configurable delay + on-screen countdown.

### P3 — workflow extras
15. **Capture history window** — browse, filter by type, restore, delete
    (CleanShot keeps up to 1 month).
16. **Combine multiple images** in the editor (drag another image in).
17. **Editable project file format** (save annotations, re-edit later).

## Suggested build order

OCR (2) and Pinning (3) first — days, not weeks, and instantly useful.
Then recording v1 (1) as the next major milestone. Editor depth (P1) can be
interleaved as smaller wins. Scrolling capture (4) and history window (15)
after recording ships.
