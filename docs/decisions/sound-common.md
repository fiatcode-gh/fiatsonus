# sound-common (sound quality pass, unit 1): decisions

## Summary

Unit 1 of the sound quality pass adds what the coming Stream, Waterfall and Ocean passes share: two layer helpers under `lib/src/soundscapes/common/` (`Bubble`, the damping of a real bubble by pitch; `FlutterBand`, a noise band whose gain rides a slow and a fast random walk), texture metrics with a phone-weighted loudness (`measureTexture`, `PhoneLoudnessMeter`) and `tool/metrics.dart`, which prints them as one `FMETRIC` line. Nothing audible changed: Ocean now takes its bubble formula from `Bubble`, and its output is byte-identical.

The work is on `feat/sound-common` from `0d4e546` (`git log --oneline 0d4e546..`). No new dependency.

Proof against the `0d4e546` baselines, run for this record:

- `OCEAN MATCH lines=12`: Ocean's 12 render hashes equal `.flow/evidence/0d4e546/baseline/ocean.sha256`.
- `DIGEST MATCH cases=28`: the waterfall's 28 render digests equal `.flow/evidence/0d4e546/baseline/digests.txt`.

`tool/metrics.dart` at its defaults (seed 1, 48 kHz, 74 s, measured 10–70 s):

```text
FMETRIC v=1 scape=waterfall seed=1 rate=48000 lufs=-19.88 phone_lufs=-21.75 below500=0.682 above2k=0.127 gap=0.000 crack_s=0.00 pop_s=0.00 crest99=5.0
FMETRIC v=1 scape=ocean seed=1 rate=48000 lufs=-19.59 phone_lufs=-20.72 below500=0.596 above2k=0.128 gap=0.003 crack_s=0.00 pop_s=0.15 crest99=16.6
```

Their `phone_lufs`, −21.75 (waterfall) and −20.72 (Ocean), are the first two values of the parent's P8 report; Stream's follows in its unit. These lines are the "before" numbers of the waterfall and Ocean passes.

## Decisions and why

- **D1 — `Bubble` owns the formula.** `Bubble.damping(hz)` = `0.0433·h + 0.001386·h·√h` with `h` clamped to 20–20,000 Hz; `Bubble.seconds(hz, scale, maxSeconds)` is the time for a decay at `scale × damping` to reach the envelope floor (−80 dB), capped. `OceanRecipe` applies Ocean's scale (0.7) and cap (0.18 s) through it: the same operations in the same order as before, so Ocean's bytes hold.
- **D2 — `FlutterBand`'s walks advance on every call, also while silent.** A layer's motion never depends on when it was audible, and a neutral (0) level adds exactly nothing (P6): while the gain is 0 at both ends of a block the table is not read and the filter does not run. The walks advance once per call, so a band is rendered once per engine block.
- **D3 — The metrics reproduce the code behind the report's table, not its prose.** crest99 is the 99th percentile of the 5 ms frame levels minus their median; the share below 500 Hz is 1 − the share kept by a 500 Hz high-pass. That way `stream` can cross-check against the report's numbers. `sd10` is left out: it is not in the contract.
- **D4 — Phone weighting is BS.1770 behind a 300 Hz high-pass.** `PhoneLoudnessMeter` sits beside `LoudnessMeter` and runs a second-order 300 Hz high-pass (Q 0.7071) before the K-weighting, in double precision, with no re-quantisation to 16 bit. Both meters share one `lufs` formula; `LoudnessMeter`'s output is unchanged.
- **D5 — `tool/metrics.dart` renders through `renderOffline` and measures `[from, secs − 4)`.** The default 74 s render makes the window 10–70 s, the report's window. It ends before the fade-out: `renderOffline` fades over 3 s from a stop frame between 3 s + 2048 and 3 s + 1024 frames before the end (70.976 s at the defaults).

## Rejected alternatives

- A 4th-order Butterworth low-pass for the share below 500 Hz, and crest99 over the mean of 10 ms frames (the imported plan's reading of the report's prose): neither reproduces the report's numbers.
- Feeding the K-weighted meter a re-quantised, high-passed Int16 signal: an extra rounding step for no gain.
- A test that only checked chunked `FlutterBand` renders stay finite: it proves nothing; the once-per-block rule is documented instead.
- Keeping a second copy of the bubble-length formula in `OceanRecipe`.

## Traps

- **Render a `FlutterBand` exactly once per engine block.** Each call advances both walks one block.
- **Call `setBand` after `prepare`.** `prepare` leaves the band-pass a passthrough.
- **Give each band its own `Rng` (P5).** `prepare` draws the table position, then the slow walk, then the fast walk, and the walks keep the generator.
- **A level above 4 is capped.** `FlutterBand` clamps its level to 0..4; a unit whose trim wants more must say so.
- **The crack metric fires on broadband noise.** About 15 per second on 20 s of full-scale uniform white noise at 48 kHz with identical channels, about 16.5 with independent channels (scratch runs, five seeds each: 14.60–15.10 and 16.41–16.62). It is meant for mixes dominated by low frequencies; compare it only between renders of the same soundscape.
- **`--secs 70` measures 10–66 s,** not the report's 10–70 s; keep the default 74.

## Open

- The cross-check of `dart run tool/metrics.dart --scape stream` against the report's Stream numbers is `stream`'s first step.
- Stream's `phone_lufs` completes the P8 report.
