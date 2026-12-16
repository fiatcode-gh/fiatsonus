# stream (unit 5): decisions

## Summary

Unit 5 of fiatsonus adds the third soundscape, Stream, a brook: a gurgle of sine bubbles emitted spot by spot at 6–10 fixed places (each spot its own Poisson timer and rate walk, each bubble's pitch drawn on its own, the damping of a real bubble from the shared `Bubble`), a rush of three `FlutterBand`s that fills the gaps at least 3 LU under the gurgle, and plops (a soft low slap followed by one to three rising bubbles). There is no fizz layer. Its params are Flow, Size, Rockiness and Distance. Since 2026-12-15 Stream is also unit 2 of the sound quality pass: its first recipe (`c15bba4`) was heard as "boiling water with wood snapping" and was rebuilt on the `sound-common` helpers.

The user picked the recipe by ear on the vivo's speaker: pitch B (centres 600–1800 Hz, pitch cap 2,400 Hz), runs U-A (no pitch runs, Poisson timing), rush B (4 LU under the gurgle), plops B (15 LU under), accepted in round 2 with no nudge (`.flow/evidence/6f78c2f/ab/picks.txt`). The soundscape picker became one sideways-scrolling row so three soundscapes fit 393 × 780 dp.

The work is on `feat/stream` after `0d4e546` (`git log --oneline 0d4e546..`): the first recipe (`aa792b6`, `d8d7f4c`, `c15bba4`), the diagnosis report (`f25f0a1`), the `sound-common` unit merged in at `e3fd488`, then the rebuild from `cd0099e` to `c8184d9`. No new dependency, permission or network use.

The waterfall's and Ocean's output did not change: `DIGEST MATCH cases=28` and an empty diff against Ocean's 12 render hashes, both against the `0d4e546` baselines (`.flow/evidence/0d4e546/baseline/`), at every task that changed the engine's `lib/`. This branch used the `0d4e546` Ocean baseline throughout; the Ocean sound pass reaches `main` later and brings its own baseline.

## Measured on the phone

The acceptance campaign ran on the vivo I2219 (Android 16) on 2026-12-16, release build `c8184d9`. The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it. Listening was on the phone speaker, except question 8 (headphones).

| Capsule | Head | Result | Key numbers | File |
|---|---|---|---|---|
| `release-build` | `c8184d9` | PASS | APK sha256 `4993064032dda8c9aadcc4ed4bc7f614f1eda21d22921b447c9b7bdd04a46aa1`, 53727599 bytes, the same hash read back from the phone | `c8184d9/release-build/sha256.txt`, `size.txt`, `install.txt` |
| `listening` | `c8184d9` | PASS | all eight lines yes, notes empty; lines 1–5 are the round 2 answers 1–5 (plan amendment A6), 6–8 asked on 2026-12-16; set: `01-defaults.wav` −20.0 LUFS, peak −4.8 dBFS; `15-defaults-long.wav` 600 s, −20.1 LUFS | `c8184d9/listening/answers.txt`, `questions.txt`, `console.txt` |
| `cpu-p9` | `c8184d9` | PASS | `render_ratio_pct=16.03` against the 20.0 limit; `wall_s=602.720`, `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `foreground=true`, `process_cpu_pct=18.16`, `render_ratio_at_max_freq_pct=6.27`; then `service and notification gone; wake lock released` | `c8184d9/cpu-p9/report.txt`, `verdict.txt`, `console.txt` |
| `switch-playing` | `c8184d9` | PASS | `FSWITCH from=waterfall to=stream phase=playing`, `FSWITCH from=stream to=waterfall phase=playing`; titles `Stream`, then `Waterfall`, both `FOREGROUND_SERVICE`; `RESULT switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=0`; `FLEAD … underruns=0`; the script tapped `soundscape-stream` at 653,435 in the scrolling row; nothing left after Stop | `c8184d9/switch-playing/console.txt`, `switch_stream.txt`, `switch_waterfall.txt`, `notification_stream.txt`, `notification_waterfall.txt`, `flead.txt`, `notification_after_stop.txt` (empty) |
| `settings-restart` | `c8184d9` | PASS | saved and, after a force stop and relaunch, loaded the same JSON, now with `"stream":{"flow":0.5,"size":0.4,"rockiness":0.4,"distance":0.3}` | `c8184d9/settings-restart/saved_line.txt`, `loaded_line.txt` |
| `notification-stop` | `c8184d9` | PASS | after `play.sh`: `FSTATE phase=idle`, `service and notification gone; wake lock released` | `c8184d9/notification-stop/console.txt`, `play-console.txt`, `notification.txt` (empty) |
| `stop-loop` | `c8184d9` | PASS | `PASS mode=inapp stops=20 leftovers=0 services=0 wake_locks=0 repaired=3` (stops 2, 13, 20) | `c8184d9/stop-loop/summary.txt` |
| `timer-screen-off` | `c8184d9` | PASS | `RESULT timer_s=900 until=17:59 countdown_s=900.001 stop_lag_s=0.001 fade_s=60.597 underruns=0 overlaps=0 faults=0 sessions=1`; `FTIMER arm s=900 until=17:59` | `c8184d9/timer-screen-off/judge.txt`, `arm.txt` |

- `render_ratio_pct` 16.03 is under 20.0 with zero underruns, so the stage-1 battery session (plan task 09) did not run. The `CPU MISS … limit_pct=5.00` line in `report.txt` is the battery script's old absolute limit, a diagnostic since unit 2c.
- `repaired=3` is the known leftover-notification race, covered by the app's repair as in `app-shell.md` and `ocean.md`; zero leftovers.
- After the cpu-p9 run `services_after_stop.txt` still lists the `AudioService` record: the idle, client-bound `MediaBrowserService` connection, not a foreground service (`phase=idle` was logged at the stop).

The A/B rounds of task 15 (H = `6f78c2f`; files 45 s, seed 1, 48 kHz, every file normalised to −20.00 LUFS, none peak-limited; `S0-anchor` is the state before the rounds):

| Round | Result | Key numbers | File |
|---|---|---|---|
| 1 | picks | 14 files in `/sdcard/Music/fiatsonus-sq-r1/`; R-A not offered (gap 0.033 at 48 kHz, limit 0.03), L-C not offered (spot spread 2.18 LU at Rockiness 1); picked P=B, U=A, R=B, L=B, each "better" than the anchor; no bird, whistle, beep at Size 0, crack, dripping tap or metronome named; rush "moves" | `6f78c2f/ab/round1/answers.txt`, `questions.txt`, `screen.txt` |
| 2 | ACCEPT | the combined pick (H plus U-A) at defaults, Flow 0.1, Flow 1, Size 0, Size 1 in `/sdcard/Music/fiatsonus-sq-r2/`; answers 1–5 yes, 6 accept, notes empty | `6f78c2f/ab/round2/answers.txt`, `questions.txt` |

`PICK P=B U=A R=B L=B nudges=none round=2 file=R2-defaults.wav`: two rounds, no nudge round. The accepted state differs from H only in `gurgleFreeShare` 0.35 → 1.0 and `gurgleRegularity` 0.4 → 0; the gains needed no rule-T step (`bubbleGain` 0.260, `rushGain` 0.140, `plopGain` 0.378, `outputTrim` 2.40). Its 45 s render has sha256 `f81ba5f61c739939640c754b0c0c808ebc00eb966cfab958e469d15213458264` (`6f78c2f/ab/picks.txt`, `accepted.txt`); the lock (`8b3543e`) and every later head render the same bytes (task 16, 18 and closure receipts).

## Host numbers

From the task receipts (summarised in the plan's amendments) and the evidence files named. Seed 1, defaults, 48 kHz unless stated.

- **Full mix, `tool/metrics.dart` at the lock** (`8b3543e/lock/metrics.txt`, and Main's final gate):
  - `FMETRIC v=1 scape=stream seed=1 rate=48000 lufs=-20.05 phone_lufs=-20.16 below500=0.267 above2k=0.048 gap=0.021 crack_s=0.25 pop_s=2.30 crest99=10.9`
  - `FMETRIC v=1 scape=stream seed=1 rate=44100 lufs=-19.98 phone_lufs=-20.09 below500=0.267 above2k=0.050 gap=0.013 crack_s=0.25 pop_s=2.30 crest99=10.7`
  - Not gated, recorded as listening risk: Size 0 `crack_s=2.49` (lufs −22.01), Flow 0.1 `crack_s=1.15` (lufs −23.91). The user heard no cracks or snaps in the Size 0 and Flow 0.1 files (round 2, question 5).
- **Texture gates** (contract limits gap ≤ 0.03, below500 ≤ 0.30, cracks ≤ 0.4/s): gap 0.021 / 0.013, below500 0.267 / 0.267, `crack_s` 0.25 / 0.25 at 48 / 44.1 kHz (acceptance review at `c340ec1`).
- **Balances** (M2 solo loudness, 10–120 s, `8b3543e/lock/balance.txt`): gurgle −21.58 LUFS (phone −21.68); rush 3.976 LU under (phone-weighted 3.975, target 4); plops 14.953 LU under (phone-weighted 15.130, target 15); full mix −20.02 (48 kHz) and −19.94 (44.1 kHz), so `outputTrim` 2.40 needed no step.
- **Rush under the gurgle** at Size 0 / 0.4 / 1: 3.71 / 3.98 / 4.02 LU at 48 kHz, 3.48 / 3.74 / 3.80 at 44.1 kHz (limit ≥ 3; round 2 screen and acceptance review).
- **Spot spreads** (five 30 s windows per spot, gurgle and plops, limit 2 LU): worst 1.63 LU at defaults and 1.87 at Rockiness 1 (round 2 screen, acceptance review). Before the pick, at `d7ea0fb`: 1.85 (spot 4) and 1.72 (spot 3).
- **Voices (DN1-B):** the budget formula `gurgleRate(1) × bubbleMaxSeconds + plopVoicesMax` = 120 × 0.15 + 10 = 28 ≤ 0.6 × 64 = 38.4 (recipe test). Over 600 s no voice is stolen; the largest observed active count is 39 with every slider at 1 and 19 / 20 at defaults (44.1 / 48 kHz), measured at `8b3543e` (task 06, acceptance review). Before the pick (U-B, `ed99234` and `d7ea0fb`) it was 31 at both rates with every slider at 1 and 14 / 15 at defaults.
- **Grain sweeps** (sweep / static click score of the grains-only render, limit 1.25): at `d7ea0fb` flow 0.811, size 0.942, rockiness 0.796, distance 1.000 (44.1 kHz) and 0.863, 0.835, 0.900, 0.904 (48 kHz); at `c340ec1` at most 0.99. The permanent negative (a −20 dBFS click at the rise of Flow through 0.1, hosted on the full mix at Distance 1) scores 2.418 / 2.461 at `d7ea0fb` and 2.09 / 2.18 at `c340ec1`, so it fails as it must. On the grains alone it was masked: 0.791 / 0.823, the same as the plain sweep, because the sparse Flow 0 static render scores z 22.9 / 21.4 against the click's 12.9 / 15.1 (task 05 receipt).
- **Spot check** at `d7ea0fb`: balance span 1.841 at both rates, smallest adjacent gap 0.129 (44.1 kHz) and 0.130 (48 kHz), loudness span 15.27 LU. Negatives: N1 (spot 4 from seed 2 in windows 1 and 3) fails F1 with drift 1.092, also F2 (7.44 / 7.45 LU) and D0; N2 (every spot replaced by the all-spot render) fails D0, D1 (gaps and span 0.0) and D2 (0.0 LU). At `c340ec1` F1/F2/D0/D1/D2 pass and both negatives fire (acceptance review).
- **DC** (generic `edge values`, limit 0.001; `d7ea0fb/dc/`): worst edge or corner 0.00028 (44.1 kHz) and 0.00026 (48 kHz) at Flow 1 / Size 1 / Distance 0; 600 s default 0.00003; seeds 1–10 worst 0.00031 / 0.00030.
- **Soak** (8 simulated hours per rate, 60 s metered per 600 s window): group loudness −20.23..−19.92 (44.1 kHz) and −20.25..−19.94 (48 kHz) at `d7ea0fb`; −20.27..−19.90 over both rates at `8b3543e`; Main's final gate 6 of 6 soak tests.
- **Bench** (`build/bench --min-factor 150`, AOT): at the lock waterfall 274.9×, Ocean 346.7×, Stream 280.5×, `PASS min-factor=150.0` (`8b3543e/lock/p9.txt`); Main's final gate Stream 285.5×.
- **P9 host comparison against `e3fd488`** (recorded, no verdict; plan amendment A4): `build/bench --scape stream --runs 5` alternating start, now, start, now. At the lock start medians 410.0 and 411.6, now 283.1 and 275.4: start factor 410.80, now 279.25, ratio 0.680 (`8b3543e/lock/p9.txt`). Earlier: 0.683 at `ed99234` (`ed99234/bench/p9.txt`), 0.696 at `d7ea0fb` (`d7ea0fb/bench/p9.txt`). On the host the rebuilt recipe renders at about two thirds of the first recipe's speed; on the phone it stays under the 20 % proxy.
- **P8 report** (`phone_lufs` at defaults, `8b3543e/lock/p8.txt`): Stream −20.16, waterfall −21.75, Ocean −20.72; spread 1.59 LU, under 2 LU, so nothing was raised to the user.
- **Byte baselines** (`.flow/evidence/0d4e546/baseline/`): `DIGEST MATCH cases=28` and an empty Ocean hash diff at tasks 11, 12, 13, 14, 05a, 16 and 18 (receipts), and in the acceptance review at `c340ec1`. `c8184d9` renames one Stream constant and adds a Stream test; its closure review did not rerun them (no shared, waterfall or Ocean file changed).
- **Main's final gate:** engine tests 837 passed at `a6ace19`, 827 at `5013b33` (task 18 deleted two classes' tests), the soak 6 of 6, app tests 375 passed, `FMETRIC` −20.05 (48 kHz) and −19.98 (44.1 kHz). At `c8184d9` the Stream and doc tests passed, 100 (closure review).

## History

- **Round 1 of the bubble A/B (task 03, 2026-12-14, `c15bba4`).** Ten files, a sine bubble (A) and a noise bubble (B, a rising band-pass) at defaults, Flow 0.1, Flow 1, Size 0 and Size 1. Both were heard as "boiling water with wood snapping"; A was closer; the snapping was occasional sharp cracks, about one to three per second (`c15bba4/ab/round1/answers.txt`). The noise bubble was dropped (contract amendment 2026-12-14).
- **The diagnosis** (`docs/reports/stream-sound-diagnosis.md`, `f25f0a1`): bubbles at 250–700 Hz that decay in 2–4 ms, independent random pops instead of runs, a static bed 8 LU down that left 17 % of 10 ms frames as gaps, and 1–6 kHz splashes with a 2 ms attack.
- **The 03b round 1 was never answered.** Plan A2 (the first "sound pass", now `superseded/PLAN-a2.md`) pushed 14 files to the vivo in `/sdcard/Music/fiatsonus-a2-r1/`, with the questions in `.flow/evidence/c15bba4/ab/a2/round1/questions.txt`. The user cancelled the answer form; on 2026-12-15 the sound quality pass superseded the round. No answers exist.
- **The sound quality pass** (contract amendment 2026-12-15): Stream rebuilt as unit 2 of `sound-quality-pass` on the shared `Bubble` and `FlutterBand`, with the per-layer A/B picks of parent P7, the by-ear pitch cap of P4, the phone-weighted loudness report of P8 and the CPU rule of P9. The imported strategy (`.flow/handoffs/sound-quality-pass/plans/02-stream-sound-PLAN.md`) was checked against the real `sound-common` code; its deviations are under "Decisions and why".
- Then, in order: amendment A1 (spot spread, task 11), A2 (task 14's gates), A3 (the DC check, task 05a), A4 (P9 host rule), the rounds of task 15, the lock (task 16), the docs and listening set (task 06), A5 (the picker, task 17), A7 (dropping the switched-off code, task 18, and the rename at `c8184d9`), and the campaign (task 08, with A6).

## Decisions and why

- **Per-spot emission.** Each fixed spot has its own grain timer at `gurgleRate(Flow) × share × (1 + walkDepth × walk)` (`gurgleRate` 15 → 120 per second, a rate walk at 0.2–1.0 Hz), so a spot keeps its place, level and pace while the brook moves. The plan built a timer with a regularity knob (`SpotEmitter`) and pitch runs (`PitchRun`) so the ear could choose against pure Poisson; the user picked U-A, which switches both off. Amendment A7 (with the user, 2026-12-16, acceptance finding 1) then replaced `SpotEmitter` with the shared `GrainCloud` and the run with an inline draw, deleted both classes, their tests and `gurgleFreeShare`/`gurgleRegularity`, and amended contract item 1: each spot's bubble timing is random (Poisson) and each bubble's pitch is drawn on its own within the spot's range, with no pitch runs. Renders stayed byte-identical (identity `f81ba5f6…8264` and a stressed 44.1 kHz render `bcffbbae…d44b` before and after).
- **Every random draw is kept.** A bubble still draws all six values in the old order; the first and third are discarded, so every seed keeps its bubbles. A golden test (`seed 1 renders the same bytes (keeps every random draw)`, 6 s through `renderOffline`, an FNV-1a hash and the sum of absolute samples) fails when either discarded draw is removed (closure review mutations). `pitchRunRatio` was renamed `pitchSpreadRatio` (`c8184d9`).
- **The centre cap instead of a per-bubble clip.** A spot's centre is `min(600·3^p × sizeShift(s), 1635 Hz)`, where 1,635 = 2,400 / (1.15 × (1 + ln 10 × 0.12)) folds the pitch spread and the largest rise into the cap. Every bubble then stays under 2,400 Hz at its −20 dB point by construction and keeps its spread and rise; the imported per-bubble `min(f, cap / (1 + 2.3ξ))` flattened every capped spot to one pitch, a beep at Size 0. Plop bubbles, uncapped in the import, are lowered to 1,951 Hz by the same rule.
- **The rush is three `FlutterBand`s** (low pink 900·r Hz, mid pink 2,400·√r Hz, high white 5 kHz; slow 0.1–0.5 Hz and fast 3–9 Hz walks), the bed's replacement, not a river layer. Each band renders exactly once per block, at level 0 when the rush is soloed out, so its walks never depend on the solo.
- **Plops are a slap plus a bubble chain under one gain.** The bubble levels are `plopGain × 0.4` (the import's bubble/slap ratio), so rule T scales the layer with one number. Their pending bubbles sit in a fixed list of four; a recipe test pins the shortest plop gap above the longest pending span, and the voice term at 10 (two plops can overlap).
- **Ladders and screening.** Each group offered at most three candidates from a fixed ladder (K5), each balanced by rule T and screened against the automatic gates before a round; a candidate that failed a gate was not offered, because it could not be locked (round 1: R-A and L-C).
- **Amendment A1 — the bubble level spread (10 dB) and the spot walk depth (0.3) were fixed by measurement, not by ear.** The imported −18·√U dB level law put about 55 % of a spot's energy in its loudest 5 % of bubbles, so a sparse spot (70–170 bubbles per 30 s window) varied 1–1.4 dB between windows and failed the spot-spread gate: 10 seeds, 9/88 spots over 2 LU at defaults and 17/88 at Rockiness 1 (seed 1 worst 3.02 / 2.96 LU). The user's option 1: spread 10 dB, `bubbleGain` 0.260 (0.4 × 0.6506, the same gurgle loudness, −22.99 LUFS before and after), `spotWalkDepth` 0.3, the W ladder removed. After: 0/88 in both configs, seed 1 worst 1.67 / 1.82 LU (agent receipts Stream11Spread, Stream11Resume). At Flow 0 (not gated) task 11 measured spreads up to 2.22 (spot 3) and 2.20 (spot 9).
- **Amendment A2 — a change by measurement.** After the trim the 500–2,200 Hz window failed three gates together: below500 0.347 / 0.346, `crack_s` 1.35 / 1.54, rush under the gurgle at Size 0 2.32 / 2.09 LU. A bubble's energy rises steeply as its pitch falls (the level boost below 700 Hz and the longer ring: a 500 Hz bubble carries about 14 × the energy of a 2 kHz one), bubbles under 900 Hz carried 97 % of the gurgle's energy below 500 Hz, and the gurgle swings 4.7 LU over Size against the rush's 1.07. The user's option 2: centres 600–1,800 Hz, pitch cap 2,400 Hz, the rush's Size slope 5 dB per unit, the fizz removed (contract amendment 2026-12-15). The P ladder was redrawn inside the gates (PLAN K5, `.flow/plans/stream/a2-screen/`):

  | | below500 | crack_s | rush under at Size 0 | worst spread (defaults / Rockiness 1) | seed-1 centres at defaults | at Size 0 |
  |---|---|---|---|---|---|---|
  | P-A 650–1000, 1500 | 0.279 / 0.280 | 0.00 / 0.00 | 4.12 / 3.86 | 1.83 / 1.63 | 665–992 Hz | 8 of 9 at the 1022 Hz cap |
  | P-B 600–1800, 2400 | 0.265 / 0.265 | 0.10 / 0.13 | 3.70 / 3.47 | 1.86 / 1.78 | 632–1635 Hz | 4 of 9 at 1635 Hz |
  | P-C 700–1800, 2400 | 0.193 / 0.193 | 0.23 / 0.25 | 3.78 / 3.55 | 1.84 / 1.73 | 732–1635 Hz | 5 of 9 at 1635 Hz |

  P-A is the P4 candidate at or under 1.5 kHz; the user picked P-B, so the design doc's pure-sine rule now names 2,400 Hz.
- **Rule T repeats its step.** A layer's gain moves by `10^((measured − target) / 20)`, rounded to three digits, and is measured again, up to three times, until it lands within 0.2 LU, because the plop solo is not linear in its gain: one step from 1.0 landed 14.49 LU under, a second from 0.4 14.99 (`a2-screen/T_untrim.txt`).
- **The off-default cracks are not gated.** `crack_s` is 2.49 at Size 0 and 1.15 at Flow 0.1 at the lock; the contract gates the defaults only. Round 1 played the P group at Size 0, round 2 played Size 0 and Flow 0.1, and the user heard no cracks or snaps (round 2 question 5, sign-off line 5).
- **Identity before trim.** The lock applied the accepted patch and first proved the render equal to the accepted state's (`f81ba5f6…8264`), then trimmed by rule T (0 steps). So the code that ships is the sound that was heard.
- **CPU and battery by parent P9.** On the vivo the `render_ratio_pct` of a 10-minute screen-off run must stay ≤ 20.0 with zero underruns; above it a stage-1 battery session decides. This replaced the "1.5 × the waterfall's ratio" rule. On the host the gate is `build/bench --min-factor 150`; the comparison with the unit's start `e3fd488` is recorded with no verdict (A4, parent P9 amended 2026-12-16 with the user, option A): the ratio was 0.683 at `ed99234`, under the old 0.8 floor, and a host ratio does not measure the phone's cost, which the proxy does.
- **The click split.** As for Ocean, the click limit 12 judges Stream without its grains (the rush alone, `streamWithoutGrains`) in sweeps, toggles, edges, the 20-cycle test and the crossfade; the grains get the relative sweep check (≤ 1.25 × the largest static render) and a permanent negative.
- **The grain negative's host** (contract settled decision 2026-12-16): on the grains alone the −20 dBFS click at a Flow change was masked by sparse bubbles near silence, which set the static reference z. The negative now runs on the full mix at Distance 1, where the rush fills the gaps and the distance low-pass softens bubble onsets; the click size, detector and thresholds and the positive sweeps are unchanged. Accepted limit: a grains-only sweep near silence cannot tell a small click from a sparse bubble.
- **Coupled spot distance** (kept from the first plan): a spot's distance (2–6 m) follows its activity, the most active spot nearest, so the level span between spots (15.27 LU at seed 1, `d7ea0fb`) gives the headphone question loud and quiet places and the spot check a deterministic level order.
- **Evidence-only byte baselines.** The waterfall's 28 digests and 12 Ocean render hashes at `0d4e546` live in `.flow/evidence/0d4e546/baseline/`, not in the repository (unit 4 rejected a committed Ocean digest set).
- **The soundscape picker is one row** (A5, contract item 3 amended 2026-12-16 with the user). With three chips the `Wrap` broke onto a second row and pushed Ocean's reset under the bottom bar, so `main_screen_test.dart` "fits 393 x 780 dp for every real soundscape" had failed since `c15bba4`. The chips now sit in one `Row` in a horizontal `SingleChildScrollView`; keys and semantics identifiers are unchanged, and a test pins every chip on one row.
- **The sign-off reuses round 2** (A6, with the user, 2026-12-16): the locked code renders the accepted state byte for byte and sign-off lines 1–5 are round 2's questions 1–5, so their answers stand; only the 10-minute file, switching in the app and the headphone question were asked on the release build.

## The bubble attack (amendment A3, task 05a)

- **What failed.** The generic `edge values` DC check (limit 0.001) at Flow 1 / Size 1 / Distance 0: 0.00120 / 0.00125 at 44.1 kHz (Rockiness 0 / 1), 0.00117 / 0.00121 at 48 kHz; seeds 1–10 up to 0.00200 (seed 5).
- **Why.** `spawnTone` starts every sine at phase 0, and a bubble with a linear attack `Ta` then a decay has a mean of about (1/ω)·sin(ωTa)/(ωTa): positive below 500 Hz and negative at 500–1000 Hz for the 1 ms attack. At Size 1 the centres drop × 0.55 and the low bubbles get the 1.5 level boost, so the gurgle sums to a DC that the distance low-pass, the reverb and the master all pass (the master has no DC removal).
- **Chosen (the user's H).** The attack is the whole number of half periods nearest 1 ms, at least one, capped at a third of the bubble's length (`StreamRecipe.bubbleAttack`, used by gurgle and plop bubbles). A half-period attack leaves the bubble's mean near zero. Measured (`d7ea0fb/dc/`): worst corner 0.00028, 600 s 0.00003, seeds 1–10 0.00031; every task-14 value within its tolerance; no CPU cost. Onsets are 0.67–1.33 ms above 500 Hz, up to 1.74 ms (gurgle, 287 Hz) and 2.27 ms (plops, 220 Hz); round 1 named no soft, blurred or clicking onset (`6f78c2f/ab/round2/step6.txt`).
- **Rejected, with numbers** (`.flow/plans/stream/a3-diagnosis/`):
  - W, whole periods: DC 0.00001, but the rush under the gurgle at Size 1 moved to 4.15 / 3.92 LU (+0.12, outside task 14's ± 0.05) and low onsets grew to 4.5 ms.
  - B20, a 20 Hz high-pass on the bus after the voice pool: DC 0.00003 and the sound unchanged, but a change of Stream's structure and about 3.5 % bench cost.
  - G20, a 20 Hz high-pass on the grains only: DC 0.00003, about 5 % cost, two extra buffers.
  - A constant 3 ms attack: DC 0.00025, but the rush balance went to 4.26 LU and the rockiness grain sweep failed at 48 kHz (1.268 > 1.25).
  - A constant 2 ms attack: DC 0.00059, a thin margin.
  - Loosening `maxDc`: a contract change.
- Ocean's foam has the same mechanism (worst 0.00052, under the limit); it is not changed in this unit.

## Rejected alternatives

- The noise bubble (a rising band-pass): heard as boiling water like the sine bubble, and further from a stream (task 03).
- For A1: a 12 dB spread (seed 1 spot 4 at 2.11 LU, 5/88 at Rockiness 1); 9 dB (as robust as 10 dB, less level variety); 10 dB with the walk at 0.5 (3/88 at Rockiness 1); the walk change alone (6/88 and 8/88); other level-law shapes (18 dB cubed 2.10, 12 dB linear 2.06 on seed 1).
- The first sound pass's candidates (plan A2, `superseded/PLAN-a2.md`): longer gurgle rings, a louder and wider-moving bed, a slap splash, and a global or per-spot surge. Superseded unheard (the 03b round was never answered).
- A per-bubble pitch clip: a capped spot plays one pitch.
- "None" and "slap only" plop candidates: contract item 1 defines plops as a slap followed by bubbles.
- The planned 2–5 kHz fizz: cracks in every window tried at 9 and 12 LU under the gurgle; at 16 LU under still 2.99 cracks per second at Flow 0.1. A fizz kept at gain 0 was not an option either (PLAN K3: no zero-gain path); the layer, its constants and tests were deleted.
- A2's other options: option 1, keeping the 3,000 Hz cap (Size 0 `crack_s` 4.65); option 3, keeping the fizz at 16 LU under (Flow 0.1 `crack_s` 2.99). The top-capped window (600 Hz floor, cap 2,200: spots 2, 3, 8 share one centre at defaults). Single levers: `bubbleMinHz` 700 (`crack_s` 2.54), `bubbleLevelBoostMax` 1.0 (below500 0.326), `bubbleMaxSeconds` 0.10 (`crack_s` 2.44), `pitchCapHz` 2,000 (below500 0.335). The old P-A (below500 0.563) and P-C (`crack_s` 4.75). Other P shapes: 600–1,000 Hz / cap 1,500 (below500 0.322) and 550–1,650 / 2,200 (0.317) fail below500; a higher top or cap fails or nears the crack gate (650–2,000 / 2,700: 0.55; 700–2,100 / 2,800: 0.95; 650–1,900 / 2,500: 0.35 at 44.1 kHz; 600–2,000 / 2,600: 0.38).
- For the grain negative's host: grains alone at Distance 1 (1.403 / 1.765, too thin a margin at 44.1 kHz) and the full mix at default params (1.168 / 1.157, under 1.25).
- Keeping `SpotEmitter` and `PitchRun` after pick U-A: two classes that do nothing in what ships, one of them a copy of `GrainCloud`.
- A literal "at most 38 voices observed" (DN1-L): it needed a shorter ring or a lower top rate, reversing the diagnosis' longer-ring lever. DN1-B (the formula at most 38, no stealing, the peak recorded) was chosen.

## Traps

- **The spot spread is a property of sparse spots.** A level law that puts the energy in a few loud bubbles makes a spot with 70–170 bubbles per window swing window to window; check it over 10 seeds, not one.
- **A spot-spread measure with untrimmed layers lies.** At `plopGain` 1.0 (7.3 LU under the gurgle) the full grain set measured 2.22 / 3.59 LU; measure the spread after the trim.
- **A zero-gain layer still claims voices.** `VoicePool.spawn` takes a slot for a silent grain: the A2 probe's fizz at gain 0 raised `most` to 16 / 35, deleting it gave 15 / 31 (task 14).
- **The plop solo is not linear in its gain** (rule T needs repeated steps).
- **Phase-0 sine bubbles carry DC** unless their attack ends on a half period, and nothing downstream removes it.
- **A grains-only click sweep near silence cannot judge a small click**; host the negative where the reference is not set by sparse bubbles.
- **The two discarded draws per bubble keep every seed.** Removing them changes every Stream render; the golden test catches it.
- **`renderOffline` rejects renders under 6 s** (the golden test renders 6 s).
- **The centre cap merges spots at Size 0** (4 of 9 at 1,635 Hz for seed 1), so "each spot has its own pitch range" holds at default Size.
- **The rush margin is smallest at Size 0 and 44.1 kHz** (3.48 LU); a rush or gurgle change must re-measure it at both rates.
- **The screen-off run takes about 11 minutes.** A tool call with a 300 s limit cuts it off; force-stop the app and check that no wake lock or notification is left before running it again (task 08 device run).
- **`CPU MISS … limit_pct=5.00` is not a failure**, and the leftover-notification race still happens (`repaired=3`, zero leftovers).

## Open

- A stage-1 battery session for Stream was not run (the proxy passed at 16.03).
- The off-default cracks (2.49 per second at Size 0, 1.15 at Flow 0.1) have no gate; only the ear judged them.
- Spot spreads at Flow 0 exceed 2 LU for sparse spots (2.22 and 2.20 at task 11, before A2 and the pick; not measured since); the contract's spatial check runs at defaults.
- The largest active voice count, 39 with every slider at 1, is above the formula's 28 and the 38.4 margin; no voice is stolen.
- The inline pitch offset has no direct range test since `pitch_run_test.dart` went; the texture gates and the pitch-cap grid cover it indirectly (closure review).
- The golden test covers seed 1 at defaults for 6 s only; it is not a general Stream output baseline.
- `stream_test.dart`'s golden hash masks with `& 0xffffffffffffffff`, which does nothing on the VM, and builds `sink.data` twice (closure review, minor).
- No test scrolls the picker sideways or taps a chip that has scrolled off screen; in the test font at 393 dp the Stream chip ends at x = 416 (acceptance review). On the phone the switch script tapped it.
- The listening set's generic "Also note" list repeats "No audible repeat in the long file", which Stream's seventh sign-off line already asks.
- Ocean's foam bubbles have the same phase-0 DC mechanism (0.00052, under the limit).
