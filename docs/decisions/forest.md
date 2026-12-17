# forest (unit 6): decisions

## Summary

Unit 6 of fiatsonus adds the fourth soundscape, Forest, a night forest: a quiet air bed (low-passed pink noise), leaves (white noise through one band-pass that a slow wind walk moves), short rustle grains in strong gusts, and up to 12 crickets and 4 katydids. Each insect is a fixed individual drawn from the seed, with its own place (pan and distance), pitch and tempo, and its own persistent voice. The insects pause now and then for 2 to 10 s, fall quiet together in a group hush and restart one by one, and each cricket's tempo drifts slowly toward its two nearest neighbours by pan, never more than 6 % from its own. Its params are Insects, Warmth and Wind (defaults 0.5, 0.5, 0.3). There is no reverb, no distance stage, no Distance param and no Frogs layer (Frogs are parked in the design doc).

The user picked the sound by ear on the speaker of a vivo I2505: ladder A, the design doc's recipe, in all three groups (crickets, katydids, leaves); round 2 then asked for the katydids 3 LU quieter and the leaves 3 LU louder, and the nudged run was accepted (`.flow/evidence/2624f6a/ab/round1/answers.txt`, `round2/answers.txt`, `round2n1/answers.txt`). The user signed Forest off on the release build on 2026-12-17 (`.flow/evidence/2ef3a19/listening/answers.txt`).

The work is on `feat/forest` after `6b9272b` (`git log --oneline 6b9272b..`), the accepted head `2ef3a19`. The app's only change is the name entry `'forest': 'Forest'` in `soundscape_names.dart`; the picker, sliders, reset and settings follow the engine's registry. No new dependency, permission or network use.

The waterfall's, Ocean's and Stream's output did not change: `DIGEST MATCH cases=28`, `OCEAN MATCH lines=12` and `STREAM MATCH lines=12` against the `6b9272b` baselines (`.flow/evidence/6b9272b/baseline/`) after every task that changed the engine's `lib/`, at the lock and at `2ef3a19`.

## Measured on the phone

The ear rounds and the acceptance campaign ran on the vivo I2505 (hardware serial `10DG1E044B000B4`, over wireless adb) on 2026-12-17, by the user's choice: the I2219 that earlier units used was not available. The contract says "the vivo" and every limit stayed the same, but the I2505's numbers do not compare directly with the I2219 numbers of earlier units (for example Stream's `render_ratio_pct` 16.03 in `stream.md`). Release build `2ef3a19`. The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it, and `2ef3a19/campaign.txt` lists every verdict.

| Capsule | Head | Result | Key numbers | File |
|---|---|---|---|---|
| `release-build` | `2ef3a19` | PASS | APK sha256 `0345d55f705b620d459dd9db40bf039b9894548f6c07e7cc47d0f88e26d98f3f`, 53989743 bytes; `device_apk_sha256` read back from the phone is the same | `2ef3a19/release-build/sha256.txt`, `size.txt`, `install.txt` |
| `layout-dump` | `2ef3a19` | PASS | `soundscape-forest` bounds `[785,374][989,506]`, width 204 px, on a 1080 × 2392 px screen (waterfall `[44,374][295,506]`, ocean `[317,374][522,506]`, stream `[544,374][763,506]`), so the Forest chip is on screen without scrolling; `attempt1/` is a dump of the locked keyguard (the phone slept after the install), kept | `2ef3a19/layout-dump/verdict.txt`, `ui.xml`, `attempt1/` |
| `cpu-p9` | `2ef3a19` | PASS-WAIVED | `render_ratio_pct=10.47` against the 20.0 limit; `wall_s=601.820`, `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `foreground=true`, `process_cpu_pct=12.82`, `render_ratio_at_max_freq_pct=2.60`, `engine_rate=48000`, `device_rate=48000`, then `PASS`; the script then printed `screen_off_run.sh: unlock the phone` and `exit=1` (plan amendment A3) | `2ef3a19/cpu-p9/attempt1/report.txt`, `attempt1/console.txt`, `verdict.txt` |
| `notification-stop` | `2ef3a19` | PASS | after `play.sh`: `FSTATE phase=idle`, `service and notification gone; wake lock released`, `PASS`, `exit=0`; this capsule does not show which soundscape played (switch-playing does) | `2ef3a19/notification-stop/console.txt`, `play-console.txt`, `notification.txt` (empty) |
| `stop-loop` | `2ef3a19` | PASS | `PASS mode=inapp stops=20 leftovers=0 services=0 wake_locks=0 repaired=14` | `2ef3a19/stop-loop/summary.txt` |
| `switch-playing` | `2ef3a19` | PASS | `FSWITCH from=waterfall to=forest phase=playing`, `FSWITCH from=forest to=waterfall phase=playing`; notification titles `Forest`, then `Waterfall`, both `FOREGROUND_SERVICE`; `RESULT switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=0`; `FLEAD … underruns=0`; the script tapped `soundscape-forest` at 887,440; nothing left after Stop | `2ef3a19/switch-playing/console.txt`, `switch_forest.txt`, `switch_waterfall.txt`, `notification_forest.txt`, `notification_waterfall.txt`, `flead.txt`, `notification_after_stop.txt` (empty) |
| `settings-restart` | `2ef3a19` | PASS | saved and, after a force stop and relaunch, loaded the same JSON, now with `"forest":{"insects":0.5,"warmth":0.5,"wind":0.3}` | `2ef3a19/settings-restart/saved_line.txt`, `loaded_line.txt` |
| `timer-screen-off` | — | NOT RUN | not required: parent shared decision 10 (added 2026-12-17) runs the app-machinery capsules only when the app diff touches playback, service, timer or settings code, and Forest's app diff is one line in `soundscape_names.dart` (contract acceptance 7 as amended) | `2ef3a19/campaign.txt` |
| `listening` | `2ef3a19` | SIGNED | the 600 s file pushed to `/sdcard/Music/fiatsonus-forest-signoff/` with the same sha256 `f8933c66cbb411ff6f3771c596275d6512afce59938ace658cf38749e25f6262` on the phone; Forest selected in the app; set at seed 1, 48 kHz: `01-defaults.wav` −20.6 LUFS, peak −6.9 dBFS; `11-defaults-long.wav` 600 s, −20.3 LUFS, peak −6.2 dBFS | `2ef3a19/listening/answers.txt`, `questions.txt`, `verdict.txt`, `pushed-sha.txt`, `set/README.txt` |

- `render_ratio_pct` 10.47 is under 20.0 with zero underruns, so the stage-1 battery session (plan task 17) did not run.
- `cpu-p9` is waived, not clean (plan amendment A3, the user's decision): the measurement completed and passed in `attempt1`; the script exited 1 only at its post-run "unlock the phone" step, because the I2505 has a PIN keyguard. The user stopped the rerun (`attempt2-aborted/`, about a minute in); its clean-up found `service_present=no`, `notification_present=no`, `audio_wake_lock_held=no` (`2ef3a19/cpu-p9/attempt2-aborted/cleanup.txt`).
- The `CPU MISS render_ratio_pct=10.47 limit_pct=5.00` line in `report.txt` is the battery script's old absolute limit, a diagnostic since unit 2c.
- `repaired=14` is the known leftover-notification race, covered by the app's repair as in `app-shell.md`; zero leftovers. It fired on 14 of 20 stops on the I2505 against 3 of 20 on the I2219 in Stream's run.
- `settings-restart` moves the Waterfall's slider, as in Stream's campaign; Forest's stored settings are proved on the host (task 10) and seen at their defaults in the loaded line.

The ear rounds (H = `2624f6a`; files 45 s, seed 1, 48 kHz, 16-bit, the full mix, every file normalised on its own to −20 LUFS, none peak-limited; phone speaker, headphones for the follow-one-cricket question):

| Round | Result | Key numbers | File |
|---|---|---|---|
| 1 | `PICK C=A K=A L=A` | 12 files in `/sdcard/Music/fiatsonus-forest-r1/`: crickets at defaults and at Insects 0, katydids at Insects 1, leaves at Wind 0.8; LUFS −20.071 to −19.963; every candidate passed screening, so all three of every group were offered; Q1, Q2, Q3: A; the beep, static and hiss follow-ups and Q4 left blank | `2624f6a/ab/round1/answers.txt`, `questions.txt`, `files.txt`, `phone.txt` |
| 2, run 0 | `NUDGE katydids=-3 leaves=+3` | the combined pick is H itself (empty patch); 7 files in `/sdcard/Music/fiatsonus-forest-r2/` (defaults, each slider at 0 and 1); Q4 "katydids quieter, leaves louder, air fine"; Q6 "air yes, no static; rustles fine"; Q8 "accept (the form's Accept, given together with the Q4 balance changes)". Q1, Q2, Q3, Q5, Q6a and Q7 were text fields prefilled with the expected answer, submitted unchanged | `2624f6a/ab/round2/answers.txt`, `candidate.txt`, `files.txt` |
| 2, run `round2n1` | `ACCEPT` | targets katydids 9, leaves 9, air 18 LU under the crickets, rustle 8 LU under the leaves at Wind 1; 7 files in `/sdcard/Music/fiatsonus-forest-r2n1/`; asked open: Q1 no, Q2 yes, Q3 yes, Q4 "katydids fine, leaves fine, air fine", Q5 no, Q6 "fine; rustles fine", Q7 no, Q8 accept; accepted 45 s renders sha256 `b403e29a93d6d8013c5d80b7e7207950d4fc42c87f8c6789fc84d5ec1601bf55` (48 kHz) and `2e86f8b86e38b263d49a1a30bfca40640aa7927586ef0067686edc1223452121` (44.1 kHz) | `2624f6a/ab/round2n1/answers.txt`, `questions.txt`, `candidate.txt`, `accepted.txt` |

The lock (`fa6f6b3`) applied `round2n1/candidate.patch` and rendered both accepted hashes before any trim (`MATCH 48000 MATCH 44100`); removing the three neutral levers (`89b2dd9`) kept both (`2624f6a/lock/identity.txt`).

The sign-off (CP3, release `2ef3a19`, `2ef3a19/listening/questions.txt`) asked four questions open: no insect like an alarm, beep or phone tone (in the app, phone speaker); follow one cricket for a minute (in the app, headphones); does the 10-minute file ever sound like a loop; each slider to its lowest and highest end, anything wrong or any click. The user cancelled the answer form and answered "all good" in chat. That one answer covers Q1 to Q4 together; no question got its own answer. `DECISION: SIGNED`.

## Host numbers

From the evidence files named, relative to `.flow/evidence/`. Seed 1, defaults, 48 kHz unless stated. `2ef3a19/records/checks-printout.txt` is `dart test -r expanded test/checks/forest_individual_test.dart test/checks/forest_checks_test.dart` at `2ef3a19` (56 tests passed).

- **Level, the mean of seeds 1 to 10** (`renderMaster`, 600 s, `lufs(10, 600)`, `outputTrim` 1.1; `2624f6a/lock/trim.txt`):
  - 48 kHz: −20.32 −19.99 −19.96 −19.91 −19.87 −20.32 −20.07 −19.97 −19.94 −19.62, mean −19.996.
  - 44.1 kHz: −20.30 −19.96 −19.93 −19.88 −19.84 −20.28 −20.05 −19.95 −19.91 −19.60, mean −19.971.
  - Within −20.00 ± 0.10, so the lock's trim took 0 steps. Every seed lies inside the −21..−19 band; at `2ef3a19` the seed-level check printed the same ten 48 kHz values (`SEED LUFS`, `checks-printout.txt`).
- **Balance**, LU under the crickets alone (seed 1, 10–120 s; `2624f6a/ab/round2n1/candidate.txt`): katydids 9.017 (target 9), air 17.996 (18), leaves 9.012 (9); the rustle 8.189 under the leaves alone, both at Wind 1 (8). Gains: Cricket 0.2, Katydid 0.158, Air 0.0386, Leaves 0.299, Rustle 2.69, Output trim 1.1.
- **`phone_lufs` at defaults** (`tool/metrics.dart`, 10–70 s; `2624f6a/lock/p8.txt`): seed 1 waterfall −21.70, Ocean −20.41, Stream −20.16, Forest −20.79; Forest over seeds 1 to 10 from −20.79 to −19.59, mean −20.172. Spread with Forest's seed 1: −20.16 − (−21.70) = 1.54 LU; with its ten-seed mean: 1.540 LU (limit 2.0, both PASS).
- **Bench** (`build/bench --min-factor 150`, AOT, the median of five runs' medians): at the base `6b9272b` waterfall 167.7×, Ocean 309.2×, Stream 287.5× (`6b9272b/baseline/bench.txt`); at the lock (`89b2dd9`) waterfall 168.7×, Ocean 311.5×, Stream 288.3×, Forest 517.7×, every run `PASS min-factor=150.0` (`2624f6a/lock/bench.txt`).
- **Voices:** the soak's largest active count is 9 at both rates (`maxVoices`, `2624f6a/lock/soak.log`); only the rustle uses the pool of 16, and no insect voice can be stolen.
- **Soak** (8 simulated hours per rate, one 600 s window per group, `2624f6a/lock/soak.log`): `faultBlocks` 0, `GC lines: steady 0` at both rates, group loudness −20.41 to −20.08 LUFS over both rates, peak 18143 (44.1 kHz) and 18189 (48 kHz). F2 was not needed.
- **Grain sweeps** (sweep over static click score of the grain layers, limit 1.25; `checks-printout.txt`): insects 0.934, warmth 0.932, wind 0.333 at 44.1 kHz; 0.879, 0.641, 0.317 at 48 kHz. The permanent negative (a click on a Wind rise through 0.25, hosted at Insects 0 and Warmth 0) scores 5.345 / 4.061 at 44.1 / 48 kHz, at least 2.0 required.
- **Fixed-spot check** (`checks-printout.txt`, ten 60 s windows over 610 s): cricket 0 at seed 1, 48 kHz: mean balance −0.0733 against −0.0733 from its pan, median pitch 5380.1 Hz against 5393.6 Hz, median gap 0.6687 s against 0.6363 s nominal, 13 pauses, pause lengths spanning 6.69 s. Cricket 0 at seed 2: balance 0.9455, pitch 4973.7 Hz against 4973.7, gap 0.6323 s against 0.6296, 13 pauses, span 7.22 s. Cricket 1: balance −0.8596, pitch 4494.3 against 4505.5 Hz, gap 0.4185 against 0.3966 s, 12 pauses, span 7.37 s. Cricket 2: balance 0.7179, pitch 3845.9 against 3845.9 Hz, gap 0.7702 against 0.8124 s, 14 pauses, span 12.26 s. At Insects 1 all 12 crickets and 4 katydids hold their pan (cricket 0: −0.0733461505834817 and −0.07334651829647283 against −0.07334639876036574). The negatives fail as they must: N1 `{P1, P2, H1, T1}`, N2 `{Q2}`, N3 `{Q1}`, N4 `{P2, H2, T2}`.
- **Edge band:** the edge and corner renders measure −26.81 (48 kHz) to −16.36 (44.1 kHz) LUFS; the check's band is −30..−13 (the comment in `test/checks/forest_checks_test.dart` since `e075ad9`).
- **Byte baselines** (`.flow/evidence/6b9272b/baseline/verify.sh`): `DIGEST MATCH cases=28`, `OCEAN MATCH lines=12`, `STREAM MATCH lines=12` at the lock (`2624f6a/lock/base.log`) and at `2ef3a19` (`2ef3a19/records/base.log`, exit 0). The Red copy with one Ocean hash changed prints `OCEAN DIFF` and exits 1 (`6b9272b/baseline/negative.txt`).
- **Gates at the lock** (`2624f6a/lock/gates.txt`, at `89b2dd9`): `dart format` 0 changed, `dart analyze` no issues, `dart test -x soak` +1058 passed, the Forest soak +2 passed.

## History

- Task 01 captured the base at `6b9272b`: the waterfall's 28 digests, Ocean's and Stream's 12 render hashes each, and the bench medians (`.flow/evidence/6b9272b/baseline/`).
- `af88e4e`: `sine01` moved to `dsp_math.dart` unchanged and `Modulator` gained a rate scale (1.0 renders every old output bit for bit; fallback F1 was not needed).
- `7e253a3`, `80dd25b`: the recipe, the fixed individuals, and the exact band-pass noise gain in `bandNoiseNorm` (task 04's escalation).
- `824bd5b`, `7ede450`, `8a30d93`: the cricket and katydid voices, the chorus timing, then the soundscape and its registry and app name.
- `b3f6855`: the four layer gains by rule T and a first trim on seed 1 alone.
- `2b64a70`: the chorus state in `Float64List` (task 08's escalation: the soak saw steady-phase GC).
- `87a4748`: amendment A2, the trim on the mean of seeds 1 to 10 (task 07b).
- `10f821e`, `2c1a9aa`, `2624f6a`: the automatic checks and soak, the fixed-spot check, and the app tests.
- Ear round 1 and round 2 (two runs) on the I2505 at `2624f6a`; no commit.
- `fa6f6b3`: the lock (picks, nudged gains, trim 1.1, identity MATCH); `89b2dd9`: the three neutral levers removed (identity MATCH).
- `50816bb`, `59513ee`, `ec36119`: the sign-off questions in the listening set, the design doc as built with Frogs parked, the check comments refreshed.
- The host gate and the acceptance review after task 14. Its three findings were fixed in `0e4bc17` (the count and Warmth functions read their numbers from the recipe constants, and the unused `cricketMaxPulses` went), `e075ad9` (the edge band's lower end −30 and the click comment's numbers corrected) and `2ef3a19` (the design doc's click and pause notes). The closure review accepted; the output is byte-identical.
- Task 15 built the release APK at `2ef3a19`; task 16 ran the campaign and the sign-off on the I2505 (amendment A3 for `cpu-p9` and `timer-screen-off`).

## Decisions and why

- **A voice per individual.** Each of the 12 crickets and 4 katydids owns one persistent voice for the whole run, and only the rustle uses `VoicePool` grains. An insect is a train of raised-cosine pulses with whole-sample counters; `VoicePool`'s attack and exponential decay cannot make that shape, and a persistent voice keeps its place, pitch and noise reader and can never be stolen. No shared primitive got a new envelope.
- **The params stay the doc's.** Insects 0.5, Warmth 0.5, Wind 0.3, nothing added. Warmth scales the cricket chirp rate only (0.6 to 1.5 times); the katydids keep their bursts.
- **No reverb, no distance stage.** Distance acts only through one gain per individual, `spotGain`: a distance level times an air tilt, floor 0.3 (rule S5). For these narrow-band voices that gain is the same as a low-pass at the carrier, so far and high insects are also duller (the reading of contract item 2's "level and brightness").
- **Everyone always simulates.** All 16 individuals run their timelines whatever Insects, the solos or audibility say; Insects only chooses which slots sound, as a prefix of the slot order, latched at a chirp or burst start. Each consumer has its own `Rng` salt and draws every value every time, so the layer solos sum to the mix and the fixed-spot check judges the same insect in every render.
- **Fixed strata.** Every trait comes from its own stratum of the trait's range at a drawn position inside it. The seed rotates the pan strata and the cricket pitch strata; distance, tempo, pulses and pulse length stay with the slot, so seeds differ in where the insects sit more than in how loud the chorus is.
- **The click split.** An insect pulse after silence scores far above the click limit 12 (24 to 42 in the planning probe), so the limit judges Forest without its grains (`forestWithoutGrains`, air and leaves). Judged on the full mix, every click assertion failed except the insects sweeps. Rustle, crickets and katydids get the relative sweep check (at most 1.25 times the static score) and a permanent negative.
- **The negative needs a gap.** It is hosted at Insects 0 and Warmth 0, the fewest insects at the slowest chirp rate, with the click on a Wind rise through 0.25, where the rustle stays silent. Through Wind 0.5 the click landed on a pulse at 44.1 kHz (ratio 0.66 / 1.46 at 44.1 / 48 kHz) and did not fail as a negative must.
- **S4 and its exemptions.** The 22 LU layer floor is checked at defaults, Insects 0, Warmth 0 and Wind 0, with exemptions where the contract makes a layer silent: the katydids at Insects 0 (contract item 4 maps them to none; contract amendment A-1), the leaves at Wind 0, and the rustle wherever Wind is 0.5 or less (no gust passes 0.5 there). The rustle and the leaves are judged at Wind 1 instead.
- **Pan within ±0.9.** The doc's −1..+1 is used as ±0.9, so no insect sits fully in one ear.
- **Pauses as two rules.** The doc's "pause now and then and restart one by one" is read as individual pauses (a chance of 0.01 per second of the cricket's own tempo at each chirp, 2 to 10 s) plus a group hush (first at 12 to 30 s, then every 40 to 120 s) after which each insect returns after its own 2 to 10 s.
- **Drift within ±6 %.** "Drift toward a shared tempo" is read as each cricket moving toward the mean of its two nearest neighbours by pan, at most 2 % of its own tempo per minute and never more than 6 % from it, so contract acceptance 4's fixed tempo holds (the fixed-spot check's T rules).
- **Three ladders.** Besides the two the contract requires (crickets, katydids), the plan added a third for the leaves, under contract item 6's rule that the ear picks the final values. Each group offered A (the doc recipe), B and C; every candidate passed screening. The user picked A in all three.
- **Balance by rule T, then the ear.** Layer gains move by `10^((measured − target)/20)`, three significant digits, at most three steps, each to within 0.2 LU, measured on seed 1 (crickets alone as the reference, 10–120 s). The rustle needed two steps, because `Envelope.expTo` holds its decay target at the envelope floor, so a grain's energy is not exactly quadratic in its level. Round 2's nudge moved the katydids from 6 to 9 LU and the leaves from 12 to 9 LU under the crickets.
- **The trim on the mean of ten seeds** (amendment A2). The first trim, on seed 1 alone, left the mean of seeds 1 to 10 at −19.560 LUFS (`87a4748`), because seed 1 is one of the quietest seeds, and over 10–120 s seed 10 read −18.94, outside task 08's band. The trim reference is now the mean of seeds 1 to 10 at 48 kHz, defaults, 10–600 s, target −20.00 ± 0.10; the layer balances stay on seed 1.
- **Identity before trim.** The lock rendered the accepted hashes before any trim (0 steps were needed), then removed the levers left at neutral values (the chirp level ramp, the carrier droop, the katydid duty) with the hashes unchanged. The code that ships is the sound that was heard.
- **`bandNoiseNorm` is exact** (task 04's escalation, an in-scope amendment). The gain that brings table noise through the band-pass to RMS 1 is `1 / (0.25·√(α/(1 + α)))` with `α = sin(2π·hz/rate)/(2q)`; the planned analytic form overstated it by 0.94 to 1.60 dB at the katydid bands. Signature and purpose unchanged.
- **The chorus state is unboxed** (task 08's escalation, an in-scope amendment). `List<double>` boxed a double on every per-block write, and the soak saw 985 / 1072 steady-phase GC lines at 44.1 / 48 kHz; `Float64List` makes it 0, with byte-identical output (`2b64a70`).
- **The campaign on the I2505** (an in-scope amendment, the user's choice). The I2219 was not available; the contract says "the vivo", and every limit stayed the same.
- **`cpu-p9` waived on its measurement** (amendment A3, the user). The report and verdict passed; only the post-run unlock step failed, on the PIN keyguard.
- **No sleep-timer capsule.** Parent shared decision 10 (added 2026-12-17) runs the app-machinery capsules only when the app diff touches playback, service, timer or settings code, and Forest's contract acceptance 7 was amended to match. Forest's app diff is one line in `soundscape_names.dart`, so `timer-screen-off` was not run. The settings-restart capsule moves the Waterfall's slider, as in the Stream campaign; Forest's stored settings are proved on the host (task 10).
- **Warmth on crickets only.** The doc maps Warmth to the chirp rate; the katydids keep their burst timing, which a test pins sample for sample.

## Rejected alternatives

- Per-pulse `VoicePool` grains for the insects: the pool's attack and exponential decay cannot make a raised-cosine pulse train, a grain can be stolen, and a fresh grain per pulse does not keep a fixed place, pitch and noise reader.
- Reverb or a distance stage: not in the doc's Forest recipe; distance acts through `spotGain`, and space for the crickets would be a contract decision.
- A Distance param: the doc lists Insects, Warmth and Wind only.
- Frogs: the user parked them for this unit (2026-12-17), a high risk of sounding fake.
- Texture gates (`gap`, `crack_s`) for Forest: they are meaningless for pulsed insects. At the lock Forest's seed 1 reads `gap=0.184` and `crack_s=14.58` (`2624f6a/lock/p8.txt`), which only counts the chirps.
- The candidates not picked: crickets B and C (25 % and 50 % noise, a 6 dB rise through the chirp, a 2 % pitch fall in each pulse), katydids B and C (pulses 60 % and 35 % of their cycle), leaves B and C (centres 1.2 to 3.6 kHz at Q 0.7, 0.7 to 2.1 kHz at Q 1.0). All passed screening; the user heard A as the most like crickets at night, an insect's buzz, and wind in leaves.
- The trim on seed 1 alone: superseded by A2 (above).
- The click limit on the full mix, and the negative's click through Wind 0.5 (above).
- Fallback F1 (local copies of `sine01` and the walk): not needed, the shared edits kept every baseline.

## Traps

- **The click metric cannot judge pulses.** `maxJumpZ` scores an insect pulse after silence at 24 to 42; judged on the full mix the click assertions read 12.55 to 17.44 (comment in `forest_checks_test.dart`). Judge the bed alone and the grains relatively.
- **The click negative needs a gap.** With dense chirps the click lands on a pulse and the ratio falls under 2 (0.66 at 44.1 kHz through Wind 0.5). Host it on the fewest, slowest insects.
- **A param set before the first block still glides** from its default through the 200 ms `Smoother`: about 0.5 s to cross the Insects steps and about 2 s to reach exactly 0. Tests that assert a settled state skip the first 4 s.
- **Seed 1 is one of the quietest seeds.** A trim set on seed 1 alone left the ten-seed mean at −19.560 LUFS. Trim on the mean of seeds 1 to 10.
- **Seed levels over 120 s measure the hushes.** In the planning probe for A2 (a scratch copy of `b3f6855`, trim 1.10) seeds 1 to 10 spread 1.51 LU over 10–120 s (−20.45 to −18.94), against 0.93 over 10–600 s, because the first hush falls at 12 to 30 s in every render. Read seed levels over 10–600 s.
- **`List<double>` boxes on write.** A per-block write into a `List<double>` boxes a double; the soak's GC count shows it. Use `Float64List` for per-individual state.
- **The analytic band-pass noise gain is off** by 0.94 to 1.60 dB at the katydid bands; use the exact one.
- **The rustle is not quadratic in its gain** (the envelope floor), so rule T may need a second step; and the rustle-under-leaves reading moved from 8.085 to 8.189 LU when the trim went from 1.05 to 1.1, which the task 12 receipt puts down to the master limiter [inference in that receipt].
- **The I2505's PIN keyguard breaks the device scripts' post-run unlock step.** `screen_off_run.sh` prints its `PASS` and then exits 1 at "unlock the phone"; read the report and verdict, not only the exit code. The keyguard also locks the screen after an install: the first layout dump captured the keyguard, not the app.
- **Wireless adb serials are not the hardware serial.** The I2505 shows as the mDNS name `adb-10DG1E044B000B4-t0c6h3._adb-tls-connect._tcp` or as `192.168.18.149:43533` after `adb connect`; its `ro.serialno` is `10DG1E044B000B4`. At the start of round 2 the mDNS name was not listed by `adb devices`, and `adb connect` to the address from `adb mdns services` reached the same phone. Set `FIATSONUS_SERIAL` to the name `adb devices` prints.
- **`pid … wrote nothing to logcat; restarting`** appears up to twice in the layout-dump and switch-playing consoles on the I2505; the scripts recover by themselves.
- **`CPU MISS … limit_pct=5.00` is not a failure**, and the leftover-notification race fires more often on the I2505 (`repaired=14`, zero leftovers).

## Open

- The picker does not scroll to a selected chip that is off screen. On the I2505 (1080 px wide) the Forest chip ends at x = 989 and needs no scroll.
- The settings-restart capsule exercises the Waterfall's slider; Forest's settings are covered on the host (task 10) and appear at their defaults in the capsule's loaded line.
- The sleep-timer run with the screen off was not run for Forest (parent shared decision 10).
- `cpu-p9` passed on its measurement with a waived script exit; no clean `exit=0` run exists on the I2505.
- The I2505 numbers do not compare directly with the I2219 numbers of earlier units; Forest was not measured on the I2219.
- No stage-1 battery session was run (the proxy passed at 10.47).
- The sign-off is one chat answer, "all good", for all four questions, and round 2 run 0's form had expected answers prefilled; run `round2n1` and the sign-off were asked open.
- The notification-stop capsule does not show which soundscape was playing; switch-playing shows the Forest title.
- At Wind 0.5 or less, including the default 0.3, the rustle never sounds; only the ear judged Wind 1 (round 2, question 6).
- The listening set's generic "Also note" list repeats "No audible repeat in the long file", which Forest's third sign-off line already asks.
