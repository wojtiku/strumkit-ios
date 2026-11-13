# 04: Settings sheet and cleanup

Status: ready-for-agent

**What to build:** Settings per the spec: calibration stepper and named presets, in-tune tolerance
bound to the precision preference, diagnostics moved to a pushed sub-page, privacy footer. Custom
tuning editing leaves Settings (it now lives in the tuning sheet). Delete components and theme
values nothing uses any more. Final pass over the whole presentation layer for design rules 3
and 4 (44 pt targets, no text under 11 pt, Dynamic Type, VoiceOver labels).

**Blocked by:** 03

## Comments

2026-11-13 (from the ticket 01 review), to clear in this ticket:
- `TunerTheme.flat` and `TunerTheme.onInTune` are unused; `TunerPresentation.measuredAgainst` is no longer consumed by a view and the dial's `hzText` duplicates its logic. Remove or reunify.
- The A4 preset buttons in `SettingsView` use 10 pt text (below the 11 pt floor); the new Settings replaces them.
- Add a `TunerPresentation` test for a Reading that is both Held and Sustained (combined opacity).
- Remove light-mode theme values: the app is dark always (spec design rule 2).
