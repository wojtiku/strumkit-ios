# 0005 — The tuner is judged on the screen, not on its cents

## Status

Accepted.

## Context

The app measured pitch several times more accurately than the web tuner and still looked
worse. Every comparison so far had been in cents. Recorded frame by frame, the web page's
needle moves one point for a cent; the app's moved nearly thirteen, on a dial of ±20 cents.
On the recorded plucks the app's needle travelled six times as far and changed direction two
and a half times as often, all of it real, none of it useful.

## Decision

- The standard dial reaches ±200 cents, as the site's does, on a scale that is finest in the
  middle. A slack string moves the needle from the first turn, and a cent at the centre is
  under three points. The fine-tuning dial keeps an even ±20.
- A string is recognised up to 900 cents from its pitch. It used to be 250, and a new string
  showed nothing at all.
- **In tune** is ±5 cents for 150 ms. Completing a string in a guided sequence keeps 400 ms.
- When a note has faded by more than 32 dB and one partial is left, the needle all but stops:
  what it would follow is that partial's own wandering.
- Once the needle has been at rest for a moment, a pitch within 2 cents of it barely moves
  it. A larger change is followed as before.
- A reading stays exactly as it was for 400 ms after the last measurement, and only then
  becomes a held one and fades.
- `Tools/tuner-bench/screen.mjs` measures the needle in points, against the live page.

## Consequences

- The site's needle was recorded in a browser; the app's is calculated from the engine's
  output, the dial's geometry and an ideal spring at 60 frames a second. Nothing here has
  measured the app's own screen, or a phone.
- At rest the needle can stand up to about a cent from the measured pitch for a second or so.
- The web page shows its tick at once and within about ±10 cents. The app's comes at about the
  same moment after a pluck, because it hears the note sooner, and is stricter.
