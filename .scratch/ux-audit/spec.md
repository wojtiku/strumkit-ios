# UX audit, 2026-12-28

A review of every screen and state on iPhone 17, iPhone SE and iPad Pro 11, at standard and
accessibility text sizes. The look from `.scratch/ui-redesign` was sound and is kept: one
meaning per colour, dark always, the dial and the headstock. What was wrong was mostly what the
screen *said*, and when.

## Fixed

Severity: P1 misleads the player or loses their work, P2 costs them time, P3 is polish.

| | Problem | Change |
|---|---|---|
| P1 | In Guided, a reference tone or a glance at Control Center erased every completed String | Progress survives a capture restart on the same Tuning |
| P1 | In Guided, playing another String gave advice for *that* String while the headstock pointed at this one | "Aim for D3", no needle, no cents. A String just completed may ring on in green |
| P1 | With Fine tolerance, 3 cents out read "In tune" in green under an amber note | In tune now has to be inside the zone the dial draws |
| P1 | "Try again" advice for a lost microphone had no control to do it with | A Try Again button, and copy that names what to do |
| P1 | With no microphone in Auto, tapping a String locked it; tones were a second, unannounced tap away | Strings play their tone directly, and the explanation stays up while one plays |
| P2 | Tapping a String in Guided did nothing | It selects that String. The sequence returns to any that were skipped |
| P2 | Finishing Guided still said "Play one string and let it ring" | "All strings tuned", with a success haptic per String and a VoiceOver announcement |
| P2 | While a tone played, with the microphone off, the screen asked for a string | "Listen, then match it"; the button says Stop |
| P2 | Idle in Locked or Guided could show the last note heard rather than the String wanted | It shows the Target and "Play string 4" |
| P2 | Locking a String was not discoverable | A caption in Auto |
| P2 | A Calibration other than 440 Hz was invisible outside Settings | "A4 432" beside the Settings button |
| P2 | Choosing Custom put its editor off the bottom of the screen; the sheet opened away from the current choice | The sheet scrolls to both |
| P2 | iPad drew phone-sized artwork on a mostly empty screen | Dial, headstock and their text grow, up to 1.6 times |
| P2 | The app had no icon | The headstock with one string in tune, dark in every appearance, plus a tinted version (`make icon`) |
| P3 | Guidance was small for a phone on a table; the idle dash was clipped; ticks left a hole from 50 to 100 cents; "+1 cents"; calibration presets did not look like buttons | Each corrected |

This replaces three rules in `.scratch/ui-redesign/spec.md`: the empty Auto caption, the 21
ticks, and the tone button's "Playing…" label.

## Open

- **Guided ignores Fine.** It moves on at ±5 cents whatever the tolerance setting. Settings now
  says so; making it follow the setting means telling the engine about the tolerance.
- **The microphone prompt appears at first launch with no lead-in.** Defensible for a tuner.
- **Not checked on hardware:** haptics, VoiceOver by ear, legibility at arm's length, and iPad
  landscape (its sizing is unit-tested only).
