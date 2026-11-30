# battery-measurement (unit 2c): decisions

Unit 2c of fiatsonus: measure how much battery the phone spends on screen-off playback, and how much of that the engine causes, then choose the next engine step from that number. The measurement tooling is in four commits on `feat/battery-measurement` after `e1d7930` (`git log --oneline e1d7930..`): `94897e6` (the session scripts), `b916565` (`battery_decide.dart`), `dddb6da` (`report.dart --battery-run`) and `fdc434b` (snapshot retakes when wireless adb drops). No production file changed. Every number below comes from a file named beside it. Paths are relative to `.flow/evidence/dddb6da/battery/`, a local directory that is not committed. `HT` = `dddb6da` is the head the measured builds come from. A value marked "derived" is arithmetic on the named numbers, not a tool output.

## Summary

The question: unit 2b's CPU rule chose a native core (`render_ratio_pct` 15.95 % against a 5 % limit), while its own estimate put the engine at only 3–4 % of the phone's playback drain. CPU share stands in for battery; this unit measured the battery directly, from the charge counter, with today's build (A) against a build whose engine renders nothing and plays back its own pre-rendered output (S).

The answer: over two 30-minute screen-off runs each, A drained 90.22 mAh/h and S 86.25 mAh/h. The difference, 3.97 mAh/h, is an engine share of 4.40 % and lies inside the session's spread of 4.53 mAh/h, so it cannot be read; the spread is 5.02 % of A, under the rule's 10 % line, so the rule gives no engine work. The burst build (B) was never built, because stage 2 did not run.

**Decision: no engine work.** `mean_A1=90.22`, `mean_S=86.25`, `E_pct=4.40`, `readable_A1_S=no`, `spread_stage1_pct_of_A1=5.02`, verdict `DECISION no-engine-work` (`stage1/decide.txt`).

## How it was measured

- **Phone.** The vivo I2219 of units 2 and 2b, Android 16 (SDK 36), system on chip SM6450 (`final/device.txt`, read from the phone after the session).
- **Sessions.** Conditions from each session's `conditions.txt`; every session ran over the wireless serial `adb-10DF1Q03JJ000HK-LUqZxk._adb-tls-connect._tcp`.

  | Session | Begin | Unplugged | Replugged | Battery level | `zen_mode` | Volume |
  |---|---|---|---|---|---|---|
  | `rehearsal-drop1` (plugged, scripts only) | 2026-11-30 12:01:20 | — | — | 90 | 1 | `[V] volume is 6 in range [0..15]` |
  | `rehearsal` (plugged, scripts only) | 2026-11-30 12:05:23 | — | 12:15:52 | 90 | 1 | `[V] volume is 6 in range [0..15]` |
  | `stage1` | 2026-11-30 12:16:59 | 12:17:52 | 14:27:22 | 90 | 1 | `[V] volume is 6 in range [0..15]` |

  Speaker output, media volume 6 of 15, Do Not Disturb on, the waterfall at default params, the phone untouched during the session. No thread affinity, priority, governor or frequency setting was touched.
- **Variants** (`variants.txt`, `apks/sha256.txt`):
  - **A**, the release build at `HT` = `dddb6da` (base `dddb6daa4262b7253c16192b609e212436fe0852`), APK sha256 `6f824b02274eabe8684729f71d5f8b58c22955cd494a9c769141cc5d5698fad6`.
  - **S**, commit `d749a6c` on the scratch branch `scratch/battery-variants` (deleted after the unit, never pushed), exact patch `variants/S.patch` (sha256 `76f78023e2c9bf3ed5f59e65cba8ad2861869379f0d060d8699eadc9e3e6abc6`), APK sha256 `7ec8051aeeb95ea5fd29df45b4481f80cc68ee1c72c5b27fd39aa0240712d051`. At engine-isolate boot, before the app's UI exists, it renders A's own output once: a second `Master` with the same soundscapes and seed, started like a Play tap, 5 s of discarded warm-up (117 chunks of 2048 frames), then 30 s into one buffer. During playback `Master.render` copies the next 2048 frames of that stretch, looped, instead of rendering; fades still advance, so stop timing matches A. The isolate, the pump, the sink, the 2048-frame chunks, the stats logging, the playback service and the speaker run unchanged, so the wake pattern and the speaker drive match A. A scratch-only test proved that the host writes exactly A's pre-rendered output and never renders during playback (`variants/scratch_proof.txt`, `+2: All tests passed!`).
  - **B**, 2b's `v1s` burst build, was not built: stage 2 did not run.
- **Order.** Stage 1 ran A, S, A, S in one unplugged session. Every run installs its APK first and checks the device's APK hash against the host's (`run.txt`: `apk_sha256` and `device_apk_sha256`).
- **Window.** Per run, `t0` is a snapshot taken 60 s after the screen reports `Asleep` or `Dozing`, with playback already running; `t1` is a snapshot after 30 minutes of sleep, before anything wakes the screen. The charge used is `Charge counter` (µAh, `dumpsys battery`) at `t0` minus at `t1`; mAh/h divides it by `wall_s`.
- **Screen-off and unplugged proof per window.** The battery history's screen state at `t0` is off with no screen-on event inside the window; `mWakefulness` is `Asleep` or `Dozing` at `t0` and `t1`; `dumpsys battery` shows no powered source at `t0` and `t1`; the history's plug state at `t0` is `none` with no other plug value inside the window. Any failure fails the run.
- **Cross-check.** The battery history's charge, carried forward from the last line stating one at or before each boundary. When both lags are at most 120 s the window is covered, and the history's mAh must agree with the counter's within 2 mAh plus the drain over the two lags; otherwise the check is `not_covered` and judges nothing.
- **Tools.** `tool/device/battery_begin.sh` (conditions and the unplug), `battery_run.sh` → `screen_off_run.sh --battery-run 30` (install, Play, screen off, the two snapshots, the report, Stop and the stop block), `report.dart --battery-run` (the window judge), `battery_end.sh` (the replug and A reinstalled), and `battery_decide.dart` over the four run directories (the rule).

## Runs

Every run of the unit, failed ones included. Window is the `local=` stamp of `t0/time.txt` to `t1/time.txt` (phone clock); every other value is a `RESULT` key of the run's `report.txt`. History is `battery_history_mah` / `battery_history_check` (`battery_history_lag_s`). Screen proof is `screen_t0` / `screen_on_events` / `wakefulness`.

| Session | Run | Variant | Window | `wall_s` | `battery_counter_mah` | `battery_counter_mah_per_h` | Level drop | `battery_voltage_mv` | `battery_temp_c` | History | Screen proof | Verdict | File |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `rehearsal-drop1` | `run1-A` | A | — (no `t0`) | — | — | — | — | — | — | — | — | exit 1: wireless adb dropped at `t0` | `rehearsal-drop1/run1-A/run.log` |
| `rehearsal` | `run1-A` | A | 12:07:22 .. 12:10:25 | 183.040 | 0.0 | 0.00 | 0 | 4304,4303 | 29.0,28.0 | 0 / `not_covered` (463.4,646.4) | off / 0 / Asleep,Asleep | `FAIL` (plugged, by design) | `rehearsal/run1-A/report.txt` |
| `rehearsal` | `run2-S` | S | 12:12:26 .. 12:15:30 | 183.320 | 0.0 | 0.00 | 0 | 4303,4304 | 29.0,28.0 | 0 / `not_covered` (767.4,951.4) | off / 0 / Asleep,Asleep | `FAIL` (plugged, by design) | `rehearsal/run2-S/report.txt` |
| `stage1` | `run1-A` | A | 12:19:32 .. 12:49:35 | 1803.110 | 45.5 | 90.79 | 0 | 4220,4280 | 29.0,27.0 | 45 / `not_covered` (60.1,159.9) | off / 0 / Asleep,Asleep | `PASS` | `stage1/run1-A/report.txt` |
| `stage1` | `run2-S` | S | 12:51:42 .. 13:21:45 | 1803.100 | 44.3 | 88.52 | 0 | 4233,4268 | 28.0,27.0 | 44 / `agrees` (60.0,101.6) | off / 0 / Asleep,Asleep | `PASS` | `stage1/run2-S/report.txt` |
| `stage1` | `run3-A` | A | 13:23:54 .. 13:53:57 | 1803.000 | 44.9 | 89.66 | 0 | 4255,4261 | 27.0,27.0 | 44 / `not_covered` (60.6,259.3) | off / 0 / Asleep,Asleep | `PASS` | `stage1/run3-A/report.txt` |
| `stage1` | `run4-S` | S | 13:56:04 .. 14:26:07 | 1802.950 | 42.1 | 83.99 | 1 | 4247,4249 | 27.0,28.0 | 42 / `not_covered` (60.2,226.2) | off / 0 / Asleep,Asleep | `PASS` | `stage1/run4-S/report.txt` |

The rehearsal runs were plugged on purpose, to prove the scripts end to end; each failed with `FAIL charge counter did not fall (0.0 mAh); phone powered at t0; phone powered at t1; plug=ac in the battery history at t0`, which shows the unplugged proof firing. No stage 1 run failed, so none was rerun. `screen_doze_events=0` in every run. The battery level read 90 at every `t0` and at every `t1` but `run4-S`'s, 89 (`stage1/run*/t0/battery.txt`, `t1/battery.txt`).

## Functional checks

Every value is a `RESULT` key of the run's `report.txt`; the stop block is the last two lines of `run.log`, and `exit` is from `run.txt`. Every `notification_after_stop.txt` of stage 1 is empty.

| Session | Run | `underruns` | `starved_us` | `af_underruns` | `deficit_ms` | `faults` | `foreground` | Stop block | `render_ratio_pct` | `process_cpu_pct` |
|---|---|---|---|---|---|---|---|---|---|---|
| `rehearsal` | `run1-A` | 0 | 0 | 0 | −39.6 | 0 | true | `service and notification gone; wake lock released` | 15.96 | 18.34 |
| `rehearsal` | `run2-S` | 0 | 0 | 0 | −34.7 | 0 | true | `service and notification gone; wake lock released` | 0.04 | 2.94 |
| `stage1` | `run1-A` | 0 | 0 | 0 | −46.5 | 0 | true | `service and notification gone; wake lock released`, exit 0 | 16.17 | 18.56 |
| `stage1` | `run2-S` | 0 | 0 | 0 | −46.8 | 0 | true | `service and notification gone; wake lock released`, exit 0 | 0.04 | 2.90 |
| `stage1` | `run3-A` | 0 | 0 | 0 | −47.0 | 0 | true | `service and notification gone; wake lock released`, exit 0 | 16.26 | 18.67 |
| `stage1` | `run4-S` | 0 | 0 | 0 | −46.1 | 0 | true | `service and notification gone; wake lock released`, exit 0 | 0.04 | 3.01 |

Both A runs print `CPU MISS render_ratio_pct=16.17 limit_pct=5.00` and `CPU MISS render_ratio_pct=16.26 limit_pct=5.00`. That is the existing CPU line of unit 2's limit, not a run failure; both runs end `PASS`.

Checks that pass by construction for S and carry no evidence: `faults`, because the master's guard never runs while S plays its stretch; and the cross-check that the process CPU exceeds half the render ratio, because S's render time is one buffer copy per chunk. S's `render_ratio_pct` (0.04) and `max_render_us` measure that copy, not the engine, and its engine thread is the copying thread (`engine_thread=AudioTrack:28888` and `AudioTrack:32086`). S's `underruns`, `starved_us`, `af_underruns`, `deficit_ms`, `foreground` and stop block are real checks: S uses A's sink path. B's exceptions (`underruns` and `starved_us` blind at 1 s chunks, its gaps bounded by `deficit_ms` and `af_underruns` instead) did not arise: B was never built.

## Spreads and the rule

`battery_decide.dart` over `stage1/run1-A`, `run2-S`, `run3-A` and `run4-S` (`stage1/decide.txt`):

```text
RESULT runs_stage1=A:2,S:2
RESULT minutes=30
RESULT mean_A1=90.22
RESULT mean_S=86.25
RESULT range_A1=1.13
RESULT range_S=4.53
RESULT spread_stage1=4.53
RESULT spread_stage1_pct_of_A1=5.02
RESULT diff_A1_S=3.97
RESULT readable_A1_S=no
RESULT E_pct=4.40
DECISION no-engine-work
```

- Means: `mean_A1=90.22` (90.79 and 89.66), `mean_S=86.25` (88.52 and 83.99).
- Ranges: `range_A1=1.13` (derived: 90.79 − 89.66), `range_S=4.53` (derived: 88.52 − 83.99); `spread_stage1=4.53`, the larger.
- Readable: `diff_A1_S=3.97` is not larger than `spread_stage1=4.53`, so `readable_A1_S=no`.
- Engine share: `E_pct=4.40` (derived: 3.97 / 90.22).
- Not readable with `spread_stage1_pct_of_A1=5.02`, not above 10 % of `A1` (derived: 9.02 mAh/h): no extra pair, no hour-long runs; the rule gives no engine work. Stage 2 does not run, so `A2`, `B` and `R` do not exist.

## Decision

**No engine work.** Stage 1's engine share is `E_pct=4.40` and its difference, 3.97 mAh/h, is not readable against the spread of 4.53 mAh/h, which is 5.02 % of `mean_A1=90.22` (`stage1/decide.txt`). Dart and the current audio path stay; the product units come next. Neither burst rendering nor a native core is the next unit.

## Proposal: a battery target

Proposed replacement for the parent's shared decision 5 ("under 5% of one low-end phone core"): **the engine's share of the phone's screen-off playback drain, `E = (A − S)/A` measured as in this unit on the reference phone, under 10 %; `render_ratio_pct` stays a diagnostic.**

Today's build meets it: `E_pct=4.40` (`stage1/decide.txt`), against A's mean `render_ratio_pct` of 16.215 % (derived: 16.17 and 16.26, `stage1/run1-A/report.txt`, `stage1/run3-A/report.txt`), which misses the CPU target more than three times over. The process CPU of A and S differs by 15.66 points (derived: means 18.615 and 2.955 of `process_cpu_pct`), while the drain differs by 3.97 mAh/h of about 90.

The parent contract changes only when the user approves this proposal.

## Known limits

- One phone. A slower phone would spend more on the engine; this record states the share on the vivo I2219, not a promise for other phones.
- Volume, speaker and the phone's background activity set the absolute drain; only differences between variants in the same session are compared.
- Wireless adb adds the same small drain to every run; it cancels in the differences, not in the absolute mAh/h.
- The silent build bounds a native core's saving; it does not measure a native core.
- The burst build has no flush, so its stop would be slow. B was never built in this unit, so this limit did not come into play.
- S still copies one buffer per chunk (`render_ratio_pct=0.04` in both S runs), so `A − S` misses that small cost and E slightly underestimates what an engine change could save.
- S starts and stops with hard cuts, outside the windows, and loops a 30 s stretch whose seam may click inside the windows: a negligible change of the signal. Nobody listened.
- Order drift: the S runs came second and fourth, later in the session on average than the A runs. Across all four windows the voltage stayed within 4220–4280 mV and the temperature within 27.0–29.0 °C (`battery_voltage_mv`, `battery_temp_c` of `stage1/run*/report.txt`).
- The charge counter reads to 1 µAh, but its update interval was not measured. Its granularity is part of the spread that the rule judges against.
- History coverage: the cross-check covered only `run2-S` (`agrees`, lags 60.0 and 101.6 s). The other three are `not_covered` because the history's last charge line before `t1` was older than 120 s: lags 60.1 and 159.9 s (`run1-A`), 60.6 and 259.3 s (`run3-A`), 60.2 and 226.2 s (`run4-S`). Their history figures (45, 44, 42 mAh) sit within 1 mAh of the counter's but judge nothing.

## Traps

- **Wireless adb drops for seconds when the phone dozes.** The first rehearsal lost the phone while taking `t0` (`adb: device '…' not found`, `rehearsal-drop1/run1-A/run.log`; its `t0/` holds only `wakefulness.txt`). Commit `fdc434b` waits for the phone and retakes the whole snapshot up to three times; no `retaking` line appears in any later run log (`rehearsal/run*/run.log`, `stage1/run*/run.log`).
- **A fresh process sometimes logs nothing.** `pid … wrote nothing to logcat; restarting (1/3)` appears in `rehearsal-drop1/run1-A/run.log` and `rehearsal/run1-A/run.log`, both A runs; the restart recovered each time. S's pre-render at isolate boot caused no restart (`rehearsal/run2-S/run.log`, `stage1/run2-S/run.log`, `stage1/run4-S/run.log`).
- **The screen-off history writes a charge line only every few minutes.** Lags at `t1` were 101.6 to 259.3 s in stage 1 and 646.4 to 951.4 s plugged (`report.txt`, `battery_history_lag_s`), so the 120 s cross-check covers a window only by chance. The charge counter is the measure; the history is a check where it happens to cover.
- **Two clocks.** `run.log` stamps come from the computer and trail the phone's `local=` stamps by about 37–41 s (derived: `stage1/run1-A/run.log` `t0` 12:18:51 and `t1` 12:48:58 against `t0/time.txt` 12:19:32 and `t1/time.txt` 12:49:35). Compare stamps only within one source.
- **A plugged rehearsal fails by design.** Its window shows 0.0 mAh and the powered state, so it proves the scripts and the unplugged proof, not a drain (`rehearsal/run*/report.txt`).

## Open

- Other phones were not measured. A low-end phone may spend a larger share on the engine.
- The battery target above awaits the user's decision on the parent's shared decision 5.
- With no engine work, the product units come next. Burst rendering and a native core stay recorded options (`docs/decisions/engine-profiling.md`); a new battery measurement on another phone, or a much heavier soundscape, would reopen them.
- The history cross-check covered one window in four; a run needing history agreement would need the history to write more often, which this unit did not change.
