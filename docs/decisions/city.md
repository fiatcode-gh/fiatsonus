# city (unit 7): decisions

## Summary

Unit 7 of fiatsonus adds the fifth soundscape, City, a distant city at night: a low traffic rumble (low-passed brown noise whose cutoff and level wander slowly, the "traffic waves"), a quiet city hum (band-passed pink noise that swells and fades by 30 %), and now and then a car, a motorbike or a bus or truck passing on one of two or three fixed roads. A pass-by is tire noise plus an engine of two or three detuned sawtooth tones under a low-pass, with a bell envelope, a pan sweep along its road and a pitch fall through its midpoint. The whole mix goes through one low-pass and the reverb, both set by Distance. Its params are Traffic, Distance and Time of night (defaults 0.4, 0.6, 0.5). There are no horns and no air-brake hiss: the user parked Horns before the unit began, and the hiss was built, heard and dropped during it (both are parked notes in the design doc).

The user picked the sound by ear on the speaker of the vivo I2219: the oscillator engine (E=A), the doc's broad tire band (T=A, no preference heard between A and B) and the hum that swells by 30 % (H=B); round 2 accepted the combination with no nudge (`.flow/evidence/27bb4b4/ab/round1/answers.txt`, `round2/answers.txt`). The user signed City off on the release build on 2026-12-18 (`.flow/evidence/63fedc0/listening/answers.txt`, `DECISION: SIGNED`).

The work is on `feat/city` after `ba1d03a` (`git log --oneline ba1d03a..`), the accepted head `63fedc0`. The app's only change is the name entry `'city': 'City'` in `soundscape_names.dart`; the picker, sliders, reset and settings follow the engine's registry. The device scripts learned to swipe the picker row to reach a chip that is off screen. No new dependency, permission or network use.

The output of Waterfall, Ocean, Stream and Forest did not change: `DIGEST MATCH cases=28`, `OCEAN MATCH lines=12`, `STREAM MATCH lines=12` and `FOREST MATCH lines=12` against the `ba1d03a` baselines (`.flow/evidence/ba1d03a/baseline/`) after every task that changed the engine's `lib/`, at the lock and at `63fedc0`.

## Measured on the phone

The ear rounds, the hiss check and the acceptance campaign ran on the vivo I2219 (hardware serial `10DF1Q03JJ000HK`, on a USB cable, no screen lock) on 2026-12-18. The contract first named the vivo I2505, which became unreachable; the user chose the I2219 and the contract was amended (acceptance 7). Forest's phone numbers in `forest.md` come from the I2505 and do not compare directly with these. Release build `63fedc0`. The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it, and `63fedc0/campaign.txt` lists every verdict.

| Capsule | Head | Result | Key numbers | File |
|---|---|---|---|---|
| `release-build` | `63fedc0` | PASS | APK sha256 `11e5fedeea588b60a4cfa5c10cf833640ca61d02b11e94344e03adbc8983d15f`, 54071663 bytes; `device_apk_sha256` read back from the phone is the same; the app diff is one line, `apps/fiatsonus/lib/src/playback/soundscape_names.dart`, so `APP MACHINERY: NO` | `63fedc0/release-build/sha256.txt`, `size.txt`, `install.txt`, `app-diff.txt`, `verdict.txt` |
| `layout-dump` | `63fedc0` | PASS | before the swipe the City chip was clipped at the row's end, `soundscape-city` bounds `[1011,369][1036,501]` (25 px), on a 1080 × 2408 px screen; the script printed `end 435`, swiped the picker toward its end and tapped `soundscape-city` at 955,435; after it `[875,369][1036,501]`, 161 px, with Traffic, Distance, Time of night, Reset and Play present; tapping `soundscape-waterfall` at 101,435 needed no swipe, Waterfall `[44,369][159,501]`, 115 px, and no Traffic slider | `63fedc0/layout-dump/verdict.txt`, `chips-before.txt`, `console.txt`, `before.xml`, `after.xml`, `back.xml`, `city.png` |
| `switch-playing` | `63fedc0` | PASS | `FSWITCH from=waterfall to=city phase=playing`, `FSWITCH from=city to=waterfall phase=playing`; notification titles `City`, then `Waterfall`, both `FOREGROUND_SERVICE`; `RESULT switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=0`; `FLEAD sink=soloud ref_us=128000 jitter_us=0 underruns=0 starved_us=0`; nothing left after Stop | `63fedc0/switch-playing/console.txt`, `switch_city.txt`, `switch_waterfall.txt`, `notification_city.txt`, `notification_waterfall.txt`, `flead.txt`, `notification_after_stop.txt` (empty) |
| `cpu-p9` | `63fedc0` | PASS | `render_ratio_pct=10.05` against the 20.0 limit; `wall_s=602.680`, `audio_s=599.040`, `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `foreground=true`, `process_cpu_pct=12.45`, `max_render_us=13310`, `render_ratio_at_max_freq_pct=3.91`, `engine_rate=48000`, `device_rate=48000`, then `PASS`; the APK on the phone had the release hash; Stop left `service and notification gone; wake lock released` | `63fedc0/cpu-p9/report.txt`, `console.txt`, `schedule.txt`, `verdict.txt` |
| `notification-stop`, `stop-loop`, `settings-restart`, `timer-screen-off` | — | SKIPPED | not required: PLAN locked decision 18 and contract acceptance 7 run the app-machinery capsules only when the app diff touches playback, service, timer or settings code, and City's app diff is the one name line (`APP MACHINERY: NO`) | `63fedc0/campaign-skipped.txt`, `campaign.txt`, `release-build/app-diff.txt` |
| `listening` | `63fedc0` | SIGNED | the 600 s file `11-defaults-long.wav` (115200044 bytes) pushed to `/sdcard/Music/fiatsonus-city-signoff/`; City at defaults in the app; set at seed 1, 48 kHz: `01-defaults.wav` 60 s, −20.7 LUFS, peak −3.7 dBFS; `11-defaults-long.wav` 600 s, −19.9 LUFS, peak −2.7 dBFS | `63fedc0/listening/answers.txt`, `questions.txt`, `push.txt`, `set/README.txt`, `set.sha256` |

- `render_ratio_pct` 10.05 is under 20.0 with zero underruns, so the stage-1 battery session (plan task 16) did not run.
- The `CPU MISS render_ratio_pct=10.05 limit_pct=5.00` line in `report.txt` is the battery script's old absolute limit, a diagnostic since unit 2c.
- No `UNLOCK THE PHONE NOW` appeared: the I2219 has no screen lock, so `wake_unlock`'s bounded wait returned at once.

The ear rounds (H = `27bb4b4`; files seed 1, 48 kHz, 16-bit, the full mix, every file normalised on its own to −20 LUFS, none peak-limited; phone speaker, headphones for the rumble). The questions were asked in a simplified form at the user's request: one pick per group, open, nothing preselected.

| Round | Result | Key numbers | File |
|---|---|---|---|
| 1 | `PICK E=A T=A H=B` | 11 files of 45 s pushed to `/sdcard/Music/fiatsonus-city-r1/` on the I2219, each pushed hash `MATCH`; LUFS −20.081 to −19.964; tires C (Q 2.5 to 4.0) failed screening (pass-by 19 on road 1, seed 1, 44.1 kHz, loudest in its 6th eighth, 75.6 dB against 75.4 dB in the 4th), so it was not offered; every other candidate passed. Answers: engine "A", no engine ticked as a synth, hum tone or drone; tires "sounds almost the same on phone speakers, like cars passing when I'm at home by the road", so no preference was heard and Main kept A, the doc recipe; background "B"; anything wrong: empty | `27bb4b4/ab/round1/answers.txt`, `questions.txt`, `files.txt`, `push-i2219.txt`; `27bb4b4/ab/candidates/t-c.txt` |
| 2, run 0 | `ACCEPT` | the combined pick; hum 4.007, rumble 9.923, engines 9.911 LU under the tires; 7 files in `/sdcard/Music/fiatsonus-city-r2/` (five of 45 s, Traffic 0 and Traffic 1 at 60 s); answers: Q1a "a night city ambience with vehicles passing the road", Q1b no, Q2a yes, Q2b yes, Q3 no, Q4 "rumble fine; hum fine; engines fine", Q7 neither, Q8 "did not hear one" (the air-brake hiss), Q9 yes. Q5 ("quiet street background noise is too loud I think") and Q6a (the closest setting does not sound distant) were withdrawn by the user in a follow-up ("I made a mistake on those questions, all good"). Accepted 45 s renders sha256 `2c3369d92424ebc7bf7407d184410adcd76625ac2b107e25f24d584981f9134d` (48 kHz) and `b6b1219eb86b71b193708cf965c30c3b38cf125cfcc1fc25d8696fb11cbdf80f` (44.1 kHz) | `27bb4b4/ab/round2/answers.txt`, `questions.txt`, `candidate.txt`, `files.txt`, `accepted.txt` |
| hiss check (CPH) | `REJECT hiss (drop the layer)` | one 45 s file, seed 3, Traffic 1, Time of night 0, at −19.993 LUFS, four hisses 11.15 to 14.25 LU under the rest in their own half seconds; Q1 "4", Q2 "about right", Q3 "hitting a thin trash can with a wood stick firmly", Q4 "drop it" | `27bb4b4/ab/hiss/answers.txt`, `questions.txt`, `files.txt`, `push.txt` |

The lock (`3a1b472`) applied `round2/candidate.patch` and rendered both accepted hashes before any trim (`MATCH`); removing the unused noise engine (`a514607`) kept both (`LOCKED MATCH`, `27bb4b4/lock/identity.txt`). The hiss's removal (`5804261`) and the re-lock kept them again (`MATCH ROUND2`, `27bb4b4/unhiss/identity.txt`, `27bb4b4/relock/identity.txt`).

The sign-off (CP3, release `63fedc0`, `63fedc0/listening/questions.txt`) was asked open in a short form, the user's request, with nothing preselected; Q4 named the Traffic 0 and Distance 0 ends explicitly. The answers, verbatim:

- Q1a (what it sounds like at defaults): "just like how we want it to be, a city ambience with passing cars".
- Q1b (a city at night, not a synth): "yes".
- Q2 (a car with approach, peak, fade and pitch drop): "yes".
- Q3 (two pass-bys the same, or the file a loop): "yes" in the first form; Main's follow-up form clarified it: "No, it was fine (I meant 'yes, it's good')".
- Q4 (anything wrong at any slider end, or a click): "yes" in the first form; clarified the same way: "No, it was fine (I meant 'yes, it's good')".
- Q5 (the label "Time of night" on one line): not asked; the campaign's screenshot `layout-dump/city.png` shows it on one line.

`DECISION: SIGNED`.

## Host numbers

From the evidence files named, relative to `.flow/evidence/`. Seed 1, defaults, 48 kHz unless stated. `63fedc0/records/pass-by-printout.txt` is `dart test -r expanded test/checks/city_pass_by_test.dart` at `63fedc0` (19 tests passed).

- **Level, the mean of seeds 1 to 10** (`renderMaster`, 600 s, `lufs(10, 600)`, `outputTrim` 1.84; `27bb4b4/relock/trim.txt`, at `5804261`):
  - 48 kHz: −19.893 −20.347 −20.249 −20.056 −19.721 −20.089 −20.193 −19.970 −20.083 −19.679, mean −20.028.
  - 44.1 kHz: −19.839 −20.314 −20.183 −19.991 −19.706 −20.042 −20.156 −19.881 −20.021 −19.705, mean −19.984.
  - Within −20.00 ± 0.10, so the re-lock's trim took 0 steps, as the lock's had (`27bb4b4/lock/trim.txt`, the same values except seed 2 at 44.1 kHz, −20.313). Every seed lies inside the −21..−19 band.
- **Balance**, LU under the tires alone (seed 1, 10–600 s; `27bb4b4/ab/round2/candidate.txt`): hum 4.007 (target 4), rumble 9.923 (10), engines 9.911 (10). After the hiss's removal the test prints hum 4.01, rumble 9.92, engines 9.91 (`27bb4b4/unhiss/city.txt`). Gains: Rumble 0.0714, Hum 0.176, Engine 0.0883, Tire 1.0 (not tuned), Output trim 1.84.
- **S4 floor**, LU under the full mix (limit 22; `27bb4b4/unhiss/city.txt`): rumble 11.87, 14.65, 12.56, 11.74, 15.66; hum 5.95, 2.72, 6.16, 7.76, 1.23; pass-bys 1.60, 3.61, 1.47, 1.08, 6.54, at defaults, Traffic 0, Distance 0, Time of night 0 and Traffic 0 with Time of night 1. Traffic 0 starts 19 pass-bys in 600 s (9 at Time of night 1; `27bb4b4/ab/round2/candidate.txt`).
- **`phone_lufs` at defaults** (`tool/metrics.dart`; City `--secs 604`, 10–600 s, the mean of seeds 1 to 10; the others with the default 10–70 s; `27bb4b4/relock/p8.txt`): waterfall −21.70, Ocean −20.41, Stream −20.16, Forest −20.79, City −21.861 (seeds from −22.26 to −21.39). Spread −20.16 − (−21.861) = 1.701 LU (limit 2.0, PASS). The balance test prints the same as `city -21.86; spread 1.71` from unrounded values (`27bb4b4/relock/gates.txt`).
- **Bench** (`build/bench --min-factor 150`, AOT, the median of five runs' medians): at the base `ba1d03a` waterfall 168.3×, Ocean 310.6×, Stream 287.4×, Forest 513.9× (`ba1d03a/baseline/bench.txt`); at the lock (`a514607`) City 463.5× (`27bb4b4/lock/bench.txt`); at the re-lock (`5804261`) waterfall 168.6×, Ocean 310.8×, Stream 287.3×, Forest 518.1×, City 467.0×, every run `PASS min-factor=150.0` (`27bb4b4/relock/bench.txt`).
- **Vehicles at once:** the busiest corner (Traffic 1, Time of night 0, 600 s) starts 442 pass-bys, drops none, and has at most 10 vehicles at once at 44.1 kHz and 9 at 48 kHz, of 16 slots (`BUSY` lines, `27bb4b4/unhiss/city.txt`). At defaults the soak's largest count is 3 at both rates (`maxVoices`, `27bb4b4/relock/gates.txt`).
- **Soak** (8 simulated hours per rate, groups of six 10-minute windows; `27bb4b4/relock/gates.txt`, at `5804261`): PASS; `faultBlocks` 0, `GC lines: steady 0` at both rates; group loudness at 44.1 kHz −19.93 −19.92 −19.88 −20.05 −20.06 −20.03 −19.97 −20.03, at 48 kHz −19.99 −19.97 −19.93 −20.10 −20.10 −20.08 −20.02 −20.09 LUFS; peak 24506 (44.1 kHz) and 24675 (48 kHz). The lock's soak printed the same groups (`27bb4b4/lock/gates.txt`). Fallback F3 was not needed.
- **Fixed-road check** (`63fedc0/records/pass-by-printout.txt`; tire-only road solos at Traffic 0 and Distance 0, 1810 s; balance is the road's median against the balance the recipe predicts; drift the largest distance of a pass-by's balance from that median; span the median left-right sweep; pitch the median early/late ratio):

  | Seed, rate | Road | Place | Count | Balance | Drift | Span | Pitch | Peak |
  |---|---|---|---|---|---|---|---|---|
  | 1, 44.1 kHz | 0 | 31.8 m, −1.5° | 19 | −0.0185 vs −0.0200 | 0.0228 | 1.831 | 1.0364 (100 % above 1) | 77.54 dB |
  | 1, 44.1 kHz | 1 | 54.1 m, 14.5° | 20 | 0.2316 vs 0.2531 | 0.0250 | 1.682 | 1.0346 (100 %) | 75.21 dB |
  | 1, 44.1 kHz | 2 | 104.2 m, −21.4° | 20 | −0.4158 vs −0.4414 | 0.0122 | 1.227 | 1.0311 (100 %) | 72.32 dB |
  | 1, 48 kHz | 0 | 31.8 m, −1.5° | 19 | −0.0213 vs −0.0200 | 0.0213 | 1.837 | 1.0250 (89 %) | 77.43 dB |
  | 1, 48 kHz | 1 | 54.1 m, 14.5° | 20 | 0.2395 vs 0.2531 | 0.0295 | 1.683 | 1.0380 (90 %) | 75.00 dB |
  | 1, 48 kHz | 2 | 104.2 m, −21.4° | 20 | −0.4118 vs −0.4414 | 0.0164 | 1.236 | 1.0283 (85 %) | 72.23 dB |
  | 9, 44.1 kHz | 0 | 31.9 m, 26.4° | 30 | 0.3005 vs 0.3528 | 0.0244 | 1.706 | 1.0324 (93 %) | 77.55 dB |
  | 9, 44.1 kHz | 1 | 112.1 m, 3.5° | 28 | 0.0692 vs 0.0767 | 0.0212 | 1.389 | 1.0268 (96 %) | 71.65 dB |
  | 9, 48 kHz | 0 | 31.9 m, 26.4° | 30 | 0.3108 vs 0.3528 | 0.0381 | 1.702 | 1.0391 (100 %) | 77.45 dB |
  | 9, 48 kHz | 1 | 112.1 m, 3.5° | 28 | 0.0765 vs 0.0767 | 0.0285 | 1.379 | 1.0385 (96 %) | 71.59 dB |

  The permanent negatives fail as they must (seed 1, 48 kHz): a road judged at another road's place misses A2 by 0.259 to 0.681; every pass-by reversed in time gives median ratios 0.9634 to 0.9756 with 10 to 15 % above 1; 19 windows of the bed fail E2; every road summed to mono has span 0.000; the nearest and farthest gains swapped give "roads 0 and 1 differ by 2.4 dB, gains give −3.4 dB".
- **Clicks** (`maxJumpZ`, limit 12, the full mix; `27bb4b4/unhiss/city.txt`): at 44.1 / 48 kHz static 5.06 / 5.47, sweeps 4.61 to 4.87 / 4.65 to 4.83, toggle 4.50 / 4.70, edges 4.98 / 5.24; the busy corner 5.40 / 5.35. The largest is 5.47 (static, 48 kHz).
- **Edge band:** the edge and corner renders measure −26.03 (48 kHz, Traffic 0, Distance 1, Time of night 1) to −13.85 (44.1 kHz, Traffic 1, Distance 0, Time of night 0) LUFS (`27bb4b4/unhiss/city.txt`).
- **Traffic ends** (seed 1, 600 s, 10–600 s, at `27bb4b4` with the round-2 patch, the hiss still in at its first, inaudible level; `27bb4b4/ab/round2/candidate.txt`): defaults −19.893 LUFS (58 pass-bys), Traffic 1 −14.559 (293), Traffic 0 −23.132 (19).
- **Byte baselines** (`.flow/evidence/ba1d03a/baseline/verify.sh`): `DIGEST MATCH cases=28`, `OCEAN MATCH lines=12`, `STREAM MATCH lines=12`, `FOREST MATCH lines=12` at the lock (`27bb4b4/lock/gates.txt`), after the hiss's removal (`27bb4b4/unhiss/city.txt`) and at `63fedc0` (`27bb4b4/relock/gates.txt`).
- **Gates at `63fedc0`** (`27bb4b4/relock/gates.txt`): `dart format` 0 changed, `dart analyze` no issues, `dart test -x soak` +1244 passed.

## History

- Task 01 captured the base at `ba1d03a`: the waterfall's 28 digests, Ocean's, Stream's and Forest's 12 render hashes each, and the bench medians (`.flow/evidence/ba1d03a/baseline/`).
- `a266524`: the recipe, its pure functions and the fixed roads. `fc12e29`: the pass-by voice. `2ab0fea`: the soundscape, the registry entry and the app name (with the air-brake hiss).
- `58b38a6`: the layer gains by rule T and an interim trim on the ten-seed mean.
- `4a3b98e`, `77e364b`: the automatic checks and soak, and the fixed-road check. `61bf570`, `27bb4b4`: the app tests and the device scripts' picker swipe and unlock wait.
- Ear round 1 and round 2 on the I2219 at `27bb4b4`; no commit.
- `3a1b472`: the lock (picks, gains, trim 1.84, identity MATCH); `a514607`: the unused noise engine removed (identity MATCH).
- `7f06f15`, `1d5d80c`: the design doc as built with Horns parked, and the sign-off questions in the listening set.
- The host gate and the acceptance review at `1d5d80c` returned CHANGES. Amendment A1 answered it: `1708af5`, `b95a7d5`, `6fae473`, `b903c58` (the review's F2 to F5 and M1) and `97b9923` (the hiss made audible, review F1).
- The hiss check (CPH) on the I2219 at `97b9923`; no commit. The user dropped the hiss, and amendment A2 with a contract amendment followed.
- `5804261`: the hiss removed. `63fedc0`: the re-lock's numbers in the design doc. The host gate, a scoped closure review and `flow_gate accept` at `63fedc0`.
- Task 13 built the release APK at `63fedc0`; tasks 14 and 15 ran the campaign and the sign-off on the I2219.

## Decisions and why

- **One timeline, 16 slots, a road bag.** Every pass-by of every road and type comes from one event scheduler and takes the lowest free of 16 fixed vehicle slots; its road comes from a shuffled bag that holds every road twice. Every event draws all its values in one fixed order whether or not it is heard, and slot activity does not depend on what sounds, so layer solos sum to the mix and a road solo plays the same pass-bys the mix plays. A slot per vehicle keeps each pass-by whole: nothing is stolen mid-way.
- **No shared primitive changed.** The saw oscillators are inline in `CityVehicle`, and City uses no `VoicePool` since the hiss went. The four older soundscapes cannot move, and the baselines prove it.
- **The params stay the doc's**, with nothing added and no Horns. The contract readings:
  - Distance's slider position 0.6 is doc distance 0.72 (`d = 0.3 + 0.7 × slider`; the user, 2026-12-17). The doc's low-pass and reverb send are functions of `d`, so the closest setting is a 2.0 kHz low-pass, not 3 kHz, and still distant. Distance changes no level.
  - Traffic's mean gap of 30 s to 2 s holds at the default Time of night 0.5. Time of night scales the rate by 1.5 to 0.5, so the gap is shorter in the early evening and longer late at night.
- **S4 counts the pass-bys as one layer.** Rumble, hum and the pass-bys (tires and engines together) are each within 22 LU of the mix at five settings; no City layer is silent at any setting, so none is exempt.
- **City's P8 value is its ten-seed mean over 10–600 s.** A 60 s window of an event-driven scene measures how many pass-bys happened to land in it; the other four keep their recorded 10–70 s values.
- **The soak is judged in groups of six windows.** Every 10-minute window is metered whole and the power mean of each hour is compared, because single windows are too uneven to compare with the next (Ocean's shape).
- **Every City loudness is measured over 10–600 s**, and the trim is set on the mean of seeds 1 to 10, because seeds and short windows differ by where the pass-bys fall.
- **Road geometry.** A road's angle is the bearing of its nearest point, within ±30°, and its pan is `0.9 × sin(angle + direction × atan(u × 120 m / distance))`, so pan stays within ±0.9 and no pass-by sits fully in one ear. Roads never share a distance band, and the road norm keeps seeds equally loud.
- **The fixed-road check measures the tire layer.** The oscillator engine through the reverb moves a pass-by's balance, and every engine candidate keeps the tires, so tire-only road solos at Traffic 0 and Distance 0 judge the placement; the engine's envelope, pan and pitch fall are pinned by the vehicle's own tests on engine-only renders.
- **No click split.** The absolute limit 12 judges the full mix; a pass-by starts and ends on a zero of its bell, and the largest score measured is 5.47.
- **The doc's Acceptance lines took the contract's wording**, so the design doc, the listening set and the sign-off ask the same three lines.
- **Three ladders.** Besides the engine group the contract requires (with the doc's noise engine as candidate C), the plan added a tire ladder (narrower bands make the pitch fall easier to hear) and a hum ladder (a steady hum against one that swells), under contract item 6's rule that the ear picks the final values. The user picked E=A, T=A (no preference heard, so the doc recipe stayed) and H=B.
- **Balance by rule T, then the ear.** Gains move by `10^((measured − target)/20)`, three significant digits, within 0.2 LU, against the tires alone on seed 1. Round 2 accepted the targets 4, 10 and 10 LU with no nudge.
- **Identity before trim.** The lock rendered the accepted hashes before any trim (0 steps were needed), then removed the brown-noise engine the picks left unused, with the hashes unchanged; its value draw stays in the draw order so the timeline does not move.
- **The phone.** The contract first named the vivo I2505. The ear rounds, the hiss check and the campaign ran on the vivo I2219 (the user, 2026-12-18; contract amended), on a cable and with no screen lock, so there was no unlock timing and nobody touched the phone during the screen-off run.
- **The app-machinery capsules were skipped** by locked decision 18 (contract acceptance 7): City's app diff is one name line.

The acceptance review of `ba1d03a..1d5d80c` (amendment A1) and what answered each finding:

- F1, a listed layer nobody could hear (the air-brake hiss): first made audible (`97b9923`), then dropped by ear and removed (`5804261`, amendment A2). The story is below.
- F2, the sign-off line "A single car pass-by…" cited `02-traffic-0.wav`, which at seed 1 starts no car: it now cites `01-defaults.wav, 11-defaults-long.wav`, and a test renders every cited file and expects a car that can finish before the fade-out (`1708af5`).
- F3, City comments that contradicted the code: reworded (`b95a7d5`).
- F4, a hum test with a dead `humWalkDepth == 0` branch: it tests the swell instead (`6fae473`).
- F5, `eventMinSeconds` held the larger gap: the constants are now `eventGapAtTraffic0Seconds` and `eventGapAtTraffic1Seconds` (`b95a7d5`).
- M1, `ui_tap.sh` dumped five times for every label: three times for a label outside the picker, five only for a `soundscape-*` chip (`b903c58`).
- M2, parked: the barrel exports `CityVehicle`, `CityRoads` and `CityRecipe`. The approved plan asked for these exports, so it is a plan choice, not a build defect; only the pass-by check and its support file read them and the app reads none. Narrowing the engine's public surface changes no behaviour and is an API choice for all five soundscapes, better made once than inside a correction batch after the lock.
- M3, parked: the variety check V has no permanent negative. The plan never required one; V runs on real renders of every checked seed, and a negative needs a test-only soundscape that repeats a pass-by, a new test seam of its own. The contract's variety line was judged by ear at the sign-off.

The air-brake hiss, in order (amendments A1 and A2):

1. **Built at task 04** (`2ab0fea`) as an optional burst on half of the buses: white noise through a 2,000 Hz high-pass, 0.5 to 1.5 s, at `hissGain` 0.5 inside the voice level. It sat 28.20 LU under the tires at Traffic 1 in its own half-second windows (`27bb4b4/hiss-tune/run0.txt`, step 1). Round 2 did not hear it: Q8 "did not hear one (note: "or I just don't know which")" (`27bb4b4/ab/round2/answers.txt`).
2. **Found inaudible** by the acceptance review (review F1), and the user asked for it to be made audible.
3. **Made audible at task 12c** (`97b9923`). `VoicePool` clamps a voice's level at 4.0, and the gain the target needed would have reached that clamp, so the gain moved from the voice level to the hiss pool's bus. Measured after the move at 0.5: 28.45 LU under the tires; under the mix 29.03, 22.58, 31.32 and 33.80 LU at Traffic 1, plus Distance 0, Time of night 0 and Distance 1 (the 22 LU floor failed at all four). Rule T, one step: 0.5 to 3.73, then 10.99 LU under the tires (target 11 ± 1); under the mix 11.75, 6.07, 13.93 and 16.41 LU (floor 22); 5.12 LU under the tires at Traffic 1, Distance 0 (ceiling at least 1). The two round-2 identity renders kept their hashes (`27bb4b4/hiss-tune/run0.txt`).
4. **Heard at CPH** on the vivo I2219's speaker: one 45 s file, seed 3, Traffic 1, Time of night 0, at −20 LUFS. Q1 "4", Q2 "about right", Q3 "hitting a thin trash can with a wood stick firmly", Q4 "drop it"; `DECISION: REJECT hiss (drop the layer)` (`27bb4b4/ab/hiss/answers.txt`). The level was right; the sound was not.
5. **Contract amended**: the hiss became out of scope and parked next to Horns (the user, 2026-12-18), and amendment A2 replaced A1's hiss decisions.
6. **Removed at task 12f** (`5804261`): `CityLayer.hiss`, the hiss pool with its per-slot arrays, the slot's stored audible flag, the `stolenVoices` getter, the ten `hiss*` constants and the hiss tests. The hiss's four value draws per event (three `nextDouble()`, one `nextU32()`) stay in place as unused draws, so no event moves: every pass-by keeps its type, road, slot and values. `activeVoices` now counts the passing vehicles only (the Red test read 4 against 3 vehicles at Traffic 1 before the removal). `STEM`: in all six cases (seed 3, 45 s, Traffic 1, Time of night 0; seed 1, 600 s, Traffic 1; seed 1, 600 s, defaults; each at 48 and 44.1 kHz) the new mix equals the old render of every other layer byte for byte, and before the removal stem and mix differed in every case. `IDENT`: `MATCH ROUND2 48000` and `MATCH ROUND2 44100`. The CPH file's render changed, as it must (`27bb4b4/unhiss/identity.txt`).
7. **Re-locked at task 12g**: `IDENT` MATCH at both rates, the ten-seed means −20.028 / −19.984 LUFS (0 trim steps), P8 spread 1.701 LU, bench City 467.0×, the soak passed (`27bb4b4/relock/`); the design doc's numbers followed in `63fedc0`.
8. **No ear check for the removal** (PLAN locked decision 20): round 2 accepted City on files in which the user heard no hiss, the accepted identity renders keep their bytes, and every other render is the old one without the sound the user asked to remove. The sign-off then heard the release build.
9. **Parked**: the design doc's `## Air-brake hiss (parked)` says what it was, what the user heard and why it is parked; the City section holds no hiss, under a doc test.

## Rejected alternatives

- Horns: parked by the user on 2026-12-17; many listeners do not want horns in a background sound.
- The air-brake hiss: built and then dropped by ear (above). A hiss that reads as air would need its own shape, which is a new design, not a level change.
- A click split as in Ocean, Stream and Forest: not needed; the full mix scores at most 5.47 against the limit 12.
- An event-trace API: not built; the tests read the timeline through solos and road solos and the counters `vehiclesStarted`, `vehiclesDropped` and `activeVehicles`.
- A new oscillator primitive: the saws are inline in `CityVehicle`; no shared primitive changed.
- Picking each event's road at random: with random roads the ten-seed loudness spread was wider than with the shuffled bag (1.05 LU against 0.57 LU in the planning probe, PLAN section 2); the bag gives every road the same number of pass-bys over any `2 × roads` events.
- Trimming on seed 1 alone: seed 1 reads −19.893 LUFS against the ten-seed mean −20.028, and the seeds span −20.347 to −19.679 (`27bb4b4/relock/trim.txt`); the trim reference is the mean, the balances stay on seed 1.
- The candidates not picked: engine B (the same tones 16 LU under the tires) and C (the doc's low-passed brown-noise engine, no tones), both screened and offered, not picked; tires B (Q 1.2 to 2.0) offered, heard as the same as A on the phone speaker, so the doc recipe stayed; tires C (Q 2.5 to 4.0) failed screening (one pass-by peaked in its 6th eighth by 0.2 dB) and was not offered; hum A (steady) and C (± 60 %) offered, not picked. No engine was ticked as a synth or a drone.

## Traps

- **A 60 s window cannot measure City.** How loud a minute is depends on how many pass-bys land in it; measure over 10–600 s and trim on the mean of ten seeds.
- **The oscillator engine through the reverb moves a pass-by's balance**, so the fixed-road check measures the tire layer alone.
- **The picker row must be swiped to reach the fifth chip.** On the I2219 the City chip was 25 px wide at the row's end before the swipe; `ui_tap.sh` swipes the row for a `soundscape-*` chip (`63fedc0/layout-dump/console.txt`).
- **The I2505 became unreachable** before the ear rounds; the user moved the ear rounds, the hiss check and the campaign to the I2219 and the contract was amended.
- **The PIN keyguard** of the I2505 killed Forest's `cpu-p9` run at its post-run unlock step; `wake_unlock` now waits a bounded time (180 s by default) for the unlock. The I2219 has no screen lock, so the wait returns at once.
- **Cable serial and wireless name.** The campaign runs with `FIATSONUS_SERIAL=10DF1Q03JJ000HK` on the cable; an unplugged battery session would use the same phone's wireless adb name (`adb-10DF1Q03JJ000HK-…._adb-tls-connect._tcp`), which is not the hardware serial.
- **A noise burst with a fast attack and a decaying tail read as a struck can, not as air**, once it was loud enough to hear.
- **A level target cannot tell whether a sound is believable.** The hiss met its target and its floor and still sounded wrong; a new event sound goes to the ear before it is tuned to a gate.
- **Removing a layer keeps its random draws.** Dropping the hiss's four draws would have moved every later pass-by; kept as unused draws, the timeline and the accepted renders stayed byte for byte.
- **A 45 s file at Traffic 0 can hold no audible car.** At seed 1 the only car starts at 40.7 s, inside the fade; round 1's hum files used Traffic 0.1, round 2's Traffic files ran 60 s, and the sign-off line cites files that hold a car (review F2).
- **Narrow tire bands can move a pass-by's peak.** Tires C peaked in the 6th eighth on one pass-by by 0.2 dB and failed E1.
- **A pitch test needs a threshold the missing fall fails.** The engine and tire pitch tests use a median early/late ratio above 1.03 on 10 s passes (1.058 to 1.067 with the fall, 0.997 to 1.007 without; in-scope amendment 03).
- **The P8 Red needs a re-trim.** Raising `rumbleGain` four times alone raised the mix and still passed at 1.56; re-trimmed it failed at 3.79 (in-scope amendment 05).
- **Recorded comments go stale.** The edge-level comment's −25.77 was already wrong before the hiss work (−26.03 measured); numbers in comments are refreshed from the tests' own prints.
- **`CPU MISS … limit_pct=5.00` is not a failure.** It is the old absolute CPU limit; the P9 rule is 20 %.

## Open

- The picker does not scroll to a selected chip that is off screen (unit 8). On the I2219 the City chip needs a swipe.
- The barrel's City exports (review M2) and a permanent negative for the variety check (review M3) are open tidy-ups.
- No stage-1 battery session was run (the proxy passed at 10.05).
- The app-machinery capsules did not run for City (locked decision 18).
- The ear rounds and the sign-off were asked in short forms at the user's request; the sign-off's Q3 and Q4 were clarified by a follow-up form, and round 2's Q5 and Q6a were withdrawn by the user.
- Round 1 heard no preference between tires A and B on the phone speaker; A was kept as the doc recipe.
