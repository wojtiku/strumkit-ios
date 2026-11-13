# 02: Headstock string selector

Status: ready-for-agent

**What to build:** Replace `HardwareStringGridView` with the headstock from the spec: drawn guitar
(3+3) and ukulele (2+2) headstocks, round string buttons beside their pegs, active-String line
highlight, fading neck, lock and tuned badges, the centred caption row, and the single reference
tone button. The mapping from String index to headstock position is a pure, tested function.
Custom tunings use the same layout by string count.

**Blocked by:** 01

## Comments

2026-11-13 — review findings to fix (all in `HardwareStringGridView.swift` unless noted):

1. **Guided tap breaks Guided.** A tap in Guided calls `onToggleLock`, which flips the mode to Locked and abandons the guided session. A Guided tap must never change the mode. Preferred: select that String as the guided Target, if that can be done through API the analysis session already exposes; otherwise make the tap do nothing in Guided (and say so in the VoiceOver hint).
2. **Badge misplaced on right-hand strings.** The lock/tuned badge is always top-trailing of the 84 pt button; on the right side the note circle is at the leading end. Anchor the badge to the circle.
3. **Neck swallows taps.** The drawing overflows into the rows below and is hit-testable. Disable hit testing on it.
4. **Caption row can wrap** and change height. One line, fixed height.
5. **Scaling drift.** Positions and drawing scale but button frames do not, so pegs and buttons drift apart at narrow widths. Keep the peg-to-button relation at every width, with a 44 pt floor.
6. Polish: derive the octave-less note name in `HeadstockPresentation` (tested) instead of `dropLast()`; add a per-mode VoiceOver hint for the tap action.
