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
