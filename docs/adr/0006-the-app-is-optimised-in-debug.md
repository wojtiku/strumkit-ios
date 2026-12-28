# 0006 — The app is built optimised, in Debug too

## Status

Accepted.

## Context

Audio arrives in hops of 21 ms at 48 kHz. Measured on a Mac over the same recordings:

| | optimised | `-Onone` |
|---|---|---|
| reference pipeline, mean per hop | 0.26 ms | 23.9 ms |
| precise pipeline, mean per hop | 0.47 ms | 15.1 ms |
| precise pipeline, worst | 1.5 ms | 32 ms |

The tests and the bench were always optimised. The app, run from Xcode, was not. So the
tuner that was measured and the tuner in the player's hand were different: the second falls
behind the microphone, drops the stream and starts listening again, over and over (ADR 0002).
A phone is slower than the Mac these figures come from.

## Decision

The app target sets `SWIFT_OPTIMIZATION_LEVEL` to `-O` in every configuration. Audio
diagnostics says how many times the analysis fell behind.

## Consequences

- Stepping through app code in the debugger is less faithful. Set `-Onone` in `project.yml`
  for that, and do not judge the tuner by that build.
- `DEBUG` is still defined, so development-only features remain.
