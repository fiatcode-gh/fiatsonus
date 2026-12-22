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

Unit 4 (ocean): the second soundscape, Ocean: overlapping waves in sets
(build, break, wash) over a low swell, with foam bubbles, pebble drag and
wind, shaped by Wave size, Wave rhythm, Distance, Beach and Wind. Choosing
another soundscape while playing now crossfades (4 s out, 1 s in), and the
timer, the service and the notification, whose title follows, carry on.
The user picked each layer's sound by ear on the phone speaker and signed
Ocean off there. Measured: the full mix at −20.11 LUFS (48 kHz), on the
waterfall's level; on the vivo, Ocean's engine CPU 13.66 % against the
waterfall's 16.16 % in one session (ratio 0.845, limit 1.5), so the battery
target holds; a 10-minute screen-off run and two switches while playing
with zero underruns. The waterfall's render digests are unchanged. See
[docs/decisions/ocean.md](docs/decisions/ocean.md).

Unit 5 (stream): the third soundscape, Stream, a brook: sine bubbles at 6
to 10 fixed places, each with its own random pace and pitch range, over a
soft fluttering rush, with now and then a plop of water over a rock; shaped
by Flow, Size, Rockiness and Distance. It was rebuilt on the shared helpers
after the first recipe sounded like boiling water. The user picked each
layer by ear on the phone speaker (bubble centres 600–1,800 Hz under a
2,400 Hz pitch cap, no pitch runs, the rush 4 LU and the plops 15 LU under
the bubbles) and signed Stream off there and on headphones. The soundscape
picker is now one row that scrolls sideways. Measured: the full mix at
−20.05 LUFS (48 kHz); on the vivo, Stream's rendering takes 16.03 % of
real time against the 20 % limit, so the battery target holds; a 10-minute
screen-off run and two switches while playing with zero underruns; the
settings, notification-stop, stop-loop and timer checks pass. The
waterfall's render digests and Ocean's render hashes are unchanged. See
[docs/decisions/stream.md](docs/decisions/stream.md).

Sound quality pass, unit 1 (sound-common): shared `Bubble` and `FlutterBand`
helpers for the coming Stream, Waterfall and Ocean passes, and texture
metrics with a phone-weighted loudness in `tool/metrics.dart`. Ocean's and
the waterfall's output did not change (Ocean's 12 render hashes and the 28
digests equal before and after). See
[docs/decisions/sound-common.md](docs/decisions/sound-common.md).

Sound quality pass, unit 4 (ocean-sound): Ocean's waves now draw back after
the uprush, with the pebbles dragging in the backwash; the wash thins to a
hiss, the foam bubbles start with the break, the surf churns, a far sea
fills the gaps between waves, and about a third of the waves spill gently
instead of plunging. The user picked every change by ear on the phone
speaker and signed Ocean off there on 2026-12-16. Params, timing and the
waterfall did not change. Measured on the vivo: Ocean's engine render takes
15.33 % of real time over 10 minutes with the screen off (limit 20 %), zero
underruns; two switches while playing, zero underruns. See
[docs/decisions/ocean.md](docs/decisions/ocean.md).

Sound quality pass, unit 3 (waterfall-sound): the waterfall's roar now
moves like falling water, the fall has a low weight that grows with
Height, bubbles churn in the plunge pool under the roar, and the
splatter comes in clumps. The roar, body, spray, texture and params did
not change. The user picked every layer by ear on the phone speaker and
signed the result off there. Measured: the full mix at −20.01 LUFS
(48 kHz); on the vivo, the waterfall's rendering takes 27.49 % of real
time over 10 minutes with the screen off, above the 20 % limit, with
zero underruns. The battery session that limit calls for was not run:
the user accepted a 3-hour screen-off night on a second phone instead,
which cost about 92 mAh per hour above idle (about 1.45 % of the battery
per hour, at about 90 % media volume) and played to the sleep timer
without interruption. The engine's battery share was estimated (about
7.5 %), not measured. The waterfall's render digests were replaced once,
at the listening lock.
See [docs/decisions/waterfall-sound.md](docs/decisions/waterfall-sound.md).

Unit 6 (forest): the fourth soundscape, Forest, a night forest: a quiet
air bed, leaves moving in the wind with short rustles in strong gusts,
and up to twelve crickets and four katydids, each at its own fixed place
with its own pitch and tempo. The insects pause now and then, fall quiet
together and come back one by one; shaped by Insects, Warmth and Wind.
The user picked the design doc's recipe by ear on the phone speaker for
the crickets, the katydids and the leaves, asked for the katydids 3 LU
quieter and the leaves 3 LU louder, and signed Forest off on the phone
speaker and headphones. Measured: the full mix at −19.996 LUFS (48 kHz)
as the mean of seeds 1 to 10. The phone campaign ran on a vivo I2505,
because the I2219 of the earlier units was not available, so its numbers
do not compare directly with theirs: Forest's rendering takes 10.47 % of
real time over 10 minutes with the screen off, against the 20 % limit,
with zero underruns; two switches while playing with zero underruns; the
settings, notification-stop and stop-loop checks pass. The sleep-timer
check was not needed, because the app changed only by Forest's name. The
waterfall's render digests and Ocean's and Stream's render hashes are
unchanged. See [docs/decisions/forest.md](docs/decisions/forest.md).

Unit 7 (city): the fifth soundscape, City, a distant city at night: a low
traffic rumble that rises and falls in slow waves, a quiet city hum that
swells and fades, and now and then a car, a motorbike or a bus passing on
one of two or three fixed roads, sweeping across with a pitch drop as it
passes; shaped by Traffic, Distance and Time of night. There are no horns
and no air-brake hiss: the hiss was built, made audible, heard as a stick
hitting a thin can, and dropped. The user picked by ear on the phone
speaker the engine of detuned sawtooth tones under a low-pass, the
design doc's tire band and the swelling hum, accepted the balance with no
change, and signed City off on the release build. Measured: the full mix
at −20.028 LUFS (48 kHz) as the mean of seeds 1 to 10. On the vivo I2219,
City's rendering takes 10.05 % of real time over 10 minutes with the
screen off, against the 20 % limit, with zero underruns; the City chip is
reached by swiping the picker row; two switches while playing with zero
underruns. The settings, notification-stop, stop-loop and timer checks
were not needed, because the app changed only by City's name. The
waterfall's render digests and Ocean's, Stream's and Forest's render
hashes are unchanged. See [docs/decisions/city.md](docs/decisions/city.md).

## Layout

- `packages/fiatsonus_engine`: the pure Dart engine.
- `apps/fiatsonus`: the Android app (package `dev.fiatcode.fiatsonus`):
  engine isolate, sink, playback service, main screen, About page, hidden
  debug page, settings, sleep timer, and the device tools under
  `tool/device/`.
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
`stop_loop.sh`) first set it to Off on the main screen. The soundscape and
its sliders are stored too: `screen_off_run.sh`, `switch_run.sh`,
`timer_run.sh` and `settings_check.sh` first select their soundscape with
default sliders; the others play whatever is selected.

- `tool/device/install.sh [--profile]`: builds the release (or profile) APK,
  installs it and grants the notification permission.
- `tool/device/drive.sh integration_test/<file>.dart`: runs one on-device test
  in profile mode and keeps the app installed.
- `tool/device/play.sh`: starts the app and taps Play.
- `tool/device/ui_tap.sh [--x <fraction>] <label> [package]`: taps the
  on-screen node whose text, content-desc or resource-id (a Flutter
  `Semantics` identifier) is `<label>`, at its vertical centre and
  `<fraction>` of its width (default 0.5). A `timer-*`, `param-*` or
  `resetParams` label lives in a sheet: ui_tap opens that sheet first and
  closes it afterwards.
- `tool/device/snapshot.sh <dir>`: writes one snapshot (stats, CPU, cores,
  AudioFlinger, battery, services) for the report.
- `dart tool/device/report.dart --t0 <dir> --t1 <dir>`: turns two snapshots
  into `RESULT` lines, a `CPU` line and a `PASS`/`FAIL` verdict.
- `tool/device/screen_off_run.sh [--battery-run] [--scape <id>] <minutes>
  <outdir>`: select the soundscape (default `waterfall`) with default
  sliders, play, screen off, report, stop and check that the service is
  gone.
- `tool/device/switch_run.sh <outdir> <scape>`: plays the waterfall with the
  screen on, switches to `<scape>` and back, and checks each switch's
  `FSWITCH` line, the notification title and the foreground service, then a
  clean stop with zero underruns in one session.
- `tool/device/cpu_proxy.sh <apk> <outdir> <scape>`: installs the APK and runs
  10 minutes screen off with the waterfall and with `<scape>` in one session;
  prints both `render_ratio_pct`, their `ratio` and `PASS` when it is at
  most 1.5.
- `tool/device/soak_begin.sh <outdir>` and `tool/device/soak_end.sh <outdir>`:
  the two halves of the one-hour unplugged soak with the battery window.
- `tool/device/screen_off_run.sh --battery-run [--scape <id>] <minutes>
  <outdir>`: the same run with a screen-off window (t0 60 s after the
  screen turns off, t1 before it wakes); the report adds the run's
  charge-counter drain and its
  screen-off and unplugged proof (`report.dart --battery-run`).
- `tool/device/battery_begin.sh <outdir> [--check-only]`,
  `tool/device/battery_run.sh <outdir> <minutes> <A|S|B> <apk> [<scape>]`
  and `tool/device/battery_end.sh <outdir> <apk>`: one unplugged battery
  session over wireless adb (`FIATSONUS_SERIAL` set to the wireless name):
  check the conditions and wait for the unplug; install a build and measure
  one screen-off run of the soundscape (default `waterfall`); wait for the
  replug and reinstall a build.
- `dart tool/device/battery_decide.dart <run-dir>...`: means, spreads and unit
  2c's decision rule over battery runs.
- `tool/device/call_watch.sh <outdir>`: watches a long interruption pause and
  resume playback with the service in the foreground.
- `tool/device/transient_check.sh <outdir>`: causes short focus losses with
  the screen off and checks pause, resume and the foreground service.
- `tool/device/notification_stop.sh <outdir>`: stops from the notification and
  checks the service and the notification are gone. Start playback first
  (`play.sh`).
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
dart run tool/listening_set.dart --scape ocean
dart run tool/listening_set.dart --scape stream
dart run tool/metrics.dart --scape ocean
mkdir -p build && dart compile exe tool/bench.dart -o build/bench && build/bench --min-factor 150
dart compile exe tool/digest.dart -o build/digest && build/digest > build/digests.txt && build/digest --check build/digests.txt
dart compile exe tool/stage_bench.dart -o build/stage_bench && build/stage_bench
dart test -t soak
```

- `render.dart` writes one soundscape to a 16-bit WAV file under `out/`.
- `listening_set.dart` renders the listening set of `--scape` (default
  `waterfall`: defaults, each param at 0 and 1, sweeps, a 10-minute file)
  and a `README.txt` with the sign-off questions to `out/listening/<scape>/`.
- `metrics.dart` renders one soundscape in memory (default 74 s) and prints
  one `FMETRIC` line measured from `--from` (default 10 s) to 4 s before the
  end: loudness, phone-weighted loudness, energy below 500 Hz and above
  2 kHz, gap share, cracks and pops per second, crest99 (definitions in the
  design doc, "Texture metrics").
- `bench` measures the realtime factor of the full engine path for every
  soundscape, one line each, and fails when a median is below the given
  factor. The number counts only on the AOT build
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
- `dart test -t soak` runs the long-run checks (8 simulated hours per rate
  and soundscape) through `tool/soak.dart`, whose `--meter-secs <1..600>`
  (default 60) sets how much of each 600 s window is metered: the waterfall
  and Stream meter 60 s, Ocean the whole window and judges hours.

`out/` and `build/` are not committed.

## Release

Pushing a `v*` tag builds a signed Android App Bundle in GitHub Actions
(`.github/workflows/release.yml`). To release:

1. Set `version: <name>+<code>` in `apps/fiatsonus/pubspec.yaml` and merge it.
   Google Play rejects a code it has seen, so the number after `+` must go up
   with every upload.
2. Tag that commit with the same version and push the tag:

   ```sh
   git tag -m "Release 1.0.0+1" v1.0.0+1 && git push origin v1.0.0+1
   ```

   A pushed `v*` tag cannot be moved or deleted. If a run fails because of a
   secret or the network, correct that and re-run it. If the fix changes the
   repository, raise the code and push a new tag.
3. Download the `fiatsonus-<tag>-aab` artifact from the workflow run and upload
   the `.aab` to Google Play by hand.

The workflow signs with the upload key from four repository secrets:
`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS` and `KEY_PASSWORD`. A local
release build is debug-signed unless `KEYSTORE_PATH` is set; then it needs the
last three as environment variables too, and a missing or wrong key fails the
build.

The Play listing links to the privacy policy, [PRIVACY.md](PRIVACY.md).

## Design

Recipes, interfaces and decisions live in
[docs/procedural-ambient-sound-engine-design.md](docs/procedural-ambient-sound-engine-design.md).

## License

MIT. See [LICENSE](LICENSE).
