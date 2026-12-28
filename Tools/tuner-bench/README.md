# Tuner bench

Plays the same audio to the app's `ReadingEngine` and to the web tuner
(guitartuna.com's WebAssembly module, with its page's display behaviour), and scores what
each would have had on screen.

    make bench            # or Tools/tuner-bench/run.sh [seed] [--cases <regex>]

Needs `node` and `swiftc`; no simulator. The first run downloads the web module, which
belongs to its owners: it is git-ignored and must not be committed or shipped.

A seed decides the detuning and noise. Tune on some seeds and check on others.

| File | |
|---|---|
| `corpus.mjs` | the audio and the true pitch: fixtures, fixtures in noise, modelled plucks, peg turns, string changes, silence |
| `reference.mjs` | the web tuner's engine, with its page re-created; fast, and close to the real page |
| `main.swift` | the app's engine, fed 10 ms at a time |
| `score.mjs` | the table |
| `live.mjs` | the real page in Chrome |
| `screen.mjs` | what the needle does on screen |
| `falsenotes.sh` | both tuners on knocks, glass, hums and speech: how often each shows a note |
| `replay.mjs` | both tuners on a recording kept from the app's Audio diagnostics (development builds) |

Noise is pink-ish room noise mixed at the stated ratio to the pluck. It is a model: it says
which tuner hears more, not how many metres away a phone can be.

## What is on the screen

Accuracy is not what a player sees. `live.mjs` opens the real page in Chrome with the corpus
as its microphone, browser processing included, and records its needle on every frame.
`screen.mjs` puts the app's output through the dial's geometry and the needle's spring and
scores both in points.

    node live.mjs .work/corpus-1 ukulele .work/corpus-1/live-uke.json     # real time, ~8 min
    node live.mjs .work/corpus-1 guitar  .work/corpus-1/live-guitar.json
    node screen.mjs .work/corpus-1 --dial app .work/corpus-1/live-*.json

It needs Chrome, and reaches no host but guitartuna.com. If the machine stalls, the cases
from there on are left out. This is desktop Chrome: Safari on a phone processes the
microphone differently, and the points are for a desktop-width page.

What the page's code does with a result, from reading it:

- No smoothing. The needle is an 80 ms linear CSS transition, and a result comes every 85 ms,
  so it is always gliding. Whole cents, one point each at desktop width, ±200 cents.
- When nothing is heard, everything stays exactly as it was for one second, then clears.
- Green with a tick as soon as `InTuneRatio` is not zero: at once, within about ±10 cents.
  The string is only marked as tuned, with a sound, above 0.9.

## Results, 2026-12-28

### Detection

Mean of seeds 1–5, web engine with its page re-created / app. *Shown*: share of the first two
seconds with the right string on screen. *Wrong*: share of the time showing a wrong string, from
0.35 s after the pluck. *Error* and *wander*, in cents, count only readings that were measured
and within 40 cents. *First reading* is the median, left out where a seed has half its notes
unread. The recorded rows with no noise are the same audio on every seed. The
engine was tuned on seed 1 and corrected on cases from 2 and 5. Seeds 6, 7 and 8, never tuned
on, come out the same way, but all of them come from one generator, and the noise and guitars
in them are synthetic.

| | Shown % | Never read | Wrong % | First reading, ms | Error | Wander |
|---|---|---|---|---|---|---|
| recorded | 88 / 93 | 0 / 0 of 40 | 0.0 / 0.0 | 280 / 220 | 6.4 / 1.3 | 5.8 / 2.4 |
| recorded 10 dB | 79 / 92 | 1 / 0 of 40 | 0.0 / 0.0 | 320 / 184 | 6.9 / 1.0 | 6.7 / 2.3 |
| recorded 0 dB | 52 / 89 | 14 / 0 of 40 | 0.0 / 0.0 | 376 / 200 | 6.8 / 1.0 | 6.2 / 2.9 |
| recorded -6 dB | 17 / 82 | 31 / 1 of 40 | 0.0 / 0.0 | – / 220 | 7.3 / 1.0 | 7.7 / 2.5 |
| recorded -12 dB | 0 / 29 | 40 / 24 of 40 | 0.0 / 0.0 | – / – | – / 0.7 | – / 1.2 |
| ukulele 20 dB | 89 / 95 | 0 / 0 of 40 | 0.0 / 0.0 | 280 / 152 | 1.5 / 0.3 | 3.9 / 0.4 |
| ukulele 6 dB | 89 / 95 | 0 / 0 of 40 | 0.0 / 0.0 | 280 / 160 | 1.7 / 0.4 | 4.6 / 1.4 |
| ukulele 0 dB | 89 / 95 | 0 / 0 of 40 | 0.0 / 0.0 | 280 / 160 | 2.2 / 0.4 | 5.1 / 1.3 |
| ukulele -6 dB | 65 / 93 | 10 / 0 of 40 | 1.6 / 0.0 | 280 / 192 | 2.3 / 0.9 | 4.0 / 1.6 |
| ukulele -12 dB | 4 / 75 | 38 / 5 of 40 | 0.0 / 0.0 | – / 340 | 0.5 / 1.5 | 1.0 / 2.0 |
| guitar 20 dB | 89 / 95 | 0 / 0 of 60 | 0.0 / 0.0 | 280 / 160 | 4.5 / 0.3 | 4.5 / 0.5 |
| guitar 6 dB | 89 / 94 | 0 / 0 of 60 | 0.5 / 0.0 | 280 / 160 | 4.3 / 0.6 | 8.4 / 1.4 |
| guitar 0 dB | 85 / 91 | 2 / 0 of 60 | 0.0 / 0.0 | 280 / 196 | 3.6 / 0.7 | 7.4 / 2.0 |
| guitar -6 dB | 32 / 76 | 38 / 7 of 60 | 0.0 / 0.0 | – / 336 | 3.0 / 1.0 | 5.0 / 1.8 |
| guitar -12 dB | 0 / 26 | 60 / 41 of 60 | 0.0 / 0.0 | – / – | – / 1.2 | – / 1.9 |
| peg turn | 89 / 95 | 0 / 0 of 50 | 0.0 / 0.0 | 280 / 140 | – / – | – / – |
| string to string | 62 / 91 | 0 / 0 of 100 | 20.6 / 0.0 | 680 / 196 | 3.8 / 0.3 | 2.7 / 0.5 |

Lag behind a turning peg: 10.1 / 5.5 cents. Neither shows a note in the corpus's noise.
Speech, a hum that starts after listening began, or a struck object that rings can still
produce one in the app.

### On screen

Seed 1, real page (recorded) / app (calculated from its output, an ideal 60 Hz spring).

| | Seen % | Needle travel, pt/s | Reversals per s | Note vanished or changed, per note |
|---|---|---|---|---|
| recorded | 86 / 92 | 6.1 / 4.6 | 0.66 / 0.08 | 0.25 / 0.00 |
| recorded 10 dB | 84 / 93 | 4.7 / 6.9 | 0.22 / 0.56 | 0.50 / 0.25 |
| recorded 0 dB | 57 / 90 | 3.7 / 6.3 | 0.14 / 0.40 | 0.83 / 0.63 |
| recorded -6 dB | 11 / 84 | 3.3 / 6.3 | 0.00 / 0.46 | 1.00 / 0.75 |
| recorded -12 dB | 0 / 44 | – / 1.2 | – / 0.00 | – / 1.00 |
| ukulele 20 dB | 88 / 95 | 5.5 / 0.9 | 0.66 / 0.00 | 0.00 / 0.00 |
| ukulele 6 dB | 89 / 95 | 4.1 / 5.8 | 0.64 / 0.47 | 0.38 / 0.00 |
| ukulele 0 dB | 87 / 95 | 6.4 / 2.5 | 0.53 / 0.52 | 0.75 / 0.13 |
| ukulele -6 dB | 85 / 93 | 4.5 / 4.0 | 0.06 / 0.11 | 1.00 / 0.38 |
| ukulele -12 dB | 0 / 76 | – / 2.8 | – / 0.26 | – / 1.00 |
| guitar 20 dB | 88 / 95 | 3.2 / 0.6 | 0.22 / 0.00 | 0.00 / 0.00 |
| guitar 6 dB | 87 / 94 | 10.3 / 2.3 | 1.29 / 0.32 | 0.08 / 0.00 |
| guitar 0 dB | 85 / 91 | 7.2 / 4.0 | 0.69 / 0.66 | 0.42 / 0.00 |
| guitar -6 dB | 55 / 71 | 3.1 / 4.5 | 0.11 / 0.75 | 0.88 / 0.50 |
| guitar -12 dB | 0 / 34 | – / 5.6 | – / 0.38 | – / 0.80 |
| peg turn | 88 / 95 | – / – | – / – | 0.00 / 0.00 |
| string to string | 46 / 90 | 4.1 / 3.8 | 0.00 / 0.40 | 0.00 / 0.00 |

### Sounds that are not a string

Per minute of sound, web / app, mean of seeds 1 and 2. The struck objects are synthetic; the
speech is the voices macOS has installed.

| | On screen, s | Notes appearing |
|---|---|---|
| knock, ukulele | 0.0 / 0.1 | 0.0 / 0.3 |
| knock, guitar | 0.0 / 0.1 | 0.0 / 0.3 |
| resonant knock, ukulele | 20.9 / 15.7 | 14.0 / 12.4 |
| resonant knock, guitar | 19.1 / 8.5 | 11.8 / 6.7 |
| box, ukulele | 2.1 / 2.1 | 1.9 / 1.9 |
| box, guitar | 2.7 / 2.9 | 2.4 / 2.5 |
| glass, ukulele | 33.0 / 39.0 | 20.4 / 26.5 |
| glass, guitar | 29.6 / 17.4 | 15.0 / 9.5 |
| late hum, ukulele | 19.1 / 6.6 | 4.9 / 1.1 |
| late hum, guitar | 18.8 / 1.4 | 5.5 / 0.2 |
| room, ukulele | 0.0 / 0.0 | 0.0 / 0.0 |
| room, guitar | 0.0 / 0.0 | 0.0 / 0.0 |
| speech, ukulele | 17.4 / 5.3 | 9.8 / 4.3 |
| speech, guitar | 18.2 / 14.9 | 11.8 / 12.1 |
