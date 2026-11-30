#!/usr/bin/env bash
# Taps the on-screen node whose text, content-desc or resource-id is <label>
# (Flutter's Semantics identifier reaches Android as the resource-id). The tap
# lands at the node's vertical centre and at <fraction> of its width from the
# left (default 0.5, the centre); --x 0.9 taps near a slider's right end.
# Usage: tool/device/ui_tap.sh [--x <fraction>] <label> [package]
# Exits 2 when no such node is on screen after three dumps.
set -euo pipefail
. "$(dirname "$0")/common.sh"

usage="usage: ui_tap.sh [--x <fraction>] <label> [package]"
fraction=0.5
if [ "${1:-}" = --x ]; then
  [ $# -ge 2 ] || die "$usage"
  fraction=$2
  shift 2
  [[ $fraction =~ ^([0-9]+(\.[0-9]*)?|\.[0-9]+)$ ]] &&
    awk -v f="$fraction" 'BEGIN { exit !(f >= 0 && f <= 1) }' ||
    die "--x must be a fraction from 0 to 1, not '$fraction'"
fi
[ $# -ge 1 ] && [ $# -le 2 ] || die "$usage"
label=$1
package=${2:-}
require_device

for attempt in 1 2 3; do
  xml=$(a shell 'uiautomator dump /sdcard/fiatsonus_ui.xml >/dev/null 2>&1 && cat /sdcard/fiatsonus_ui.xml' | tr -d '\r' || true)
  bounds=$(grep -o '<node [^>]*>' <<<"$xml" | awk -v label="$label" -v pkg="$package" '
    function attr(name,   m) {
      if (match($0, " " name "=\"[^\"]*\"")) {
        m = substr($0, RSTART + length(name) + 3, RLENGTH - length(name) - 4)
        return m
      }
      return ""
    }
    (attr("text") == label || attr("content-desc") == label || attr("resource-id") == label) &&
      (pkg == "" || attr("package") == pkg) { print attr("bounds"); exit }' || true)
  if [ -n "$bounds" ]; then
    read -r x y < <(sed -E 's/\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]/\1 \2 \3 \4/' <<<"$bounds" |
      awk -v f="$fraction" '{ printf "%d %d\n", $1 + f * ($3 - $1), ($2 + $4) / 2 }')
    a shell input tap "$x" "$y"
    say "tapped '$label' at $x,$y"
    exit 0
  fi
  if [ "$attempt" -lt 3 ]; then sleep 1; fi
done
echo "ui_tap.sh: no node labelled '$label'${package:+ in $package}" >&2
exit 2
