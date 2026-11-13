# UI redesign

Rebuild StrumKit's SwiftUI presentation layer to match the approved prototype. The audio
engine, analysis, domain types and `TunerViewModel` behaviour are out of scope: this is a
view-layer change. Use the vocabulary in `CONTEXT.md`.

## Reference

`.scratch/ui-redesign/prototype/Main.dc.html` is the approved prototype (an HTML mock, 390×844
phone). It is the source of truth for layout, sizes, copy and state rules: the markup holds
the geometry, and `renderVals()` at the bottom holds every state rule (colours, guidance text,
captions, which badge shows). The "Simulator" column on the right of that file is a test
harness, not part of the app. Port the design, not the HTML: use native SwiftUI controls.

## Design rules (apply to every ticket)

1. **Colour means one thing.** Green = within tolerance / in tune. Amber = aimed at a String
   and outside tolerance (flat and sharp share it; direction comes from needle position and an
   arrow). A chromatic Reading has no verdict, so it is drawn in the label colour, never green.
   Controls are monochrome (label colour on fill); no brand tint.
2. **Dark always.** The app is dark regardless of the system appearance: keep
   `.preferredColorScheme(.dark)` on the root view (owner decision, 2026-11-13). `TunerTheme`
   holds the dark values only: background `#000000`, card `#1C1C1E`, fill `#2C2C2E`,
   secondary label `#A1A1A8`, tertiary `#5A5A5F`, tick `#48484A`, separator `#38383A`,
   in-tune `#30D158`, in-tune dim `#1E6B33`, text on in-tune `#000000`, off-pitch `#FF9F0A`.
   Any light-mode values left in `TunerTheme` are removed in ticket 04. The prototype's
   light appearance tweak is not part of the design.
3. **Apple HIG basics.** Every tappable control is at least 44×44 pt. No text below 11 pt.
   Use Dynamic Type text styles rather than fixed sizes, except the hero note and dial
   geometry, which may be fixed but must not clip at large sizes. Native controls
   (`Picker(.segmented)`, `Stepper`, `Form`, `.sheet` with detents) over hand-rolled ones.
4. **Accessibility.** VoiceOver labels and values on the dial (note, cents, guidance as one
   element), on each string button ("String 6, E2, locked/tuned"), and on icon-only buttons.
   Honour Reduce Motion for the needle animation.
5. **Keep what the display already gets right.** Held-reading fade, Sustained dimming, the
   paced `readoutCents`, the in-tune haptic, and the `TunerPresentation` rules for
   guidance/measured-against stay; extend `TunerPresentation` (pure, unit-tested) for any new
   decision rather than deciding in a view.

## Screen (top to bottom)

- **Top bar:** left, a button titled "<Instrument> · <Tuning>" with a chevron, opening the
  tuning sheet. Right, a settings button. No "Tuner" title.
- **Dial:** 21 ticks, every 2 cents over ±20 cents, sweeping ±78° about a pivot at the
  bottom centre (3.9° per cent). Centre tick longest, ±10 ticks medium. Ticks inside the
  current tolerance (±5, or ±2 when precision is on) form the green zone: dim green normally,
  full green when confirmed in tune; no green zone in Chromatic. A short needle rides the
  arc only (it does not reach the pivot). "♭ Flat" / "Sharp ♯" labels sit just inside the arc
  ends. The big rounded Note name with a raised octave sits inside the arc at the bottom.
- **Under the dial:** cents line ("−12 cents", one decimal when precision is on); guidance
  line with an icon ("Tune up" + up arrow, "Tune down" + down arrow, "Hold it…", "In tune" +
  checkmark; chromatic: Flat / Sharp / On pitch, no icon); one quiet line "Heard 81.9 Hz ·
  Target 82.4 Hz" (chromatic: "Equal temperament"; idle: see prototype).
- **Caption row (centred, fixed height, often empty):** Auto unlocked: empty. Auto locked:
  "Locked on string N" + "Unlock". Guided: "X of N tuned" + "Restart". Chromatic: "Tap a
  string to hear its reference tone".
- **Headstock:** drawn headstock in the centre (guitar 3+3, ukulele 2+2) with round string
  buttons beside their pegs. Guitar as seen from the front: low E bottom-left, A, D up the
  left; G top-right, B, high E down the right. Ukulele: G bottom-left, C top-left, E
  top-right, A bottom-right. The active String's line is highlighted (label colour; green when
  confirmed). The neck runs down behind the controls below and fades out. Tap = lock that
  String (tap again unlocks); Guided: tap selects that String; Chromatic: tap plays its tone.
  Badges: lock (locked), check (tuned in Guided). String number beside each button.
- **Reference tone button:** "Play E2 reference tone", shown when a String is locked or in
  Guided; its row keeps its height when hidden.
- **Mode switch:** segmented Auto / Guided / Chromatic at the bottom. Locked remains a state
  of Auto.
- **Microphone problems:** replace the dial area with icon, title, explanation and (for
  denied) an "Open Settings" button; the headstock stays usable for reference tones.

## Sheets

- **Tuning:** instrument segmented control; preset list with each preset's note names as a
  subtitle and a checkmark; "Custom" last, with the per-String editor inline when selected.
- **Settings:** Calibration (A4 stepper, 415/432/440/442 presets with names); In-tune
  tolerance (Standard ±5¢ / Fine ±2¢, bound to the existing precision preference); "Audio
  diagnostics" as a pushed sub-page holding everything currently in "Microphone &
  Diagnostics"; privacy footer.

## Working rules

- New Swift files must be part of the Xcode project: check `project.yml` / `make project`.
- `make build` and `make test` must pass at the end of every ticket.
- Do not commit; leave changes in the working tree.
- Do not touch `StrumKit/Algorithm`, `Analysis`, `AudioIO`, `Detection`.
