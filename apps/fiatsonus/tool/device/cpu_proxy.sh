#!/usr/bin/env bash
# The battery proxy for a new soundscape: installs <apk>, checks the phone
# holds it, then runs screen_off_run.sh for 10 min with the waterfall and 10
# min with Ocean in one session (no software unplug) and compares their
# render_ratio_pct. Writes <outdir>/proxy.txt and prints it: the two ratios,
# ocean / waterfall to 3 decimals, the 1.50 limit and PASS, or FAIL when the
# ratio is above the limit (then the battery session decides, plan task 11).
# A failing screen-off run ends the script with its status.
# Usage: tool/device/cpu_proxy.sh <apk> <outdir>
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -eq 2 ] || die "usage: cpu_proxy.sh <apk> <outdir>"
[ -f "$1" ] || die "no APK at $1"
apk=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
out=$(outdir "$2")
require_device

install_checked "$apk" | tee "$out/install.txt"

for scape in waterfall ocean; do
  status=0
  "$DEVICE_DIR/screen_off_run.sh" --scape "$scape" 10 "$out/$scape" 2>&1 |
    tee "$out/$scape.log" || status=$?
  [ "$status" -eq 0 ] || die "the $scape screen-off run failed with status $status (see $scape.log)"
done

# render_ratio_pct <scape>: the value of the run's RESULT render_ratio_pct line.
render_ratio_pct() {
  local value
  value=$(sed -n 's/^RESULT render_ratio_pct=//p' "$out/$1/report.txt" | tail -n 1)
  [[ $value =~ ^[0-9]+(\.[0-9]+)?$ ]] ||
    die "no RESULT render_ratio_pct= in $1/report.txt"
  echo "$value"
}
waterfall_pct=$(render_ratio_pct waterfall)
ocean_pct=$(render_ratio_pct ocean)
ratio=$(awk -v o="$ocean_pct" -v w="$waterfall_pct" 'BEGIN { printf "%.3f", o / w }')
if awk -v r="$ratio" 'BEGIN { exit !(r <= 1.5) }'; then verdict=PASS; else verdict=FAIL; fi

{
  echo "RESULT waterfall_render_ratio_pct=$waterfall_pct"
  echo "RESULT ocean_render_ratio_pct=$ocean_pct"
  echo "RESULT ratio=$ratio"
  echo "RESULT limit=1.50"
  if [ "$verdict" = PASS ]; then
    echo PASS
  else
    echo "FAIL ratio above 1.50: run the battery session (plan task 11)"
  fi
} | tee "$out/proxy.txt"
[ "$verdict" = PASS ]
