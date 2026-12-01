#!/usr/bin/env bash
# Sets the sleep timer to 15 min from the main screen, plays, checks the
# notification reads "Waterfall" / "until <clock>", then turns the screen off
# and forces Doze (battery unplugged in software). After the countdown and the
# 60 s timer fade it judges the flutter log with timer_judge.dart, saves
# `dumpsys power`, checks the service, the notification and the wake lock are
# gone and sets the timer back to Off. Doze and the battery are restored on
# every exit. An exit before the timer is back to Off tries to set it (best
# effort), except a failed clean-stop check: that leaves the app as it is so
# the leftover service, notification or wake lock can be inspected. Exits with
# the judge's status.
# Usage: tool/device/timer_run.sh <outdir>
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -eq 1 ] || die "usage: timer_run.sh <outdir>"
out=$(outdir "$1")
require_device

restore_power() {
  a shell dumpsys deviceidle unforce >/dev/null 2>&1 || true
  a shell dumpsys battery reset >/dev/null 2>&1 || true
}

timer_reset=false
checking_clean=false
on_exit() {
  local status=$?
  restore_power
  if $checking_clean; then
    say "the app is left as it is for inspection; the sleep timer is still 15 min"
    say "reset it with the phone unlocked: FIATSONUS_SERIAL=$SERIAL $DEVICE_DIR/ui_tap.sh timer-0"
  elif ! $timer_reset; then
    (require_device && wake_unlock && start_app && timer_off) || true
  fi
  exit "$status"
}
trap on_exit EXIT

a shell logcat -G 16M
a shell logcat -c
wake_unlock
start_app
# The notification check below expects the waterfall's title.
select_soundscape waterfall
"$DEVICE_DIR/ui_tap.sh" timer-15
wait_log 'FSETTINGS saved' 10
log_after_match

"$DEVICE_DIR/ui_tap.sh" Play
wait_log 'FSTATE phase=playing' 15
# Written to a file, not captured with $(...): wait_log's LOG_MATCH_EPOCH must
# reach this shell.
wait_log 'FTIMER arm s=900 until=' 5 >"$out/arm.txt"
end_text=$(sed 's/.*until=//' "$out/arm.txt")
sleep 20
notification_excerpt >"$out/notification_playing.txt"
grep -qF "android.title=String (Waterfall)" "$out/notification_playing.txt" ||
  die "the notification is not titled Waterfall (see notification_playing.txt)"
grep -qF "android.text=String (until $end_text)" "$out/notification_playing.txt" ||
  die "the notification does not read 'until $end_text' (see notification_playing.txt)"
a shell settings get system time_12_24 | tr -d '\r' >"$out/time_12_24.txt"

# Unplug (in software) before the screen goes off: on this phone a power
# change wakes the screen, and an unplug after KEYCODE_SLEEP woke it for the
# whole run.
a shell dumpsys battery unplug
sleep 3
a shell input keyevent KEYCODE_SLEEP
for ((i = 0; i < 10; i++)); do screen_asleep && break; sleep 1; done
screen_asleep || die "the screen did not turn off"
a shell dumpsys deviceidle force-idle
a shell dumpsys deviceidle get deep | tr -d '\r' >"$out/deviceidle.txt"
[ "$(cat "$out/deviceidle.txt")" = IDLE ] ||
  die "deviceidle reads '$(cat "$out/deviceidle.txt")', not IDLE"
sleep 3
wakefulness >"$out/wakefulness_start.txt"
screen_asleep || die "the screen woke while entering Doze (see wakefulness_start.txt)"
say "screen off and forced Doze; the timer ends in 15 min, then a 60 s fade"
# 900 s countdown + 60 s fade + 60 s margin.
sleep 1020

wait_reachable 900
# The log is saved before the screen check so a failing run keeps it.
flutter_log >"$out/flutter.txt"
wakefulness >"$out/wakefulness_end.txt"
screen_asleep || die "the screen woke during the run"
status=0
dart "$DEVICE_DIR/timer_judge.dart" --seconds 900 "$out/flutter.txt" |
  tee "$out/judge.txt" || status=$?

services_dump >"$out/services_after.txt"
notification_excerpt >"$out/notification_after.txt"
a shell dumpsys power | tr -d '\r' >"$out/power_after.txt"
checking_clean=true
assert_stopped_clean
checking_clean=false
restore_power

wake_unlock
start_app
timer_off
timer_reset=true
exit "$status"
