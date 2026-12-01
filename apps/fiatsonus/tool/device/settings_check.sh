#!/usr/bin/env bash
# Changes the sleep timer to 30 min and the waterfall's height from the main
# screen, force-stops and relaunches the app, and checks the settings it loads
# are the ones it saved, that it does not start playing on its own and that no
# service is started. Then resets the sliders and sets the timer back to Off,
# which an early exit also tries (best effort).
# Usage: tool/device/settings_check.sh <outdir>
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -eq 1 ] || die "usage: settings_check.sh <outdir>"
out=$(outdir "$1")
require_device

restore_defaults() {
  mark_log &&
    "$DEVICE_DIR/ui_tap.sh" resetParams &&
    wait_log 'FSETTINGS saved' 10 >/dev/null &&
    timer_off
}
restored=false
on_exit() {
  local status=$?
  if ! $restored; then (require_device && restore_defaults) || true; fi
  exit "$status"
}
trap on_exit EXIT

# wait_log's output goes to files, not $(...): its LOG_MATCH_EPOCH must reach
# this shell for log_after_match.
a shell logcat -G 16M
a shell logcat -c
wake_unlock
start_app
wait_log 'FSETTINGS loaded' 10 >"$out/before.txt"
log_after_match
before=$(sed 's/.*FSETTINGS loaded //' "$out/before.txt")
# The slider changed below is the waterfall's.
select_soundscape waterfall

"$DEVICE_DIR/ui_tap.sh" timer-30
wait_log 'FSETTINGS saved' 10 >/dev/null
log_after_match
"$DEVICE_DIR/ui_tap.sh" --x 0.9 param-height
wait_log 'FSETTINGS saved' 10 >"$out/saved_line.txt"
log_after_match
saved=$(sed 's/.*FSETTINGS saved //' "$out/saved_line.txt")
echo "$saved" >"$out/saved.txt"
grep -qF '"timerMinutes":30' <<<"$saved" || die "the saved settings do not hold the 30 min timer"
[ "$saved" != "$before" ] || die "the saved settings equal the loaded ones"

mark_log
start_app
wait_log 'FSETTINGS loaded' 10 >"$out/loaded_line.txt"
loaded=$(sed 's/.*FSETTINGS loaded //' "$out/loaded_line.txt")
echo "$loaded" >"$out/loaded.txt"
[ "$loaded" = "$saved" ] || die "settings did not survive the restart"

sleep 10
flutter_log >"$out/after_launch.txt"
! grep -q 'FSTATE phase=' "$out/after_launch.txt" || die "the app changed phase after launch (auto-play?)"
services_dump >"$out/services.txt"
! service_present || die "the service is started after launch"

restore_defaults
restored=true
say PASS
