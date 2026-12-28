# 0004 — The note is found in the spectrum, and every measurement says how sure it is

## Status

Accepted. Replaces the detector half of 0003; the rest of 0003 stands.

## Context

0003 kept the ported waveform detector to decide which note is sounding. That detector asks
whether 85 ms of audio repeats, and as soon as the room is about as loud as the string it
does not. The partial lock could have measured such a string to a cent, and was never told
to look. On modelled plucks the app showed the right string 26% of the time where the web
tuner, on the same audio, showed it 75%.

A third of a second of audio showed the string plainly in the spectrum in all of those cases.

## Decision

On the `.precise` path:

- `NoteFinder` replaces the detector. It scores fundamentals by how far their partials stand
  above the noise at their own frequency, in windows of 85, 170 and 340 ms, preferring the
  shortest that is sure. There is no absolute level gate, except
  in telling the room from a tone that was already sounding. The strings of the
  tuning are a prior that settles octaves; chromatic mode has none. Where two strings ring
  at once, the louder in the lines they do not share is the one being tuned.
- What is already sounding when listening starts, and is quiet, is taken for the room: a fan
  or the mains is as steady a line as any string. A quiet hum that starts later is still
  heard as a note.
- `PartialLock` estimates the pitch and each partial's offset jointly, with a Kalman filter,
  and reports a standard deviation. Fixed signal-to-noise gates of 20 and 24 dB are gone.
- `ReadingTracker` uses that figure: a string is put on screen once it has earned enough
  certainty, which a pluck does in under a tenth of a second and a voice or a knock less often does, and an
  uncertain measurement moves the needle less.
- A reading missing for a moment is not called held (180 ms here; 0005 makes it 400). The dial used to dim and change
  its text for single missed hops.

`.reference` is still the port, bit for bit.

## Consequences

- `make bench` scores the app and the web tuner on the same audio. Results are in
  `Tools/tuner-bench/README.md`. Judge a change there, on more than one seed.
- Below roughly −6 dB some notes are missed, mostly low guitar strings. When only one or two
  partials of a string with a weak fundamental survive, it can be taken for a higher string
  that shares them (A2 for E4).
- Anything with a pitch can still be read: a glass that rings, a hum that starts later, a
  held voice. What fades faster than a string (60 dB a second) is taken back within about a
  tenth of a second, unless three partials in step say it is a string. A single clear tone
  has to hold still for 230 ms. On `falsenotes.sh` that shows fewer false notes than the web
  tuner for most sounds, and more for ringing glass on a ukulele tuning. A pitch
  that slides is not picked up. The cost is 20 to 40 ms on the first reading.
- An ordinary low G under a high-G tuning is a G3, and is shown as the nearest string, a very
  flat C4, as the web tuner does. If its fundamental is all but missing it is taken for G4.
