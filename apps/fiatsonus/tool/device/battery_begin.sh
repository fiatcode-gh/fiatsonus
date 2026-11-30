#!/usr/bin/env bash
# Opens one unplugged battery session over wireless adb: checks the session's
# conditions (wireless serial, battery at least 40 %, no keyguard, Do Not
# Disturb on, media volume 6 of 15), records them, then waits for the USB
# cable to be unplugged. --check-only stops after the checks.
# Usage: tool/device/battery_begin.sh <outdir> [--check-only]
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -ge 1 ] && [ $# -le 2 ] || die "usage: battery_begin.sh <outdir> [--check-only]"
check_only=false
if [ $# -eq 2 ]; then
  [ "$2" = --check-only ] || die "unknown argument $2"
  check_only=true
fi
out=$(outdir "$1")
require_device
require_wireless_serial
require_battery_at_least 40
if keyguard_showing; then die "the keyguard is up; unlock the phone"; fi
zen=$(a shell settings get global zen_mode | tr -d '\r')
[ "$zen" != 0 ] || die "Do Not Disturb is off; turn it on"
volume=$(a shell cmd media_session volume --stream 3 --get | tr -d '\r')
volume_line=$(grep -E -m 1 'volume is [0-9]+ in range \[0\.\.[0-9]+\]' <<<"$volume" || true)
[[ $volume_line =~ volume\ is\ ([0-9]+)\ in\ range\ \[0\.\.([0-9]+)\] ]] &&
  [ "${BASH_REMATCH[1]}" = 6 ] && [ "${BASH_REMATCH[2]}" = 15 ] ||
  die "media volume is not 6 of 15: $volume"

{
  echo "serial=$SERIAL"
  echo "begin_local=$(device_local)"
  echo "battery_level=$(battery_level)"
  echo "zen_mode=$zen"
  echo "volume=$volume_line"
} >"$out/conditions.txt"
a shell dumpsys battery | tr -d '\r' >"$out/battery_begin.txt"
if $check_only; then
  say "conditions hold"
  exit 0
fi

echo "UNPLUG USB NOW. Leave the phone alone until REPLUG USB NOW."
for ((waited = 0; ; waited += 5)); do
  battery_powered || break
  [ "$waited" -lt 1800 ] || die "still powered after 30 min"
  sleep 5
done
echo "unplugged_local=$(device_local)" >>"$out/conditions.txt"
say "unplugged"
