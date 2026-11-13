# 03: Screen chrome, mode switch, tuning sheet, microphone states

Status: ready-for-agent

**What to build:** The top bar (tuning title button, settings button), the bottom native segmented
mode switch, the tuning sheet (instrument, presets with note subtitles, inline custom editor), and
the full microphone-problem state replacing the dial. Remove the old header controls, mode bar and
precision pill from the main screen. Final vertical layout matches the prototype and fits small
iPhones without clipping.

**Blocked by:** 02

## Comments

2026-11-13 (from the ticket 01 review): `TunerDialView` scales by width only (`min(1, width/358)`) inside a fixed 200 pt-high frame. When fitting the final layout on small iPhones, scale the dial block by the space actually available in both dimensions.

2026-11-13 — review findings to fix (carried into ticket 04's run):

1. `TunerView.highlightedStringIndex` returns `guidedTargetIndex` / `config.selectedString` unclamped; the old code clamped to `targets.count - 1`. Clamp both.
2. The top-bar tuning title has no `lineLimit(1)`; a long name or large text wraps and grows the bar. One line, truncating.
3. `TunerView` subtracts a fixed 92 pt for the top bar and mode picker when sizing the dial and headstock; at large Dynamic Type the chrome is taller. Size from the space actually left.
4. `TuningSheetView`'s custom editor indexes `config.customMidi` by the position in `targets`; make that pairing explicit rather than implicit.
5. Check the tuning sheet's detents do not clip the inline custom editor on short phones.
