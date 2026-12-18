#!/usr/bin/env bash
# Taps the on-screen node whose text, content-desc or resource-id is <label>
# (Flutter's Semantics identifier reaches Android as the resource-id). The tap
# lands at the node's vertical centre and at <fraction> of its width from the
# left (default 0.5, the centre); --x 0.9 taps near a slider's right end.
# A timer-*, param-* or resetParams label lives in a sheet (ui_sheet_for in
# common.sh): when it is not on screen, ui_tap opens its sheet from the
# main-screen control first and closes the sheet it opened after the tap.
# Usage: tool/device/ui_tap.sh [--x <fraction>] <label> [package]
# Exits 2 when no such node is on screen after three dumps (four for a sheet
# label), after one BACK when the sheet ui_tap opened is still on screen;
# 3 when the sheet ui_tap opened does not close.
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

sheet=$(ui_sheet_for "$label")
attempts=3
if [ -n "$sheet" ]; then attempts=4; fi
opened=false

dump() {
  a shell 'uiautomator dump /sdcard/fiatsonus_ui.xml >/dev/null 2>&1 && cat /sdcard/fiatsonus_ui.xml' | tr -d '\r' || true
}

# tap_bounds <bounds> <fraction>: taps at <fraction> of the node's width and
# its vertical centre; leaves the point in x and y.
tap_bounds() {
  read -r x y < <(sed -E 's/\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]/\1 \2 \3 \4/' <<<"$1" |
    awk -v f="$2" '{ printf "%d %d\n", $1 + f * ($3 - $1), ($2 + $4) / 2 }')
  a shell input tap "$x" "$y"
}

tapped=false
for ((attempt = 1; attempt <= attempts; attempt++)); do
  xml=$(dump)
  bounds=$(ui_node_bounds "$label" "$package" <<<"$xml")
  if [ -n "$bounds" ]; then
    tap_bounds "$bounds" "$fraction"
    say "tapped '$label' at $x,$y"
    tapped=true
    break
  fi
  if [ -n "$sheet" ] && ! $opened; then
    control=$(ui_node_bounds "$sheet" "$PKG" <<<"$xml")
    if [ -n "$control" ]; then
      tap_bounds "$control" 0.5
      opened=true
      say "opened $sheet for '$label'"
      sleep "$UI_SETTLE_S"
      continue
    fi
  fi
  if [ "$attempt" -lt "$attempts" ]; then sleep "$UI_SETTLE_S"; fi
done
$tapped || {
  # Closes the sheet ui_tap opened, but only while its marker shows the sheet
  # is on screen, so BACK never leaves the app.
  if $opened; then
    case $sheet in
      openTimer) marker=timer-0 ;;
      openAdjust) marker=resetParams ;;
    esac
    if [ -n "$(ui_node_bounds "$marker" "$PKG" <<<"$xml")" ]; then
      a shell input keyevent KEYCODE_BACK
      say "closed $sheet"
    fi
  fi
  echo "ui_tap.sh: no node labelled '$label'${package:+ in $package}" >&2
  exit 2
}
$opened || exit 0

# Closes the sheet ui_tap opened: the timer sheet closes itself on a choice;
# BACK is sent only while <label> is still on screen, so it never leaves the
# app.
back=false
for ((check = 1; check <= 3; check++)); do
  sleep "$UI_SETTLE_S"
  if [ -z "$(ui_node_bounds "$label" "$package" <<<"$(dump)")" ]; then
    say "closed $sheet"
    exit 0
  fi
  if ! $back; then
    a shell input keyevent KEYCODE_BACK
    back=true
  fi
done
echo "ui_tap.sh: the $sheet sheet did not close" >&2
exit 3
