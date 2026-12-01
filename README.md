# fiatsonus

fiatsonus makes ambient soundscapes with code at play time: no recorded audio
and no network. Use it for anything: sleep, study, work, commute or focus.

## Status

Unit 1: the engine core and the waterfall soundscape, proven by offline
renders on desktop.

Unit 2 (platform-spike): the Android app plays the waterfall on a phone. The
engine runs in its own isolate and feeds `flutter_soloud`'s pull stream;
`audio_service` keeps playback going with the screen off as a foreground
service with a Stop notification; audio focus pauses and resumes it. A debug
screen has Play/Stop and the live counters. Measured on a vivo (Android 16):
one hour screen off with zero underruns, engine CPU 17.35 % of one core
(over the 5 % limit; unit 2b's record below decides on a native core), about
80 mAh/h for the whole phone. See
[docs/decisions/platform-spike.md](docs/decisions/platform-spike.md).

Unit 2b (engine-profiling): the engine was measured stage by stage on the
phone and on the desktop, with Dart CPU profiles. On the phone it runs on a
little core at its lowest frequency. Four fixes made it faster without
changing one output sample (28 render hashes equal before and after, on both
platforms). Engine CPU over 10 minutes screen off went from 17.31 % to
15.95 % of one core, still over the 5 % limit, so the decision is a native
core. See
[docs/decisions/engine-profiling.md](docs/decisions/engine-profiling.md).

Unit 2c (battery-measurement): the phone's screen-off playback drain was
measured from its charge counter, in 30-minute runs of today's build against
a build whose engine renders nothing and replays its own pre-rendered output.
Today's build drained 90.22 mAh/h, the silent one 86.25 mAh/h: an engine
share of 4.40 %, too small to read against the runs' spread, which is itself
under 10 % of the drain, so the decision is no engine work. See
[docs/decisions/battery-measurement.md](docs/decisions/battery-measurement.md).

Unit 3 (app-shell): the debug screen became the app. One dark main screen
picks the soundscape, shapes it with its sliders, resets them and sets a
sleep timer (Off, 15, 30, 45, 60, 90 min, 2 h, 3 h); Play/Stop sits at the
bottom. The timer counts wall-clock time and ends playback with a 60 s fade.
The notification carries the soundscape's name and, while a timer runs,
"until HH:MM". The soundscape, the sliders and the timer choice survive a
restart, and the app never starts playing by itself. The engine counters
moved to a hidden debug page (long-press the title). Measured on the vivo:
a 15-minute timer with the screen off under forced Doze ended after 900.002 s
with a 60.607 s fade, zero underruns, and nothing left behind; settings
survived a force stop and relaunch; the screen-off run, the notification
stop, the stop loops and the play/stop stress test still pass, with zero
underruns where counted. See
[docs/decisions/app-shell.md](docs/decisions/app-shell.md).

## Layout

- `packages/fiatsonus_engine`: the pure Dart engine.
- `apps/fiatsonus`: the Android app (package `dev.fiatcode.fiatsonus`):
  engine isolate, sink, playback service, main screen, hidden debug page,
  settings, sleep timer, and the device tools under `tool/device/`.
- `docs/`: the design reference and the decision records.

## Checks

From the repository root:

```sh
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --fatal-infos
(cd packages/fiatsonus_engine && dart test -x soak)
(cd apps/fiatsonus && tool/test.sh)
```

`tool/test.sh` runs the app's host tests. `flutter_soloud`'s build hook needs
a clang, so the script puts the newest Android NDK's clang on PATH when none
exists. Do not call `flutter test` directly for the app, and start the app's
Dart tools as `dart tool/…/x.dart`, not `dart run`, for the same reason.

`dart test -t soak` in `packages/fiatsonus_engine` runs the engine's long-run
checks.

## Device

From `apps/fiatsonus`, with one phone on adb. Installs need a touch on the
phone (Play's install check); the scripts print `TOUCH THE PHONE NOW` and
retry once a minute for up to 30 minutes. Performance numbers count only
from release builds. The sleep-timer choice is stored, so the scripts that
play (`play.sh`, `screen_off_run.sh`, `soak_begin.sh`, `transient_check.sh`,
`stop_loop.sh`) first set it to Off on the main screen.

- `tool/device/install.sh [--profile]`: builds the release (or profile) APK,
  installs it and grants the notification permission.
- `tool/device/drive.sh integration_test/<file>.dart`: runs one on-device test
  in profile mode and keeps the app installed.
- `tool/device/play.sh`: starts the app and taps Play.
- `tool/device/ui_tap.sh [--x <fraction>] <label> [package]`: taps the
  on-screen node whose text, content-desc or resource-id (a Flutter
  `Semantics` identifier) is `<label>`, at its vertical centre and
  `<fraction>` of its width (default 0.5).
- `tool/device/snapshot.sh <dir>`: writes one snapshot (stats, CPU, cores,
  AudioFlinger, battery, services) for the report.
- `dart tool/device/report.dart --t0 <dir> --t1 <dir>`: turns two snapshots
  into `RESULT` lines, a `CPU` line and a `PASS`/`FAIL` verdict.
- `tool/device/screen_off_run.sh <minutes> <outdir>`: play, screen off,
  report, stop and check that the service is gone.
- `tool/device/soak_begin.sh <outdir>` and `tool/device/soak_end.sh <outdir>`:
  the two halves of the one-hour unplugged soak with the battery window.
- `tool/device/screen_off_run.sh --battery-run <minutes> <outdir>`: the same
  run with a screen-off window (t0 60 s after the screen turns off, t1 before
  it wakes); the report adds the run's charge-counter drain and its
  screen-off and unplugged proof (`report.dart --battery-run`).
- `tool/device/battery_begin.sh <outdir> [--check-only]`,
  `tool/device/battery_run.sh <outdir> <minutes> <A|S|B> <apk>` and
  `tool/device/battery_end.sh <outdir> <apk>`: one unplugged battery session
  over wireless adb (`FIATSONUS_SERIAL` set to the wireless name): check the
  conditions and wait for the unplug; install a build and measure one
  screen-off run; wait for the replug and reinstall a build.
- `dart tool/device/battery_decide.dart <run-dir>...`: means, spreads and unit
  2c's decision rule over battery runs.
- `tool/device/call_watch.sh <outdir>`: watches a long interruption pause and
  resume playback with the service in the foreground.
- `tool/device/transient_check.sh <outdir>`: causes short focus losses with
  the screen off and checks pause, resume and the foreground service.
- `tool/device/notification_stop.sh <outdir>`: stops from the notification and
  checks the service and the notification are gone.
- `tool/device/stop_loop.sh <outdir> <n> <inapp|notif>`: repeats play and stop
  and counts leftover notifications, services and wake locks.
- `tool/device/foreground_watch.sh <outdir> [command]`: samples the service's
  foreground state and the notification's flag while a command runs.
- `tool/device/install.sh [--profile] --target=lib/bench_main.dart
  [--dart-define=FIATSONUS_BENCH_MODE=loop]`: builds and installs the bench
  target instead of the app: `measure` (the default) logs the 28 render
  digests and the stage benchmark, `loop` renders the full path for 90 s.
- `tool/device/bench_run.sh <outdir> [--profile <seconds>]`: runs the
  installed bench target and saves its digests, bench lines, thread
  residency and battery; with `--profile` (profile build) it also captures
  the bench isolate's CPU profile.
- `dart tool/device/bench_report.dart --phone <bench.txt> [--desktop <file>]
  [--base-phone <bench.txt>] [--base-desktop <file>]`: stage and share tables
  of a phone bench run against the desktop `stage_bench` and earlier runs.
- `tool/device/cpu_profile.sh <outdir> <seconds> <isolate-name-part>`: records
  one isolate's Dart CPU samples from the running profile build into
  `cpu_samples.json` and the function table `cpu_top.txt`.
- `tool/device/timer_run.sh <outdir>`: sets the 15-minute sleep timer, plays,
  checks the notification's title and "until" time, then turns the screen off
  and forces Doze; after the countdown and the 60 s fade, judges the run with
  `timer_judge.dart`, checks the stop left nothing behind and sets the timer
  back to Off, which an early exit also tries.
- `dart tool/device/timer_judge.dart --seconds <n> <log>`: judges a
  sleep-timer run from a `logcat -v epoch -s flutter:I` log (countdown, stop,
  60 s fade, clean FSTAT) into a `RESULT` line and `PASS`/`FAIL`.
- `tool/device/settings_check.sh <outdir>`: changes the timer and a slider,
  force-stops and relaunches the app, and checks the settings survived, that
  nothing plays on its own and no service is started; then restores the
  defaults, which an early exit also tries.
- `integration_test/sink_smoke_test.dart`: the engine isolate plays the
  waterfall through the soloud sink.
- `integration_test/playback_flow_test.dart`: the app plays the waterfall
  through the foreground service.
- `integration_test/play_stop_stress_test.dart`: 100 fast play/stop taps, then
  ten quick replays after stop.

## Tools

All from `packages/fiatsonus_engine`:

```sh
dart run tool/render.dart --scape waterfall --seed 42 --secs 120 --param height=0.8
dart run tool/listening_set.dart
mkdir -p build && dart compile exe tool/bench.dart -o build/bench && build/bench --min-factor 150
dart compile exe tool/digest.dart -o build/digest && build/digest > build/digests.txt && build/digest --check build/digests.txt
dart compile exe tool/stage_bench.dart -o build/stage_bench && build/stage_bench
dart test -t soak
```

- `render.dart` writes one soundscape to a 16-bit WAV file under `out/`.
- `listening_set.dart` renders the listening set (defaults, each param at 0
  and 1, sweeps, a 10-minute file) and a `README.txt` with the sign-off
  questions to `out/listening/<scape>/`.
- `bench` measures the realtime factor of the full engine path and fails
  below the given median. The number counts only on the AOT build
  (`dart compile exe`); under `dart run` it reports but refuses
  `--min-factor`.
- `digest` renders 28 scripted cases (sessions with param changes, gain
  steps and fades, 5-minute runs, voice stealing) and prints one FNV-1a 64
  hash per case. `--check <file>` renders and compares with a saved list,
  `--compare <a> <b>` compares two lists (desktop or phone logcat) without
  rendering; both exit 1 on any difference. Hashes are per platform.
- `stage_bench` times each stage of the engine path (full master, the whole
  soundscape, the bus, each layer solo, reverb, limiter) and prints the
  shares computed from the per-stage medians as `FBENCH` lines.
- `dart test -t soak` runs the long-run checks (8 simulated hours per rate).

`out/` and `build/` are not committed.

## Design

Recipes, interfaces and decisions live in
[docs/procedural-ambient-sound-engine-design.md](docs/procedural-ambient-sound-engine-design.md).

## License

MIT. See [LICENSE](LICENSE).
