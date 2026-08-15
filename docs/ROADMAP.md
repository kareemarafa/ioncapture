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
1. **Screen recording (video + GIF)** — ⏭ deliberately skipped (user call,
   2026-08-15). Only remaining pillar.
2. ✅ **OCR / copy text from screen** — shipped (⌃⇧O, on-device Vision,
   auto language detection).
3. ✅ **Pin / floating screenshots** — shipped (menu + thumbnail context
   menu; drag, context menu, Esc/⌘W).
4. ✅ **Scrolling capture** — shipped (⌃⇧L; auto-scroll + row-hash
   stitching, Accessibility-gated, stop panel).

### P1 — editor depth — ✅ ALL SHIPPED (2026-08-15)
5. ✅ Gaussian blur + randomized pixelate
6. ✅ Spotlight tool
7. ✅ Filled rectangle, curved arrows, text styles (plain/boxed/outlined),
   pencil Catmull-Rom smoothing
8. ✅ Background tool in editor (color/gradient fills, padding, shadow,
   aspect presets; custom-image fill and auto-balance not done)
9. ✅ Crop aspect-ratio lock + edge snapping

### P2 — capture polish — ✅ ALL SHIPPED (2026-08-15)
10. ✅ Magnifier loupe (shown when freeze is on)
11. ✅ Freeze screen during selection (default on, Preferences toggle)
12. ✅ Window capture shadow / padding / background (transparent/white/black;
    desktop-wallpaper background not done)
13. ✅ All-In-One mode (⌃⇧C: mode bar, Enter repeats previous area;
    numeric size entry not done)
14. ✅ Universal self-timer with on-screen countdown (Preferences)

### P3 — workflow extras
15. **Capture history window** — browse, filter by type, restore, delete
    (CleanShot keeps up to 1 month).
16. **Combine multiple images** in the editor (drag another image in).
17. **Editable project file format** (save annotations, re-edit later).

## Status

Everything except screen recording (P0-1, skipped by choice) and P3 shipped
on 2026-08-15. Remaining candidates: recording, P3 items, and the small
not-done sub-features noted inline above.
