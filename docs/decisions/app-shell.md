# app-shell (unit 3): decisions

## Summary

Unit 3 of fiatsonus turns the debug screen into the app. One dark main screen picks the soundscape, shapes it with its sliders, resets them to the defaults and sets a sleep timer; a large Play/Stop sits at the bottom. The choices survive a restart. The sleep timer ends playback with a 60 s fade, and the notification names the soundscape and shows "until HH:MM" while a timer runs. The engine counters moved to a hidden debug page behind a long-press on the title. The engine package, the engine protocol (`start`, `stop`, `param`) and the playback behaviour of units 2–2c did not change (`git diff --stat 666b82d -- packages/` prints nothing).

The work is on `feat/app-shell` after `666b82d` (`git log --oneline 666b82d..`). `shared_preferences` 2.5.6 is the one new runtime dependency.

## Measured on the phone

The acceptance campaign ran on the vivo I2219 (Android 16) on 2026-11-30. Capsules 1–8 ran at `5f0355a`; capsule 9 failed there because of the test rig and passed at `086a80c`, which changed only `apps/fiatsonus/tool/device/timer_run.sh` (`git diff --stat 5f0355a 086a80c`). The capsules live in the local, uncommitted `.flow/evidence/<head>/`; the file named beside each number is relative to it. `playback-flow` and `stress-100` run profile builds through `drive.sh`; the others run the release APK of `release-build`.

The user-judged night check of the main screen was dropped from acceptance (contract amended 2026-12-01 with the user): host tests cover contrast, touch targets and the 393 × 780 dp fit, and `layout-dump` shows every control on the phone's screen. How the screen looks is unit 8's work.

| Capsule | Head | Result | Key numbers | File |
|---|---|---|---|---|
| `playback-flow` | `5f0355a` | PASS | `+2: All tests passed!`; `FLOW engine_rate=48000 window_s=10.785 frames=518144 frame_rate=48042.0 render=14.09 % underruns=0 overlaps=0`; last `FSTAT` `underruns=0 starved_us=0 overlaps=0 faults=0 sessions=1` | `playback-flow/console.txt` |
| `stress-100` | `5f0355a` | PASS | 100 fast taps, then ten quick replays: `+2: All tests passed!`; last `FSTAT` `underruns=0 starved_us=0 overlaps=0 faults=0 sessions=12`; foreground watch `RESULT samples=810 foreground=496 flagged=485 misses=0`, `PASS`; the repair logged `cancelling notification 1124 left after its service stopped` 4 times | `stress-100/console.txt` |
| `release-build` | `5f0355a` | PASS | APK sha256 `0664e3bbd73b60f63abd1f89e3858458b6f6ee99808a9523701b6f8febbdf72a`, 53498223 bytes; requested permissions `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS` and the app's own `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`; no `INTERNET` | `release-build/sha256.txt`, `size.txt`, `permissions.txt` |
| `layout-dump` | `5f0355a` | PASS | every script target on screen (1080 × 2408 px): `soundscape-waterfall` `[44,369][295,501]`, `timer-0` … `timer-180` from `[44,611]` to `[831,875]`, `param-height` … `param-distance` from `[286,919]` to `[1036,1447]`, `resetParams` `[44,1447][407,1579]`, `playStop` `[44,2117][1036,2315]` | `layout-dump/ui.xml` |
| `screen-off-10min` | `5f0355a` | PASS | `wall_s=602.790`, `underruns=0`, `starved_us=0`, `overlaps=0`, `faults=0`, `af_underruns=0`, `deficit_ms=-26.7`, `foreground=true`; `render_ratio_pct=15.94` (`CPU MISS … limit_pct=5.00`, a diagnostic since unit 2c), `process_cpu_pct=18.27`; after Stop `service and notification gone; wake lock released`, no notification listed | `screen-off-10min/report.txt`, `console.txt`, `notification_after_stop.txt` (empty) |
| `notification-stop` | `5f0355a` | PASS | Stop from the notification: `FSTATE phase=idle`, `service and notification gone; wake lock released`; the service record `startRequested=false` | `notification-stop/console.txt`, `notification.txt` (empty), `services.txt` line 34 |
| `stop-loop` | `5f0355a` | PASS | `PASS mode=inapp stops=20 leftovers=0 services=0 wake_locks=0 repaired=3`; `PASS mode=notif stops=10 leftovers=0 services=0 wake_locks=0 repaired=1` | `stop-loop/inapp.console.txt`, `notif.console.txt` |
| `settings-restart` | `5f0355a` | PASS | before: `FSETTINGS loaded {"v":1,"soundscape":"waterfall","timerMinutes":0,"params":{"waterfall":{"height":0.5,"spray":0.4,"width":0.7,"distance":0.4}}}`; after the timer-30 and height taps, saved and, after a force stop and relaunch, loaded the same `{"v":1,"soundscape":"waterfall","timerMinutes":30,"params":{"waterfall":{"height":0.9854368932038834,"spray":0.4,"width":0.7,"distance":0.4}}}`; no `FSTATE` line within 10 s of the launch; the service bound but never started in the foreground (`startForegroundCount=0`) | `settings-restart/before.txt`, `saved.txt`, `loaded.txt`, `after_launch.txt`, `services.txt` line 30 |
| `timer-screen-off` | `5f0355a` | FAIL (rig) | `timer_run.sh: the screen woke during the run`; `mWakefulness=Awake` at the end | `timer-screen-off/console.txt`, `wakefulness_end.txt` |
| `timer-screen-off` | `086a80c` | PASS | `RESULT timer_s=900 until=17:41 countdown_s=900.002 stop_lag_s=0.000 fade_s=60.607 underruns=0 overlaps=0 faults=0 sessions=1`, `PASS`; `FTIMER arm s=900 until=17:41`; forced Doze (`IDLE`); `mWakefulness=Asleep` at start and end; notification `android.title=String (Waterfall)`, `android.text=String (until 17:41)` with the phone on 24 h; afterwards no notification listed, the service record `startRequested=false`, `Wake Locks: size=0` | `timer-screen-off/judge.txt`, `arm.txt`, `deviceidle.txt`, `wakefulness_start.txt`, `wakefulness_end.txt`, `notification_playing.txt`, `time_12_24.txt`, `notification_after.txt` (empty), `services_after.txt` line 34, `power_after.txt` line 209 |

- `countdown_s` is `FTIMER end` minus `FTIMER arm` (1796035272.126 − 1796034372.124, derived), `fade_s` is `FSTATE phase=idle` minus `FTIMER end` (1796035332.733 − 1796035272.126, derived), both from `timer-screen-off/flutter.txt` at `086a80c`.
- `playStop` is 198 px tall, 72 dp at the vivo's 2.75 density (derived from its bounds and 440 dpi).
- The height 0.9854368932038834 comes from the script's tap at 0.9 of the slider's width, not from a drag.

## Decisions and why

- **A1 — The sleep timer lives in `PlaybackHandler` on the UI isolate.** One Dart `Timer` from an injected `Clock`, armed when playback starts and never re-armed by a focus gain. The handler already owns the phases and the stop rules. The UI isolate stays alive with the screen off, and the foreground service's partial wake lock keeps the CPU awake for the whole countdown, interruptions included (`playing` stays true); `timer-screen-off` proves it under forced Doze.
- **A2 — Choice and countdown are separate.** The choice (Off or a duration) is a remembered setting; a countdown exists only while playing or interrupted. Play arms a fresh countdown from the choice; a change while playing or interrupted re-arms from now, Off cancels; a change while idle only stores the choice. Every end of playback cancels the countdown and keeps the choice, so a set timer counts from the next Play and the last choice survives a restart.
- **A3 — The timer ends like a stop.** From playing, the engine gets `stop` with `kTimerFade` (60 s), then the normal stop path takes down the service, the notification and the wake lock. From interrupted it takes the normal stop path at once and never waits for the interruption. A user stop, a pause or a focus loss during the 60 s fade sends the normal short fade, so a notification Stop never waits up to 60 s; Play during the fade resumes and arms a fresh countdown.
- **A4 — The media item is published only while in the foreground.** At construction, right after playback starts and by a timer change while playing or interrupted; never at stop, at the finish, from the picker or from a timer change while idle. `audio_service` 0.18.19 posts the notification again on any metadata change after the service left the foreground.
- **A5 — The notification text is `MediaItem.artist`.** Title `soundscapeName(<id>)`, text `until HH:MM` or nothing. The 12/24-hour format is read from the phone when the item is published, minutes truncated, so the text never needs a per-minute update.
- **A6 — One JSON string under one key.** `SharedPreferencesAsync`, key `settings`, `{"v":1,…}` with every catalog soundscape and param in catalog order. Storage is untrusted input: decoding never throws and falls back field by field (defaults, first catalog id, Off, dropped unknown ids, clamped values).
- **A7 — One write per user action.** Picker change, slider `onChangeEnd` (drag end, tap and accessibility steps all call it), reset and timer chip; never per drag frame. Writes run one at a time in order; a failed write is logged and ignored.
- **A8 — Seams for host tests.** `SettingsStore` (`PreferencesSettingsStore` on the phone, a fake on the host), `Clock` (`SystemClock`, a fake clock) and a `use24HourFormat` callback. The preferences adapter is two calls and is proven on the phone by `settings-restart`, not on the host.
- **A9 — `SettingsController` owns the selection and the slider values.** `PlaybackHandler` owns the playing soundscape and the timer choice; every change goes through the controller, which calls the handler and writes. The handler accepts a new soundscape only while idle with no start wanted, so the engine is never asked to stop a soundscape it did not start. At construction and on each accepted choice the controller sends every param to the engine, so the engine's targets match the sliders before Play.
- **A10 — Dark-only Material 3 with its tokens in one file.** Colour roles, text styles, spacing and sizes live only in `lib/src/ui/app_theme.dart` (`ColorScheme.fromSeed` with seed `0xFF2F6F7E`, dark). One scrolling main screen with Play/Stop pinned in `Scaffold.bottomNavigationBar` under a status line, so the main control never scrolls away. The Android launch and normal window themes are black, so the app never flashes white.
- **A11 — The scripts keep their labels.** The main control still reads `Play`/`Stop` for `ui_tap.sh`; new targets carry `Semantics(identifier:)`, which Android shows as `resource-id`. The integration tests open the debug page by long-pressing `appTitle` and then use the old keys `playStop`, `phase`, `stats`, `error`.
- **A12 — New log lines for the device judges.** `FTIMER arm s=<seconds> until=<clock text>`, `FTIMER cancel`, `FTIMER end`, `FSETTINGS loaded <json>`, `FSETTINGS saved <json>`, `FSETTINGS read failed: <error type>`, `FSETTINGS write failed: <error type>`; release builds reach logcat through `logLine`, like `FSTATE`.
- **A13 — The last error is cleared when playback reaches `playing`.** The main screen shows the error to the user, and unit 2 never cleared it.

## Rejected alternatives

- The timer in the engine isolate: it would need a new message, and the engine protocol stays `start`, `stop`, `param`; the handler already owns the phases and the stop path.
- Android `AlarmManager`: native code and, for an exact alarm, a special permission, for what one Dart timer under the foreground service's wake lock already does.
- A per-minute notification update: needless work with the screen off; the end time does not change.
- `displaySubtitle` without `displayTitle`: Android ignores it.
- Publishing the media item at stop or while idle: it posts the notification again after the service left the foreground (the unit-2 leftover).
- Storing every slider frame: a write per drag frame for no gain.
- One preferences key per value: no atomic snapshot and a key schema that grows with every soundscape; one JSON string decodes in one place.
- The legacy `SharedPreferences` API: the package steers new code to `SharedPreferencesAsync`, which keeps no cache and awaits the platform on every read and write.
- A short test-only timer through `--dart-define`: a release build would no longer be what users get; the device run uses the real 15-minute choice.
- A dropdown picker: one more tap, and chips show every choice at once.
- Play/Stop inside the scrolling list: it can scroll off the screen.
- Reading the keys from the debug page only on the device: the main screen's targets get identifiers, so the scripts tap the screen people use.

## Traps

- **`audio_service` keeps `notificationCreated` true** after the first foreground start, and `setMetadata` always posts notification 1124: any media-item change after the service left the foreground brings a non-foreground notification back. Hence A4.
- **Android ignores `displaySubtitle` without `displayTitle`.** The "until" text goes through `artist`.
- **`Semantics(identifier:)` needs `container: true`** to reach the chip's or slider's own node; without it `ui_tap.sh` finds no `resource-id`.
- **The slider's `onChangeEnd` also fires for accessibility increase and decrease**, not only for a drag end, so those steps are written too.
- **A stored timer choice changes every later device run.** The scripts that play set the timer to Off first; `timer_run.sh` and `settings_check.sh` set it back to Off on every exit, and `settings_check.sh` also resets the sliders.
- **`dumpsys battery unplug` and `deviceidle force-idle` outlive the script.** They must be undone on every exit; `timer-screen-off` saves the state before and after (`restore_before.txt`, `restore_after.txt`: `ACTIVE`, `AC powered: true` both times at `086a80c`).
- **On the vivo, a power change wakes the screen.** The software unplug ran after `KEYCODE_SLEEP` and turned the screen back on: capsule 9 failed with `timer_run.sh: the screen woke during the run` at `5f0355a`. `086a80c` unplugs before the screen goes off and checks the screen is still off after forced Doze; the rerun shows `mWakefulness=Asleep` at start and end.
- **The leftover-notification race still happens.** The repair from unit 2 (cancel notification 1124 once its foreground flag is gone) covered it every time: `repaired=3` of 20 in-app stops and `repaired=1` of 10 notification stops, 4 repair lines in `stress-100` and 1 in `playback-flow`, with zero leftovers.
- **The integration tests open the debug page first.** The keys `phase`, `stats` and `error` live there now; a test that skips the long-press on `appTitle` finds nothing.
- **SoLoud's pan law costs 3 dB.** A voice played at the default pan 0 gets ×cos(π/4) ≈ 0.707 on each channel (`soloud_core_voiceops.cpp`, `setVoicePan_internal`), so until 2026-12-17 every soundscape reached the phone about 3 dB below the engine's −20 LUFS. `SoloudPullSink.start` now plays the stream paused, sets `setPanAbsolute(handle, 1, 1)` (as SoLoud's own `playBackground` does) and then unpauses. The engine's limiter keeps the output under −1 dBFS, so SoLoud's hard clip at ±1 is never reached.

## Open

- A Doze-delayed countdown during a very long interruption is reasoned (the foreground service's wake lock), not measured; the phone proved the countdown only while playing under forced Doze.
- A change of the system clock moves only the shown end time, not the countdown.
- `PreferencesSettingsStore` has no host test; `settings-restart` covers it on the phone.
- The "until" text was checked with the phone on 24 h only (`time_12_24.txt`: `24`); the 12-hour form is proven on the host.
- Switching soundscape while playing waits for unit 4.
- The app name, the icon and the distinct visual design wait for unit 8.
