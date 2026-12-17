# waterfall-sound (sound quality pass, unit 3): decisions

## Summary

Unit 3 of the sound quality pass adds four things to the accepted waterfall without changing the roar, body, spray, texture, distance or width recipes: motion (three moving noise bands over the roar), weight (a band at 380 Hz that grows with Height), a plunge pool (decaying sine bubbles from their own voice pool) and clumps (a random walk on the texture's grain rate). The four params, their defaults and smoothing did not change; only the output trim was re-trimmed.

The user picked every value by ear on the vivo's speaker: motion B (9 LU under the roar, walk depths 0.6 / 0.3), weight C (8 LU under), pool level C (12 LU under), pool pitch B (bubbles 300–1,200 Hz), clumps B (depth 0.5), each answered better than the anchor, then accepted the combination in round 2 with no nudge (`PICK M=B G=C B=C Q=B C=B nudges=none round=2`). The round 2 answers are the listening sign-off.

The work is on `feat/waterfall-sound`, rebased onto `main` after the Stream and Ocean units: structure at neutral values `c517eba`, initial values `3d4601b`, the lock `b29dfcd` (the last code), then the design doc and listening set `b756401`. Before the rebase these were `8d66088`, `6ca581f`, `71f22e2` and `08b3e2d`, on `d81a9d4`; the evidence is filed under those heads. The rebase left the waterfall's code untouched: `lib/src/soundscapes/waterfall/` and `common/` are identical at `71f22e2` and `b29dfcd`. No new dependency, permission or network use.

The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it.

Proof lines:

- `DIGEST MATCH cases=28` at the structure commit `c517eba` against the `0d4e546` waterfall baseline: the new layers at neutral values add nothing (`b756401/records/verify.txt`).
- Ocean's 12 render hashes equal the `0d4e546` baseline at the lock (`71f22e2/lock/d2.txt`, empty diff).
- The lock renders the accepted round 2 state byte for byte: the 45 s render (seed 1, 48 kHz) has sha256 `33ecf2e79bc2b40115f7379d7dfd848c76d2ffcfa427f9bb2cbbf9d8a640c988` in the A/B state, at the lock and at `b756401` after the rebase (`6ca581f/ab/picks.txt`, `71f22e2/lock/d2.txt`, `b756401/records/verify.txt`).

## The baseline replacement (parent P10)

The waterfall's sound changed by design at the listening lock, so its digest baseline was replaced once, there. From the lock on, `.flow/evidence/71f22e2/baseline/digests.txt` (28 cases, sha256 `7838970bdef309e40fd33786570f16d34619091319e5cd5d5fe3e5d145657f31`) is the waterfall's baseline, and `.flow/evidence/0d4e546/baseline/digests.txt` is retired for the waterfall. Against the old one, 26 of 28 cases differ (every `session-*` and `long-*` case); the two `poolSteal-*` cases are unchanged (`71f22e2/baseline/README.txt`). The baseline was rendered twice and compared (`DIGEST MATCH cases=28`), and `b756401` matches it (`b756401/records/verify.txt`). Ocean's render hashes are not this unit's: Ocean's own lock replaced them (`docs/decisions/ocean.md`). Any later change to the waterfall's output needs a second replacement and the user's approval.

## Measured

Host, seed 1, defaults, 48 kHz unless stated. Before = the sound-common record (`docs/decisions/sound-common.md`); after = the lock.

| What | Before | After | File |
|---|---|---|---|
| `FMETRIC` 48 kHz | `lufs=-19.88 phone_lufs=-21.75 below500=0.682 above2k=0.127 gap=0.000 crack_s=0.00 pop_s=0.00 crest99=5.0` | `lufs=-20.01 phone_lufs=-21.70 below500=0.666 above2k=0.114 gap=0.000 crack_s=0.00 pop_s=0.00 crest99=4.4` | `71f22e2/lock/metrics.txt` |
| `FMETRIC` 44.1 kHz | not measured | `lufs=-19.97 phone_lufs=-21.61 below500=0.660 above2k=0.118 gap=0.000 crack_s=0.00 pop_s=0.00 crest99=4.4` | same |
| `FMETRIC` Height 1 / Distance 0 / Distance 1 | not measured | `lufs` −19.02 / −13.97 / −28.73, `crack_s` 0.00 / 0.02 / 0.00 | same |
| Solo loudness (M2, 10–120 s) | — | roar −22.53 LUFS (phone −23.47); full mix −19.99 (phone −21.68) | `71f22e2/lock/balance.txt` |
| LU under the roar, standard (phone-weighted) | — | motion 8.99 (8.41), weight 8.00 (8.90), pool 12.01 (11.65) | same |
| Pool solo energy below 500 Hz | — | 0.547 | `6ca581f/ab/balance/R2.txt` |
| Largest `activeVoices` over 600 s, no voice stolen | — | 37 of 64 (48 kHz, every param at 1), 36 (44.1 kHz) | `6ca581f/ab/screen/R2.txt` |
| 8-hour soak | — | both rates pass: at most 31 / 29 voices (44.1 / 48 kHz), no fault block, hourly groups −20.12..−19.86 and −20.19..−19.90 LUFS | `71f22e2/lock/soak.txt` |
| Bench, `build/bench --scape waterfall --runs 5`, alternating in one session | start medians 255.4, 259.7 | 153.0, 154.2: ratio 0.596 (recorded, no verdict); 0.595 at the initial values | `71f22e2/lock/p9.txt`, `6ca581f/initial/bench.txt` |
| Host gate `build/bench --min-factor 150` | — | `PASS` (waterfall median 162.9×, Ocean 336.7×) | `71f22e2/lock/p9.txt` |
| Phone-weighted loudness at defaults, all three units on one tree (P8) | — | waterfall −21.70, Ocean −20.41, Stream −20.16: spread 1.54 LU (limit 2) | `b756401/records/verify.txt` |

On the vivo I2219 (Android 16), release build of `08b3e2d` (the same waterfall code as `b756401`), 2026-12-16, phone speaker:

| Capsule | Result | Key numbers | File |
|---|---|---|---|
| `release-build` | PASS | APK sha256 `4b8ad62381bb6394e6422a79fde6dbee3ca972a29a76ffb511844d4edee41b07`, 53612911 bytes, the same hash read back from the phone | `08b3e2d/release-build/sha256.txt`, `size.txt`, `install.txt` |
| `listening` (sign-off) | PASS | all six lines yes, from the round 2 answers (the locked code renders the round 2 state byte for byte); set: `01-defaults.wav` −20.0 LUFS, peak −9.0 dBFS; `14-defaults-long.wav` 600 s, −20.0 LUFS | `08b3e2d/listening/answers.txt`, `README.txt` |
| `cpu-p9` | ABOVE the proxy | 10 minutes screen off: `render_ratio_pct=27.49` (limit 20.0), `wall_s=602.880`, `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `process_cpu_pct=28.80`, `render_ratio_at_max_freq_pct=10.92`, `foreground=true`; then `service and notification gone; wake lock released` | `08b3e2d/cpu-p9/report.txt`, `verdict.txt`, `console.txt` |

- `cpu-p9/report.txt` also prints `CPU MISS render_ratio_pct=27.49 limit_pct=5.00`: the old absolute limit, a diagnostic since unit 2c.

### Battery: a night instead of the stage-1 session

Above 20.0 % render ratio, parent P9 asks for a unit 2c stage-1 battery session that measures the engine's battery share E (target under 10 %). It did not run. On 2026-12-17 the user accepted a night measurement instead (parent P9 amended with the user): Waterfall played for 3 hours with the screen off on the user's second phone, a vivo I2505 (Android 16), release build of `b756401` (APK sha256 `2803b8d8f962af93e8f6580951e86dcbad5c4a73c88329a7b75c336b24baea1c`, confirmed on the phone) (`b756401/night-battery/report.md`, `install.txt`, `batterystats-*.txt`):

- Continuous play 23:21:31 to 02:21:32, 3 h 00 min, ended by the app's 3-hour sleep timer with a clean stop; one foreground service and wake lock throughout, no interruption by the phone's battery saver.
- Playing, screen off: 61 % to 55 %, charge counter 3,437 to 3,148 mAh, about 98.7 mAh per hour. Idle after the timer: about 6.8 mAh per hour.
- So playing Waterfall cost about 92 mAh per hour above idle: about 1.45 % of the 6,348 mAh battery per hour, about 4.4 % for the 3-hour night. The charge counter is sparse, so these rates are close, not exact.
- The phone's media volume was about 90 % (the user's report). The speaker amplifier's draw grows with volume, so this is close to the top of the range; a quieter night costs less.

**E was estimated, not measured.** The night has no run without rendering (no S run), so its drain includes the speaker and audio path that any player pays. Unit 2c measured E = 4.40 % for the old waterfall at a render ratio of 16.2 % (`docs/decisions/battery-measurement.md`); if E grows in line with the render ratio, 27.49 % gives about 7.5 %, under the 10 % target. That figure is an estimate. The user judged the night enough and accepted it in place of the session.

## Decisions and why

- **D1 — Four additions, the old layers untouched.** Locked values (`6ca581f/ab/picks.txt`; the design doc's waterfall section):
  - Motion: pink 500 Hz, pink 1,600 Hz and white 4,500 Hz `FlutterBand`s, Q 1.0, relative gains 1.0 / 1.0 / 0.7, Motion gain 0.298; slow walk 0.3–2 Hz at depth 0.6, fast 4–12 Hz at depth 0.3.
  - Weight: pink noise through a 380 Hz band-pass, Q 0.7, Weight gain 0.829 × (0.3 + 0.7·Height); slow walk 0.3–1 Hz at depth 0.2, no fast walk.
  - Pool: sine bubbles at 300–1,200 Hz (log-uniform), the damping of a real bubble (`Bubble`), length to −80 dB capped at 0.12 s, rise up to 0.1 × damping × pitch per second, level 0.6–1.0, pan ±0.9, 30 + 40·Height per second, Pool gain 0.263, fading with Distance like the texture.
  - Clumps: the texture rate × (1 + 0.5 × walk), walk 0.5–3 Hz.
  - Output trim 0.709 → 0.687, for −20 LUFS.
  - Every new consumer has its own generator (salts 5–7 motion, 8 weight, 9 pool timing, 10 pool values, 11 clump walk), so no older draw sequence moved; at neutral values (every new gain and the clump depth 0) the waterfall's 28 digests matched the `0d4e546` baseline.
- **D2 — Two fixed voice pools, texture 35 and pool 29.** The plan's starting split, 40 + 24, let the pool reach 23 of its 24 voices at Height 1 (seeds 2 and 4, planning probe). At 35 + 29 the budget holds by formula: texture 400 × 1.7 × 0.030 = 20.4 ≤ 0.6 × 35 = 21 at the largest clump depth offered, pool 70 × 0.12 = 8.4 ≤ 0.6 × 29 = 17.4. The probe's peaks over 600 s were 28 and 24, and shrinking the texture pool from 64 to 35 kept the digests (byte-neutral while its peak stays under 35). 34 would have made the texture budget an exact float tie.
- **D3 — The pool bubble's attack ends on a half period.** `spawnTone` starts every sine at phase 0, and a linear attack then a decay leaves a mean that sums to DC; nothing downstream removes it. The attack is the whole number of half periods nearest 1 ms (at least one): 0.67–1.67 ms over 300–1,500 Hz, never under `VoicePool`'s 0.5 ms floor. The planning probe's worst edge DC fell from 0.00088 / 0.00087 with a flat 0.5 ms attack to 0.00010 / 0.00009 (44.1 / 48 kHz, limit 0.001). Same rule as Stream's bubble attack, without its length cap (the shortest pool bubble is far longer than three attacks).
- **D4 — The pool path is gated like the texture.** When the pool's bus gain is 0 now and was 0 in the last block, nothing runs: no timer, no draw, no spawn, no render. So a pool at gain 0 (or soloed out) claims no voice, and the neutral identity needs no dummy draws.
- **D5 — The pool pitch was picked by ear (the Q group, parent P4).** Every candidate's top pitch is at or under 1.5 kHz, so the design doc's pure-sine rule needed only the pool's exception line. Pool loudness rises steeply as pitch falls; its energy below 500 Hz (0.547 at 300–1,200 Hz) is recorded, not gated.
- **D6 — Fixed ladders and screening.** Per group three candidates (B the initial value), each balanced by rule T (`new = old × 10^((measured − target) / 20)`, three digits, re-measured, within 0.2 LU) and screened against the waterfall's checks and tests before it was offered:

  | Group | A | B | C |
  |---|---|---|---|
  | M motion (LU under; walk depths) | 12; 0.6, 0.3 | 9; 0.6, 0.3 | 6; 0.4, 0.2 |
  | G weight (LU under) | 13 | 11 | 8 |
  | B pool level (LU under) | 17 | 15 | 12 |
  | Q pool pitch (top, Hz) | 1,000 | 1,200 | 1,500 |
  | C clumps (depth) | 0.3 | 0.5 | 0.7 |

  G-A is 13 LU and B-A 17 LU, not the imported 14 and 18, to stay inside the checks' floor (full mix minus the layer alone at most 22 LU at Height 0): single-layer states at 13 and 17 measured 20.40 / 20.10 and 20.10 / 20.03 (44.1 / 48 kHz), weight at 14 about 22 (planning probe). M-C pairs the loudest level with gentler walks, so it raises audibility without the largest pumping risk: its movement measured 3.76–4.33 dB against B's 5.62–6.51 dB (p95 − p5 of 100 ms levels, planning probe). Every candidate passed screening and was offered (`6ca581f/ab/README.txt`).
- **D7 — The combination got one rule-T step.** In round 2 the picks were re-balanced together: Weight gain 0.587 → 0.829 (8.002 LU under), Pool gain 0.186 → 0.263 (12.007 LU under), Output trim 0.709 → 0.687 (−19.995 LUFS); motion needed none (8.989) (`6ca581f/ab/balance/R2.txt`). The lock applied exactly these constants and proved the accepted render's hash before anything else, so the code that ships is the sound that was heard.
- **D8 — The sign-off reused the round 2 answers** (plan amendment, with the user, 2026-12-16). Round 2's six questions are the six sign-off lines, all answered yes with "accept", and the locked code renders that state byte for byte, so the user was not asked again (`08b3e2d/listening/answers.txt`, `6ca581f/ab/round2/answers.txt`).
- **D9 — CPU: the host ratio is recorded, the phone decides** (parent P9 as amended 2026-12-16, option A). The four `FlutterBand`s add about 1,000 µs per audio second to a 3,500 µs chain and the pool's 30–70 bubbles per second about 1,326 µs (planning probe); `FlutterBand`, `VoicePool` and `Biquad` may not change. So the earlier "0.8 × the start factor" host floor could not hold: the ratio is 0.596 at the lock, recorded, and the host gate is `build/bench --min-factor 150` (PASS). On the vivo, `render_ratio_pct` 27.49 is above the 20.0 proxy with zero underruns; the battery question was settled by the night measurement above.
- **D10 — P8 report.** With all three units on one tree the phone-weighted loudness at defaults is waterfall −21.70, Ocean −20.41, Stream −20.16 LUFS: a spread of 1.54 LU, under 2 LU, so nothing was raised to the user. The waterfall sits lowest on a phone because its energy sits low (0.666 below 500 Hz).

## Rejected alternatives

- A flat 0.5 ms pool attack: edge DC 0.00088, close to the 0.001 limit at the initial pool level and, scaled, over it at the 12 LU pool [planning probe; the over-limit figure is scaled, not rendered].
- The 40 + 24 voice split: the pool came within one voice of stealing (D2).
- Weight A at 14 LU and pool A at 18 LU (the imported ladder): too close to the checks' 22 LU floor (D6).
- A host ratio floor of 0.8 × the start factor (the imported rule): it fails by structure (D9) and would have needed a scope cut (two motion bands, or no pool), a contract change. A floor of 0.55 ×: it would pass (0.596), but a host ratio does not measure the phone's cost, which the proxy does; parent P9 dropped host ratio floors for every unit.
- A click split (judging the waterfall's clicks without its grains, as Ocean and Stream do): the worst `maxJumpZ` over every probed state was 7.86 of 12, so it was not needed.
- New `stage_bench` stages for the new layers, and a shared attack helper in `Bubble`: out of this unit's scope; Stream keeps its own attack rule and Ocean its foam.
- Not picked by ear in round 1, every one offered, none with a note (the answers' notes are empty): motion A (12 LU) and C (6 LU, gentler walks); weight A (13 LU) and B (11 LU); pool level A (17 LU) and B (15 LU); pool pitch A (1,000 Hz) and C (1,500 Hz); clumps A (0.3) and C (0.7) (`6ca581f/ab/round1/answers.txt`, `step6.txt`).

## Traps

- **Render each `FlutterBand` exactly once per block**, also at level 0. Each call advances both walks; a band skipped when it is soloed out would move differently once heard.
- **A layer at gain 0 claims no voice only because the pool path is gated** (D4). `VoicePool.spawn` takes a slot for a silent grain; keep the gate.
- **The texture pool must stay above the texture's peak.** At 35 voices the texture's peak (28 at the largest clump depth offered, planning probe) leaves a margin; a smaller pool, a higher texture rate or a deeper clump walk can make it steal, and stealing changes the digests and the grain timing.
- **The clump walk advances every block**, whatever the solo or the gains, so the texture's timing never depends on what was audible.
- **`Modulator.modulate` at depth 0 multiplies by exactly 1.0.** The neutral identity (clumps off = the old texture, byte for byte) depends on it.
- **Android's battery attribution reports audio at 0 mAh on the vivo I2505.** Its power profile gives the audio path no cost, so the per-app estimate (39.6 mAh for fiatsonus over the whole period, CPU 11.9, wake lock 21.9, screen 5.91; audio 0 mAh for 3 h 1 min of audio) is far below the charge counter's 92 mAh per hour. Read battery cost from the charge counter, not from the app's attribution (`b756401/night-battery/report.md`).
- **`CPU MISS … limit_pct=5.00` is not a failure**, as in the earlier units.

## Open

- **E is not measured.** The about 7.5 % share is an estimate scaled from unit 2c; a stage-1 session on the vivo would measure it. A change that raises the waterfall's render ratio further should run it.
- The locked state's worst edge DC was not recorded as a number; the waterfall checks (limit 0.001) pass on it, and the probe's half-period figures (0.00014 / 0.00011 with the pool alone at 12 LU) are from before the lock.
- The checks' 22 LU floor at the picked weight (8 LU) and pool (12 LU) was not recorded as a margin; the checks pass.
- The night ran on a second phone (vivo I2505), not the test vivo I2219 where the proxy was measured.
