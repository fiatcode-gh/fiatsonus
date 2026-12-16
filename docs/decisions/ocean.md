# ocean (unit 4): decisions

## Summary

Unit 4 of fiatsonus adds the second soundscape, Ocean, and lets the user switch soundscapes while playing. Ocean is overlapping wave events (build, break, wash, and a thump under big waves) in sets over a low swell, with foam bubbles, pebble drag (Beach), wind (Wind) and a distance stage; its params are Wave size, Wave rhythm, Distance, Beach and Wind. A new engine primitive, `EventScheduler`, times the waves, and `VoicePool` gained a tone source for the bubbles. Choosing another soundscape while playing crossfades through the master (4 s out, 1 s in); playback, the foreground service and a running sleep timer continue, and the notification title follows. The waterfall's output did not change: its 28 render digests match the baseline (`.flow/evidence/e78994a/digests/digests.txt`), and the engine protocol (`start`, `stop`, `param`) and `EngineHost` did not change.

The work is on `feat/ocean` after `e78994a` (`git log --oneline e78994a..`), the last code at `7969e59`; `0ab065a` changes only the design doc and its doc test. No new runtime dependency.

The first listening run failed (foam not bubbles, waves like thunder, wind like static, pebble crackle), so the unit took a sound pass (plan amendment A2): the user picked each layer by ear from loudness-matched A/B renders on the phone speaker, and the second listening run passed.

## Measured on the phone

The acceptance campaign ran on the vivo I2219 (Android 16) on 2026-12-01, release build `0ab065a`. The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it. The listening runs used the phone speaker only.

| Capsule | Head | Result | Key numbers | File |
|---|---|---|---|---|
| `listening` (first run) | `7c37e33` | FAIL | Q1 unpredictable yes; Q2 build, break, wash "yes but it was more like a thunder"; Q3 bubbles not static no; Q4 crossfade yes; notes "that pebbles crackle at the end annoys me, wave breaking like thunder, wind like static" | `7c37e33/listening/answers.txt` |
| `ab` round 1 | `b0df014` | picks | 16 files of 45 s, candidates at −20.0 to −20.3 LUFS, anchors at −20.0 to −23.4 (three of four peak-limited); picked waves B, foam C, pebble B, wind C, no level nudge; the foam anchor `F0-before` was peak-limited by 3.40 dB and accepted as a reference | `b0df014/ab/picks.txt`, `round1/console.txt` |
| `ab` round 2 | `b0df014` | ACCEPT | combined picks, `R2-defaults` −20.2 LUFS; scales swell 1.011, foam 1.044, pebble 1.013, wind 1.316; `ACCEPT round=2 file=R2-defaults.wav` | `b0df014/ab/picks.txt`, `round2/console.txt` |
| `listening` (A2 run) | `0ab065a` | PASS | Q1–Q4 yes; follow-ups no thunder, no static, no harsh crackle at the wash end: yes; set rendered at `7969e59` (`01-defaults.wav` −20.7 LUFS, peak −3.1 dBFS) | `0ab065a/listening/answers.txt`, `7969e59/listening/console.txt` |
| `release-build` | `0ab065a` | PASS | APK sha256 `d37feae99f68b078dd9465df4eef61527f1520bfa6b7998568c35d197da14bf7`, 53596527 bytes | `0ab065a/release-build/sha256.txt`, `size.txt` |
| `cpu-proxy` | `0ab065a` | PASS | waterfall `render_ratio_pct=16.16`, Ocean `13.66`, `ratio=0.845`, `limit=1.50`; Ocean's 10-minute screen-off run: `wall_s=602.890`, `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `foreground=true`, `process_cpu_pct=15.92`, then `service and notification gone; wake lock released` | `0ab065a/cpu-proxy/proxy.txt`, `ocean/report.txt`, `console.txt` |
| `switch-playing` | `0ab065a` | PASS | `FSWITCH from=waterfall to=ocean phase=playing`, `FSWITCH from=ocean to=waterfall phase=playing`; titles `Ocean`, then `Waterfall`, both `FOREGROUND_SERVICE`; `RESULT switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=0`; `FLEAD … underruns=0`; nothing left after Stop | `0ab065a/switch-playing/console.txt`, `switch_ocean.txt`, `switch_waterfall.txt`, `notification_ocean.txt`, `notification_waterfall.txt`, `fstat_end.txt`, `flead.txt`, `notification_after_stop.txt` (empty) |
| `settings-restart` | `0ab065a` | PASS | saved and, after a force stop and relaunch, loaded the same `{"v":1,"soundscape":"waterfall","timerMinutes":30,"params":{"waterfall":{"height":0.9854368932038834,…},"ocean":{"size":0.5,"rhythm":0.5,"distance":0.3,"beach":0.0,"wind":0.2}}}` | `0ab065a/settings-restart/saved_line.txt`, `loaded_line.txt` |
| `notification-stop` | `0ab065a` | PASS | attempt 1 without playback: `the service is not in the foreground`; after `play.sh`: `FSTATE phase=idle`, `service and notification gone; wake lock released` | `0ab065a/notification-stop/console-attempt1-not-playing.txt`, `console.txt`, `notification.txt` (empty) |
| `stop-loop` | `0ab065a` | PASS | `PASS mode=inapp stops=20 leftovers=0 services=0 wake_locks=0 repaired=2` | `0ab065a/stop-loop/summary.txt` |
| `timer-screen-off` | `0ab065a` | PASS | `RESULT timer_s=900 until=15:19 countdown_s=900.003 stop_lag_s=0.000 fade_s=60.543 underruns=0 overlaps=0 faults=0 sessions=1`, `PASS`; `FTIMER arm s=900 until=15:19` | `0ab065a/timer-screen-off/judge.txt`, `arm.txt` |

- Both soundscapes' `report.txt` also print `CPU MISS … limit_pct=5.00`: the battery script's old absolute CPU limit, a diagnostic since unit 2c. Contract item 6 judges only the ratio (0.845 ≤ 1.5), so the battery stage-1 fallback did not run.
- `ratio` is 13.66 / 16.16 (derived, as `cpu_proxy.sh` prints it).
- Host numbers come from the task receipts (summarised in the plan's in-scope amendments): full mix at defaults, seed 1, 10–600 s, −20.11 LUFS at 48 kHz and −19.99 at 44.1 kHz; layers under the waves solo swell 16.02, foam 12.97, pebble 14.98 (Beach 1), wind 17.01 LU; bench medians Ocean 360.0×, waterfall 280.4× (423.0× and 284.8× before the sound pass); the 8-hour soak's hourly loudness within 0.2 LU of the first hour at both rates, at most 36 voices, no steady-phase GC; `DIGEST MATCH cases=28` at every engine task.

## Decisions and why

- **D1 — `EventScheduler` keeps its wait rate-free.** A gap is drawn uniformly in `[min, max)` seconds, lazily at the first `nextStart` after an event, so `setGap` between events shapes only the next gap. The pending wait is unscaled seconds converted with `sampleRate × scale` when used, exactly like `GrainCloud`'s variate: event times do not depend on the sample rate, and a Wave rhythm change rescales the remaining wait at once. No timers, no allocation; not exported from the barrel.
- **D2 — Waves come in sets, and every number lives in `OceanRecipe`.** A separate generator walks normal × 4–8, set × 2–3, calm × 2–3 (counts drawn when each run begins), which is how swell behaves and what keeps the timing from sounding like a metronome. Each consumer has its own `Rng` salt, fixed from the start, so a later layer never reshuffles an earlier sequence. Every wave draws its thump values whether or not it thumps, so the wave sequence never depends on Wave size.
- **D3 — Three wave slots and one shared pool of 61.** The longest wave (12 s) ends before a fourth start (≥ 12.6 s), and a recipe test pins it. Foam and pebble share one `VoicePool(64 − 3)`, so active voices never exceed 64; a recipe test keeps the grains under 0.6 × 61 concurrent voices, so the pool does not steal and `stolenVoices` stays 0.
- **D4 — Ocean gets its own check settings, not looser checks.** Level renders over 600 s and an hourly soak (one minute of Ocean depends on where the waves fall); a timeline-matched baseline for the 20-cycle test (the old baseline compared different soundscape times: −18.43 against −24.61 at 44.1 kHz in task 04); `stressGain` 0.49 to keep the stress render under its 16000 peak. Every waterfall assertion and threshold stayed.
- **A1 — The click limit judges Ocean without its grains.** Foam and pebble are short bursts over a quiet bed; their own onsets scored 25–39 in the full mix and failed 11 tests, while Ocean without them peaked at 5.8, and lowering the grain gains barely moved the score (task 04 blocked receipt). The user chose (2026-12-01) to keep the limit 12 on the grain-free variant and give the grains a relative check: a sweep may score at most 1.25 × the largest of five static renders, with a permanent negative test that a −20 dBFS click at a param change fails it.
- **D5 — Switching crossfades through the master; the engine is unchanged.** `Master.start` and `stop` already continue from a slot's current level, so a switch is `stop(old, 4 s)` then `start(new, 1 s)`. The handler remembers the id it started (`_engineId`) and the ids still fading out (`_leaving`), so every stop reaches what actually plays. The phase rule: playing crossfades and republishes the title; interrupted republishes only; during a stop or timer fade and while idle the choice is only stored (unit 3's rule against auto-play), and Play during a fade fades the old id with the stop fade. 1 s in and 4 s out keep two equal soundscapes within −1.9..+1.2 dB (derived in the plan).
- **D6 — Device scripts select their soundscape.** `select_soundscape <id>` taps the chip unless the stored choice already matches, then resets the sliders; `screen_off_run.sh --scape`, `battery_run.sh [<scape>]`, `switch_run.sh` and `cpu_proxy.sh` build on it, and the waterfall-judging scripts select the waterfall.
- **D7 — Listening on the phone speaker; battery by CPU proxy.** The user judged on the vivo's speaker only. The battery target counts as met when Ocean's `render_ratio_pct` is at most 1.5 × the waterfall's in one session; only otherwise a stage-1 battery session runs.
- **D8 — The records live in the design doc and here.** The Ocean section matches `OceanRecipe` (`ocean_doc_test.dart`); the generic "Done means" template stays a template.
- **A2 — A sound pass driven by the first listening run.** The first run's answers (`7c37e33/listening/answers.txt`) asked for bubbles, not static; waves, not thunder; and no static wind or crackle. Analysis at `7c37e33`: the wash end low-pass at 600–1000 Hz turned the wash into a falling roll, the pink-heavy break kept 64–72 % of its energy below 1 kHz, the noise foam put 56.6 % of its energy above 4 kHz and the wind 81.2 % above 2 kHz (plan D10 probe).
- **D9 — `VoicePool` gained a tone source.** A rising sine through the envelope, no filter, a polynomial sine within 0.0011 of `sin`, the rise stopped at 0.45 × the rate. It shares `spawn`'s claim, stealing and clamps; the noise path is unchanged, which the 28 digests prove. The user relaxed "no primitive change" for this additive source only.
- **D10 — The user picked each layer by ear.** For each layer three candidates (A, B, C) inside fixed ladders beside the recipe heard before as the anchor, 45 s each, every layer's stem scaled to its balance target and every file normalized to −20 LUFS, played on the phone speaker. Round 1 picked waves B, foam C (400–900 Hz, rise 0.15, damping scale 0.7, 0.18 s, 160 per second), pebble B, wind C (500 Hz, Q 1.4); round 2 accepted the combination (`b0df014/ab/picks.txt`). The lock kept the picked values exactly and set the gains from the accepted scales, then measured them through `renderMaster` to the final targets: swell 16, foam 13, pebble 15, wind 17 LU under the waves, each ± 3.
- **The bubble's length cap sets most of its decay.** At the picked values about 95 % of the bubbles (f0 under about 868 Hz) reach the 0.18 s length cap before the decay reaches −80 dB, so the cap sets their decay and the damping mainly sets the pitch rise (A2 closure review). The sound is what the user picked; the "damping of a real bubble" describes the formula, not the heard decay.

## Rejected alternatives

- Switching only while idle (unit 3's rule): with two soundscapes the picker is useful while playing, and the master already crossfades.
- Stopping then starting instead of a crossfade: an audible gap and a level jump.
- 2 s in / 3 s out switch fades: a −5.9 dB dip in the middle (derived; the app's probe found −6.05 dB).
- A delayed stop on a UI timer: a second timer to keep in step; the master's per-slot fade already does it.
- The wave sets inside `EventScheduler`: the primitive stays a generic gap timer for later soundscapes; the sets are Ocean's.
- Four wave slots: three are proven enough (12 s wave, ≥ 12.6 s to a fourth start).
- Separate foam and pebble pools: two budgets to keep under 64 instead of one.
- An Ocean digest set and a stage-bench split: no speed work on Ocean in this unit; the twin-render check proves its determinism.
- Per-window 60 s soak meters for Ocean: one minute depends on where the waves fall; hourly groups of 600 s windows measure its long-term level.
- For the grain clicks: a longer grain attack or a smoother envelope (it changes the sound the grains exist for); relaxed foam and pebble balance targets; lower grain gains (the ratio barely moves, because the jumps are divided by the grains' own level); a higher click limit (it would stop judging the waves and the param ramps).
- For A2: noise-burst foam fizz (heard as radio static on the phone speaker); the design doc's narrow-band noise bubble (needs a filter sweep inside each grain); a third, high-pass filter per wave against the rumble (the two-filter rule); raising only the wash-end low-pass (the break and early wash keep 64–72 % of their energy below 1 kHz); softening only the thump (19 dB under the wave in the break and about 42 dB under above 200 Hz: inaudible on the phone speaker); `math.sin` per sample (cost) and a sine table (memory) for the tone voice; a tooling option in the repository for the A/B renders (dead after the pick; the driver stays in `.flow/evidence/b0df014/ab/tool/`).

## Traps

- **A stored selection changes later device runs.** The scripts select their soundscape (`select_soundscape`), like the stored timer choice they set to Off.
- **Stops target the engine's id, not the selected one.** After a switch during a fade the selected id and the playing id differ; a stop sent to the selected id would leave the old one playing.
- **`maxJumpZ` cannot judge sparse grain textures.** A burst after a quiet stretch is divided by the 8 LSB floor, and turning the grains down does not help.
- **Balance targets are relative to the waves.** A wave change moves every layer's balance (task 13 re-trimmed all four layers after the wave retune).
- **Summed solo stems equal the full mix only while the pool steals no voice.** The A/B files are summed stems; the concurrency invariant and the stolen-voice test keep that true.
- **A/B stem levels are not `renderMaster` levels.** At the lock the scaled gains measured about 0.63 LU loud through the master, so all four were trimmed once and measured again (task 15).
- **Loudness-matched renders can hit the peak cap.** The foam anchor at Distance 0 was peak-limited by 3.40 dB and played about 3.4 dB quieter (`b0df014/ab/picks.txt`).
- **The limiter squeezes the waves.** The gap between waves and swell shrinks as the output trim rises, so a trim change needs the balance re-measured (task 02).
- **A first thump frame is too small to change the float32 bus.** The thump onset test checks no change before the break and a change within 1 ms of it (task 02).
- **Wind 0 is not instant after `prepare`.** The level glides from 0.2 through the 200 ms smoothing, so a few blocks are processed before the layer stops (task 03).
- **`VoicePool` caps a grain's level at 4.** The first pebble gain (10.0) hit it for the loudest grains; the locked 3.94 stays under it (task 03).
- **`setGap` shapes only the next draw.** It must come right after an event and before the next `nextStart`; a call before any draw changes nothing (the no-op `setGap` in `Ocean.prepare` was removed at `7c37e33`).
- **`notification_stop.sh` needs playback already running.** Run `play.sh` first (`0ab065a/notification-stop/console-attempt1-not-playing.txt`).
- **`CPU MISS … limit_pct=5.00` in a screen-off report is not a failure.** It is the old absolute CPU limit; the battery rule is the ratio.
- **The leftover-notification race still happens.** The repair covered it (`repaired=2` of 20 in-app stops), zero leftovers.

## Open

- No test that `_leaving` is empty at idle (first review M-1).
- The `blocksRendered` doc comments (first review M-2).
- The fake engine records commands twice (first review M-4).
- The device scripts do not refuse the Pixel's serial (first review M-5).
- The `washWhiteEnd` test cannot tell it from `whiteMix` while both are 0.5 (A2 closure).
- No test of a noise voice stealing a tone voice or the reverse (A2 closure).
- The doc writes the wash white amount as `0.5 + (0.5 − 0.5)·x` (A2 closure).
- `notification_stop.sh` does not start playback itself.
- The grain sweep check catches a param-change click inside a grain burst only from about −20..−6 dBFS; the grains' own crackle has no absolute limit and is judged by ear.
- A stage-1 battery session for Ocean was not run (the proxy passed).

## Sound pass 2 (ocean-sound, 2026-12-16)

### Summary

Unit 4 of the sound quality pass reworked how an Ocean wave ends and what lies between waves. A wave now draws back: its wash swells once more as a raised cosine late in the wash (the backwash), and the pebble drag moved into that draw-back. The wash tail thins to a hiss, the foam bubbles start with the break, the break and wash churn with fast pink and white roughness walks, an always-on far surf band fills the gaps between waves, and about a third of the waves spill instead of plunging (slower rise, duller break, no thump). Every change sits behind a constant whose neutral value leaves the output byte for byte as it was; the user picked each value by ear on the vivo's speaker and signed the result off there. Params, timing, sets, slots, the voice pool, every engine primitive, the app and the waterfall did not change.

The work is on `feat/ocean-sound` after `d81a9d4` (`git log --oneline d81a9d4..`): structure at neutral values `73a5e6a`, starting values `b39f67f`, the lock `085018b` (the last code), the design doc and listening set `e0527f8`, a test-only cleanup `4c30bc4`, then this record. No new dependency. The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it, and `$T` is the throwaway driver in `d81a9d4/ab/tool/ocean/`.

### Measured

Host, seed 1, defaults unless stated. Before = `d81a9d4` (or `73a5e6a`, its structure at neutral values with byte-identical output); after = the lock `085018b` (`4c30bc4` renders the same: it changes tests only).

| What | Before | After | File |
|---|---|---|---|
| `FMETRIC` 48 kHz | `lufs=-19.59 phone_lufs=-20.72 below500=0.596 above2k=0.128 gap=0.003 crack_s=0.00 pop_s=0.15 crest99=16.6` | `lufs=-19.28 phone_lufs=-20.41 below500=0.592 above2k=0.128 gap=0.003 crack_s=0.00 pop_s=0.15 crest99=14.0` | `73a5e6a/t02/metrics.txt`, `085018b/lock/metrics.txt` |
| `FMETRIC` 44.1 kHz | `lufs=-19.52 phone_lufs=-20.64 below500=0.587 above2k=0.135 gap=0.002 crack_s=0.02 pop_s=0.18 crest99=16.2` | `lufs=-19.21 phone_lufs=-20.31 below500=0.581 above2k=0.134 gap=0.002 crack_s=0.00 pop_s=0.12 crest99=14.1` | same |
| Waves solo, 48 kHz, 10–120 s | −20.52 LUFS (phone −21.60) | −20.22 (phone −21.28) | `4c30bc4/records/before-after.txt`, `085018b/lock/balance.txt` |
| LU under the waves, standard (phone-weighted) | swell 16.017 (28.162), foam 12.971 (12.196), wind 17.015 (16.276), pebble at Beach 1 14.984 (13.935); no far surf | swell 15.844 (28.013), foam 12.978 (12.221), wind 16.842 (16.127), pebble 15.001 (13.976), far surf 18.033 (17.861) | same |
| Full mix, 10–600 s | −20.11 LUFS (48 kHz), −19.99 (44.1 kHz) | −19.99, −19.85 | `4c30bc4/records/before-after.txt`, `085018b/lock/balance.txt` |
| Worst DC, edges and corners | 0.00052 (44.1 kHz), 0.00054 (48 kHz) | 0.00059, 0.00060 (limit 0.001) | `73a5e6a/t02/dc.txt`, `085018b/lock/dc.txt` |
| Largest `activeVoices` over 600 s, 48 kHz | defaults 30, every param at 1 43, none stolen | 30, 48, none stolen | `73a5e6a/t02/voices.txt`, `085018b/lock/voices.txt` |
| 8-hour soak | — | both rates pass: at most 34 voices, peak 25805 / 25913, no fault block, no steady-phase GC, hourly groups −20.09..−19.89 (44.1 kHz) and −20.22..−20.02 (48 kHz) | `085018b/lock/soak.txt` |
| Bench, `build/bench --scape ocean --runs 5`, alternating in one session | factor 345.35 | factor 296.20, ratio 0.858 (recorded, no verdict) | `085018b/lock/p9.txt` |
| Host gate `build/bench --min-factor 150` | — | `PASS` (Ocean median 300.6×, waterfall 258.3×) | `085018b/lock/p9.txt` |
| Phone-weighted spread at defaults | — | Ocean −20.41, waterfall −21.75, Stream −20.16 (its lock): 1.59 LU (limit 2) | `085018b/lock/p8.txt` |

On the vivo I2219 (Android 16), release build of `4c30bc4`, 2026-12-16, phone speaker only:

| Capsule | Result | Key numbers | File |
|---|---|---|---|
| `release-build` | PASS | APK sha256 `3b57b510287e27cedec919a36ae15acfcb83c55b27dc66d1d3261d9e2e03b4c6`, 53612911 bytes, the installed APK the same | `4c30bc4/release-build/sha256.txt`, `size.txt`, `install-record.txt` |
| `listening` (sign-off) | PASS | all seven acceptance lines yes, switching Waterfall → Ocean → Waterfall while playing with no click or level jump: yes, nothing else noted; lines 2–7 from round 2 (D-S8) | `4c30bc4/listening/answers.txt` |
| `cpu-p9` | PASS | 10 minutes screen off: `render_ratio_pct=15.33` (limit 20.0), `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `process_cpu_pct=17.48`, `wall_s=602.840`, `foreground=true` | `4c30bc4/cpu-p9/report.txt`, `verdict.txt` |
| `switch-playing` | PASS | `RESULT switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=0` | `4c30bc4/switch-playing/console.txt` |

- The battery stage-1 session (task 07) did not run: it runs only above 20.0 % render ratio.
- `cpu-p9/report.txt` also prints `CPU MISS render_ratio_pct=15.33 limit_pct=5.00`: the old absolute limit, a diagnostic since unit 2c.
- The swell's phone-weighted gap (28 LU under) is wide because it lives below the 300 Hz phone high-pass; it is judged on the standard figure.

### Decisions and why

- **D-S1 — Neutral first, proved twice.** Each change is written so its neutral value multiplies by exactly 1.0 or adds exactly 0.0 to the old expression. The structure landed at neutral values with Ocean's 12 render hashes equal to the `0d4e546` baseline, and after every audible commit the neutral set plus the old gains re-applied to a copy reproduced them: `NEUTRAL MATCH lines=12` at `73a5e6a`, `b39f67f` and `085018b` (`73a5e6a/t02/neutral-H1.txt`, `neutral-H2.txt`, `085018b/lock/neutral-digest.txt`). `DIGEST MATCH cases=28` throughout.
- **D-S2 — The Ocean render hashes were replaced once.** After the listening lock, `.flow/evidence/085018b/baseline/ocean.sha256` replaces `.flow/evidence/0d4e546/baseline/ocean.sha256` as Ocean's render baseline (`085018b/baseline/README.txt`); the waterfall's stays `0d4e546/baseline/digests.txt`. The locked code renders the accepted state byte for byte: sha256 `c316f5b0e516d2e945896f44305e9069b64fd6ad67a97db3c1562a7bbb449452` for the 45 s render, in the A/B driver and at the lock (`b39f67f/ab/id.sha256.txt`, `085018b/lock/lock.txt`). A further change to Ocean's output needs the user's approval.
- **D-S3 — Pebble weights, not a mixture share.** The pebble drive is `size·(uprush weight·(1 − x)² + backwash weight·bump(x))`. The mixture `(1 − m)·(1 − x)² + m·bump(x)` lost 1.3–4.8 LU at m 0.5–0.9 and would have needed a Pebble gain of 4.5–7.0, above `VoicePool`'s level cap of 4 (planning probe); the separate weights keep it at 3.27, and a recipe test pins `pebbleGain × pebbleMaxLevel ≤ 4`. The drives are clamped to 1 before they set a rate, so the voice budget (34.8 ≤ 0.6 × 61) holds.
- **D-S4 — Foam in the break, then a re-trim.** The foam drive rises with the break (`size·Foam break·s`), so the bubbles start at the break. Alone, Foam break 1.0 raised the foam +2.80 LU (planning probe); at the starting values, every group on and the gains untrimmed, the foam sat 10.055 LU under the waves (target 13), and rule T took Foam gain 0.197 → 0.14 → 0.137 to 12.956 (`73a5e6a/t02/balance.txt`). So the wash foam plays about 3 dB quieter than before, under the louder break foam.
- **D-S5 — Roughness, far surf, spilling waves.** Roughness: the pink and white amounts take `1 + 0.15·e·walk`, a 5–15 Hz walk per slot and colour (salts 10–15), `e` the break rise, then `1 − x`. Far surf: a `FlutterBand` of pink noise at 600 Hz, Q 0.5, slow walk only (depth 0.3, 0.05–0.15 Hz), salt 9, gain 0.0193 for 18 LU under the waves. Spilling: a type draw (salt 8) for every wave, also when no slot is free; under Spill share 0.35 the wave rises three times slower, breaks at 0.7 × its low-pass and never thumps. New consumers take new salts, so no older draw sequence moved.
- **D-S6 — The picks.** Round 1 on the vivo's speaker (45 s files at −20 LUFS, each group against its anchor): backwash C (0.35), tail B (Wash pink end 0.25), break B (Foam break 1.0, Rough depth 0.15), far surf B (18 LU under), types B (Spill share 0.35), pebbles A (0.5, 1.0), each answered better than the anchor (`b39f67f/ab/round1/answers.txt`). Round 2, the combined state, got yes on every line and ACCEPT; no nudge (`b39f67f/ab/round2/answers.txt`, `picks.txt`). Rule T on the combined state moved only the pebble gain, 3.48 → 3.27 (`b39f67f/ab/round2/balance-R2.txt`); the lock landed exactly the round 2 constants (`085018b/lock/lock.txt`).
- **D-S7 — The size-click negative runs at Beach 1, Distance 1 (contract amendment, with the user, 2026-12-16).** At Beach 1 and the default Distance, backwash pebbles firing at the click instant masked the −20 dBFS click on a Size change: ratio 0.977 / 1.171 at 44.1 / 48 kHz, where pebbles at neutral weights gave 14.56 / 14.23. At Distance 1 the grain bus is quiet: 30.526 / 34.200 (`73a5e6a/t02/balance.txt`). The click amplitude, the detector, the 1.25 tolerance and the positive sweeps (pebbles on, Beach 1) did not change. Accepted limit: at Beach 1 and the default Distance, the size sweep cannot tell a click on a Size change from backwash pebbles.
- **D-S8 — The sign-off reused the round 2 answers (plan amendment A2, with the user).** Round 2's lines 1–6 are the sign-off's lines 2–7, and the locked code renders the accepted state byte for byte, so only the 10-minute line, the switch in the app and "anything else" were asked on the release build (`4c30bc4/listening/answers.txt`).
- **D-S9 — The host bench ratio is recorded, not judged (parent P9 amended with the user, 2026-12-16).** The ratio against `d81a9d4` is 0.858 and gates nothing; the host gate is `build/bench --min-factor 150`, which passes. The phone rule judges: `render_ratio_pct` at most 20.0 with zero underruns (15.33).
- **D-S10 — Round states capped the pebble gain at 4.0.** Where rule T asked for more (K-B 4.03, K-C 4.11, so also P-0), the round state used 4.0, about 0.07 / 0.24 LU under the pebble target, inside the ± 0.5 re-check (`b39f67f/ab/balance/K-B.cap.txt`, `K-C.cap.txt`). The accepted state needs 3.27.

### Rejected candidates and alternatives

Every candidate passed screening and was offered; none was left out (`b39f67f/ab/screen/`, `round1/questions.txt`). Not picked in round 1, by ear:

- Backwash A (0.15) and B (0.25).
- Tail A (0.35) and C (0.15).
- Break A (0.5, 0.15) and C (1.0, 0.25).
- Far surf A (20 LU under) and C (15 LU under).
- Types A (0.2) and C (0.5).
- Pebbles P-0 (1.0, 0.0: the old drive), B (0.3, 1.0) and C (0.15, 1.0).

Not done:

- The pebble mixture share (D-S3).
- A half-period bubble attack against the foam's DC (the Stream unit's remedy): it changes the foam sound outside this unit's list, and the DC stayed under its limit.
- Lowering `stressGain`: Ocean's check settings stayed, and 0.49 passes.
- A DC-blocking filter, a third filter per wave, a filter moving inside a grain: outside the contract.
- A committed A/B tool: the driver stays in `.flow/evidence/d81a9d4/ab/tool/ocean/`.

### Traps

- **Backwash pebbles hide a click.** A click detector over the grains-only render cannot tell a param-change click from a pebble burst at the same instant; pick a host where the grain bus is quiet (D-S7).
- **The guided form misdescribed the pebble candidates.** It said "A: mostly on the uprush; B: more drag on the backwash; C: most drag on the backwash", but A–C all carry the full backwash weight 1.0 and differ only in how much uprush clicking stays (A the most). The pick was made by ear, and the user was told the real meaning (`b39f67f/ab/round1/answers.txt`). Describe a candidate from its values, not from its intent.
- **Pebble balance moves with the backwash.** Larger backwash levels need more Pebble gain for the same balance and ran into the cap of 4 (D-S10).
- **Foam drive concentrates in the break.** Foam break 1.0 raised the foam +2.80 LU, so a foam change needs rule T again (D-S4).

### Margins worth watching

- **Stress peak.** The fade-law check's 55 s default render at `stressGain` 0.49 peaks at 14835 at 44.1 kHz and 12906 at 48 kHz against its 16000 limit (measured at `b39f67f`, kept in `ocean_checks_test.dart`): 1165 below it at 44.1 kHz, about 0.66 dB (12049 before this unit). A louder Ocean will hit it first at 44.1 kHz.
- **DC.** The worst edge or corner is 0.00059 / 0.00060 against the 0.001 limit (`085018b/lock/dc.txt`), up from 0.00052 / 0.00054: about 0.0004 left, at Size 1, Rhythm 1, Distance 0. More foam (gain or drive) uses it up first; the remedy is the half-period attack, a user decision.

### Open

- The stress peak was not re-measured at the lock; the lock changed only the backwash and pebble constants, and the fade-law check passes at `085018b`.
- A battery session for Ocean was not run (the proxy passed).
