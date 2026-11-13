# 01: Adaptive theme and the new dial readout

Status: ready-for-agent

**What to build:** `TunerTheme` becomes adaptive light/dark semantic colours and the forced dark
scheme is removed. The gauge and readout are replaced by the new dial block from the spec: 21-tick
±78° dial with a tolerance zone, arc-riding needle, Note inside the arc, cents line, guidance line
with direction icon, and the single Heard/Target line. Colour follows design rule 1. New display
decisions (tolerance zone, guidance icon, state colour, Hz line) live in `TunerPresentation` with
unit tests. VoiceOver and Reduce Motion per the spec. The rest of the screen keeps working with the
old components, restyled only as far as the new theme requires.

**Blocked by:** None

## Comments

2026-11-13: Owner decided the app stays dark always. The forced dark scheme is restored; see spec design rule 2.
