#!/usr/bin/env bash
# Plays through the app's own Play button, turns the screen off for
# <minutes>, measures, then stops from the app and checks the service and the
# notification are gone. Exits with report.dart's status.
# With --battery-run the window is the screen-off span instead: t0 60 s after
# the screen reports Asleep or Dozing, t1 after <minutes> and before anything
# wakes the screen, each with the power manager's wakefulness.txt, and the
# report judges the run's charge-counter drain (report.dart --battery-run).
# --scape <id> selects the soundscape played (default waterfall), with its
# sliders reset to their defaults.
# Usage: tool/device/screen_off_run.sh [--battery-run] [--scape <id>] <minutes> <outdir>
set -euo pipefail
. "$(dirname "$0")/common.sh"

usage="usage: screen_off_run.sh [--battery-run] [--scape <id>] <minutes> <outdir>"
battery_run=false
scape=waterfall
while [ $# -gt 0 ]; do
  case $1 in
    --battery-run)
      battery_run=true
      shift
      ;;
    --scape)
      [ $# -ge 2 ] || die "$usage"
      scape=$2
      shift 2
      ;;
    *) break ;;
  esac
done
[ $# -eq 2 ] || die "$usage"
[[ $scape =~ ^[a-z]+$ ]] || die "soundscape id must be lower-case letters"
minutes=$1
[[ $minutes =~ ^[0-9]+$ ]] && [ "$minutes" -gt 0 ] || die "minutes must be a positive integer"
out=$(outdir "$2")
require_device

# battery_snapshot <dir> [snapshot.sh args]: wakefulness.txt plus a snapshot,
# retaken whole (up to 3 times) when wireless adb drops mid-capture; it does
# drop for seconds when the phone dozes. A later snapshot only moves the window
# edge, which the report takes from the snapshot's own clock.
battery_snapshot() {
  local dir=$1 try
  shift
  for try in 1 2 3; do
    wait_reachable 900
    rm -rf "$dir"
    mkdir -p "$dir"
    if wakefulness >"$dir/wakefulness.txt" && [ -s "$dir/wakefulness.txt" ] &&
      "$DEVICE_DIR/snapshot.sh" "$dir" "$@"; then
      return 0
    fi
    say "snapshot $(basename "$dir") failed (try $try); retaking"
  done
  die "snapshot $(basename "$dir") failed 3 times"
}

a shell logcat -G 16M
a shell logcat -c
wake_unlock
start_app
select_soundscape "$scape"
timer_off
"$DEVICE_DIR/ui_tap.sh" Play
wait_log 'FSTATE phase=playing' 15
sleep 20
if $battery_run; then
  a shell input keyevent KEYCODE_SLEEP
  for ((i = 0; i < 10; i++)); do screen_asleep && break; sleep 1; done
  screen_asleep || die "the screen did not turn off"
  sleep 60
  battery_snapshot "$out/t0"
  say "screen off for $minutes min"
  sleep $((minutes * 60))
  battery_snapshot "$out/t1" --battery-stats
  report_args=(--battery-run --min-battery-window $((minutes * 60)))
else
  "$DEVICE_DIR/snapshot.sh" "$out/t0"
  a shell input keyevent KEYCODE_SLEEP
  say "screen off for $minutes min"
  sleep $((minutes * 60))
  "$DEVICE_DIR/snapshot.sh" "$out/t1"
  report_args=()
fi

status=0
dart "$DEVICE_DIR/report.dart" --t0 "$out/t0" --t1 "$out/t1" --expect-foreground "${report_args[@]}" |
  tee "$out/report.txt" || status=$?

wake_unlock
"$DEVICE_DIR/ui_tap.sh" Stop
wait_log 'FSTATE phase=idle' 10
# Saved before the assertions so a failing run keeps its evidence.
sleep 5
services_dump >"$out/services_after_stop.txt"
notification_excerpt >"$out/notification_after_stop.txt"
assert_stopped_clean
exit "$status"
