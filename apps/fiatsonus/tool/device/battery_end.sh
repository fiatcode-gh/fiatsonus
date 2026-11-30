#!/usr/bin/env bash
# Closes a battery session: waits for the USB cable to be plugged back in,
# then installs <apk> so the phone holds a known build again.
# Usage: tool/device/battery_end.sh <session-dir> <apk>
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -eq 2 ] || die "usage: battery_end.sh <session-dir> <apk>"
[ -f "$2" ] || die "no APK at $2"
apk=$(cd "$(dirname "$2")" && pwd)/$(basename "$2")
session=$(outdir "$1")
require_device

echo "REPLUG USB NOW"
for ((waited = 0; ; waited += 5)); do
  ! battery_powered || break
  [ "$waited" -lt 1800 ] || die "still unplugged after 30 min"
  sleep 5
done
echo "replugged_local=$(device_local)" >>"$session/conditions.txt"
{
  echo "apk=$apk"
  install_checked "$apk"
} >"$session/final_install.txt"
say "the phone holds $(basename "$apk")"
