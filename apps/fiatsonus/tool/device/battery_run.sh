#!/usr/bin/env bash
# One run of a battery session: installs <apk>, checks the phone holds it,
# then plays with the screen off for <minutes> and judges the run's window
# (screen_off_run.sh --battery-run). Writes <session>/run<n>-<variant>/ and
# exits with the run's status. The plug is not checked here: the report
# judges each window, so a plugged rehearsal uses the same script.
# Usage: tool/device/battery_run.sh <session-dir> <minutes> <A|S|B> <apk>
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -eq 4 ] || die "usage: battery_run.sh <session-dir> <minutes> <A|S|B> <apk>"
minutes=$2
variant=$3
[[ $minutes =~ ^[0-9]+$ ]] && [ "$minutes" -gt 0 ] || die "minutes must be a positive integer"
[[ $variant =~ ^[ASB]$ ]] || die "variant must be A, S or B"
[ -f "$4" ] || die "no APK at $4"
apk=$(cd "$(dirname "$4")" && pwd)/$(basename "$4")
session=$(outdir "$1")
require_device
require_wireless_serial

n=$(find "$session" -mindepth 1 -maxdepth 1 -type d -name 'run*' | wc -l)
run="$session/run$((n + 1))-$variant"
mkdir -p "$run"
{
  echo "variant=$variant"
  echo "minutes=$minutes"
  echo "apk=$apk"
} >"$run/run.txt"
install_checked "$apk" | tee -a "$run/run.txt"

status=0
"$DEVICE_DIR/screen_off_run.sh" --battery-run "$minutes" "$run" 2>&1 | tee "$run/run.log" || status=$?
echo "exit=$status" >>"$run/run.txt"
say "$(basename "$run") exited $status"
exit "$status"
