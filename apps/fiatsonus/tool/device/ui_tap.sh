#!/usr/bin/env bash
# Taps the on-screen node whose text, content-desc or resource-id is <label>
# (Flutter's Semantics identifier reaches Android as the resource-id). The tap
# lands at the node's vertical centre and at <fraction> of its width from the
# left (default 0.5, the centre); --x 0.9 taps near a slider's right end.
# A soundscape-* label is a chip of the horizontally scrolling picker: when
# the chip is off screen or clipped at the screen edge, the row is swiped
# toward it first (ui_row_reveal in common.sh) and the screen dumped again.
# Usage: tool/device/ui_tap.sh [--x <fraction>] <label> [package]
# Exits 2 when no such node is on screen after three dumps (five for a
# soundscape-* chip).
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

width=
if [[ $label == soundscape-* ]]; then
  # `wm size` prints the physical size, then any override; the last counts.
  sizes=$(a shell wm size | tr -d '\r')
  width=$(grep -oE '[0-9]+x[0-9]+' <<<"$sizes" | tail -n 1 | cut -d x -f 1 || true)
  [[ $width =~ ^[0-9]+$ ]] || die "cannot read the screen width from 'wm size'"
fi

# swipe_row <end|start> <y>: scrolls the picker row toward its end (finger
# from 75 % to 25 % of the screen width) or its start (the other way).
swipe_row() {
  local from=$((width * 3 / 4)) to=$((width / 4))
  if [ "$1" = start ]; then
    from=$((width / 4))
    to=$((width * 3 / 4))
  fi
  a shell input swipe "$from" "$2" "$to" "$2" 300
  say "swiped the picker toward its $1 for '$label'"
  sleep 1
}

unknown_swipes=0
attempts=3
if [ -n "$width" ]; then attempts=5; fi
for ((attempt = 1; attempt <= attempts; attempt++)); do
  xml=$(a shell 'uiautomator dump /sdcard/fiatsonus_ui.xml >/dev/null 2>&1 && cat /sdcard/fiatsonus_ui.xml' | tr -d '\r' || true)
  if [ -n "$width" ]; then
    read -r reveal y <<<"$(ui_row_reveal "$label" "$width" <<<"$xml")"
    case $reveal in
      end | start)
        swipe_row "$reveal" "$y"
        continue
        ;;
      unknown)
        # The chip is not in the dump: try the row's end first, then its
        # start twice (the row may already sit at its end).
        if [ "$unknown_swipes" -lt 3 ]; then
          if [ "$unknown_swipes" -eq 0 ]; then swipe_row end "$y"; else swipe_row start "$y"; fi
          unknown_swipes=$((unknown_swipes + 1))
          continue
        fi
        ;;
    esac
  fi
  bounds=$(ui_node_bounds "$label" "$package" <<<"$xml")
  if [ -n "$bounds" ]; then
    read -r x y < <(sed -E 's/\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]/\1 \2 \3 \4/' <<<"$bounds" |
      awk -v f="$fraction" '{ printf "%d %d\n", $1 + f * ($3 - $1), ($2 + $4) / 2 }')
    a shell input tap "$x" "$y"
    say "tapped '$label' at $x,$y"
    exit 0
  fi
  if [ "$attempt" -lt "$attempts" ]; then sleep 1; fi
done
echo "ui_tap.sh: no node labelled '$label'${package:+ in $package}" >&2
exit 2
