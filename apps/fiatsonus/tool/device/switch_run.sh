#!/usr/bin/env bash
# Switches soundscape while playing, screen on: plays the waterfall (default
# sliders, timer Off) for 20 s, switches to <scape> and back, and judges each
# switch by its FSWITCH line, the notification title and the foreground
# service. Checks no FSTATE line was logged between playing and the Stop, and
# after the Stop that the last FSTAT has no underruns, overlaps or faults in
# one session, the last FLEAD no underruns, and the service, the notification
# and the wake lock are gone. Prints a RESULT line and PASS.
# Usage: tool/device/switch_run.sh <outdir> <scape>
set -euo pipefail
. "$(dirname "$0")/common.sh"

[ $# -eq 2 ] || die "usage: switch_run.sh <outdir> <scape>"
target=$2
[[ $target =~ ^[a-z]+$ ]] || die "not a soundscape id: $target"
[ "$target" != waterfall ] || die "the soundscape must differ from waterfall"
out=$(outdir "$1")
require_device

# wait_log's output goes to files, not $(...): its LOG_MATCH_EPOCH must reach
# this shell for log_after_match.
a shell logcat -G 16M
a shell logcat -c
wake_unlock
start_app
# <scape> first, so both soundscapes play with their default sliders.
select_soundscape "$target"
select_soundscape waterfall
timer_off

"$DEVICE_DIR/ui_tap.sh" Play
wait_log 'FSTATE phase=playing' 15 >"$out/playing.txt"
log_after_match
playing_since=$LOG_SINCE
sleep 20

for to in "$target" waterfall; do
  if [ "$to" = waterfall ]; then from=$target; else from=waterfall; fi
  title=$(soundscape_title "$to")
  "$DEVICE_DIR/ui_tap.sh" "soundscape-$to"
  wait_log "FSWITCH from=$from to=$to phase=playing" 5 >"$out/switch_$to.txt"
  log_after_match
  sleep 5
  notification_excerpt >"$out/notification_$to.txt"
  grep -qF "android.title=String ($title)" "$out/notification_$to.txt" ||
    die "the notification is not titled $title after the switch (see notification_$to.txt)"
  service_foreground_value >"$out/foreground_$to.txt"
  service_foreground || die "the service left the foreground after the switch to $to"
  say "switched to $to"
  sleep 15
done

LOG_SINCE=$playing_since
flutter_log >"$out/during.txt"
! grep -q 'FSTATE phase=' "$out/during.txt" ||
  die "the app changed phase while switching (see during.txt)"

"$DEVICE_DIR/ui_tap.sh" Stop
wait_log 'FSTATE phase=idle' 10 >/dev/null
sleep 5
LOG_SINCE=
flutter_log >"$out/flutter.txt"
grep -F 'FSTAT v=1' "$out/flutter.txt" | tail -n 1 >"$out/fstat_end.txt" || true
grep -F 'FLEAD ' "$out/flutter.txt" | tail -n 1 >"$out/flead.txt" || true
fstat=$(cat "$out/fstat_end.txt")
flead=$(cat "$out/flead.txt")
[ -n "$fstat" ] || die "no FSTAT line after the stop (see flutter.txt)"
[ -n "$flead" ] || die "no FLEAD line after the stop (see flutter.txt)"
for want in ' underruns=0 ' ' overlaps=0 ' ' faults=0 '; do
  [[ $fstat == *"$want"* ]] || die "the last FSTAT lacks '${want# }' (see fstat_end.txt)"
done
[[ $fstat == *' sessions=1' ]] || die "the last FSTAT does not end with sessions=1 (see fstat_end.txt)"
[[ $flead == *' underruns=0 '* ]] || die "the last FLEAD lacks 'underruns=0' (see flead.txt)"
starved=$(sed -n 's/.* starved_us=\([0-9]*\) .*/\1/p' <<<"$fstat")

services_dump >"$out/services_after_stop.txt"
notification_excerpt >"$out/notification_after_stop.txt"
assert_stopped_clean

echo "RESULT switches=2 underruns=0 overlaps=0 faults=0 sessions=1 starved_us=$starved"
echo PASS
