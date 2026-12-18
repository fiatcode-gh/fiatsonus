# Sourced by the device scripts: the phone, the package and shared helpers.
# shellcheck shell=bash

SERIAL=${FIATSONUS_SERIAL:-10DF1Q03JJ000HK}
PKG=dev.fiatcode.fiatsonus
DEVICE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
APP_DIR=$(cd "$DEVICE_DIR/../.." && pwd)

a() { adb -s "$SERIAL" "$@"; }

die() {
  echo "$(basename "$0"): $*" >&2
  exit 1
}

say() { echo "[$(date +%H:%M:%S)] $*"; }

require_device() {
  [ "$(adb -s "$SERIAL" get-state 2>/dev/null || true)" = device ] ||
    die "device $SERIAL is not connected"
}

# Pipelines below capture the dump first: `grep -q` quitting early would
# SIGPIPE adb and, under pipefail, turn a match into a failure.
keyguard_showing() {
  local dump
  dump=$(a shell dumpsys window)
  grep -q 'isKeyguardShowing=true' <<<"$dump"
}

# Seconds wake_unlock waits for someone to unlock a phone whose keyguard
# needs a PIN.
UNLOCK_WAIT_S=${FIATSONUS_UNLOCK_WAIT_S:-180}

wake_unlock() {
  local waited=0
  a shell input keyevent KEYCODE_WAKEUP
  a shell wm dismiss-keyguard
  sleep 1
  keyguard_showing || return 0
  echo "UNLOCK THE PHONE NOW: waiting up to $UNLOCK_WAIT_S s"
  while [ "$waited" -lt "$UNLOCK_WAIT_S" ]; do
    sleep 2
    waited=$((waited + 2))
    a shell input keyevent KEYCODE_WAKEUP
    keyguard_showing || return 0
  done
  die "unlock the phone"
}

# ui_node_bounds <label> [package]: reads a uiautomator dump on stdin and
# prints the bounds of the first node whose text, content-desc or resource-id
# is <label> (and whose package is [package], when given); nothing if none.
# Flutter's Semantics identifier reaches Android as the resource-id.
ui_node_bounds() {
  grep -o '<node [^>]*>' | awk -v label="$1" -v pkg="${2:-}" '
    function attr(name) {
      if (match($0, " " name "=\"[^\"]*\"")) {
        return substr($0, RSTART + length(name) + 3, RLENGTH - length(name) - 4)
      }
      return ""
    }
    (attr("text") == label || attr("content-desc") == label || attr("resource-id") == label) &&
      (pkg == "" || attr("package") == pkg) { print attr("bounds"); exit }' || true
}

# The narrowest picker chip, in px, that ui_tap.sh taps without scrolling the
# row first: a chip at the row's edge shows only its visible part.
UI_MIN_CHIP_PX=96

# ui_row_reveal <label> <screen width px>: reads a uiautomator dump on stdin
# and says how to bring the picker chip <label> on screen. Prints `none` when
# the chip is at least UI_MIN_CHIP_PX wide; `end <y>` when it is narrower and
# right of the screen centre (swipe the row toward its end); `start <y>` when
# narrower and left of it; `unknown <y>` when it is absent but other
# soundscape-* chips are there; `norow` when no soundscape-* node is. <y> is
# the vertical centre of the first soundscape-* node.
ui_row_reveal() {
  grep -o '<node [^>]*>' | awk -v label="$1" -v width="$2" -v min="$UI_MIN_CHIP_PX" '
    function attr(name) {
      if (match($0, " " name "=\"[^\"]*\"")) {
        return substr($0, RSTART + length(name) + 3, RLENGTH - length(name) - 4)
      }
      return ""
    }
    # Sets b[1..4] to x1 y1 x2 y2 of the node.
    function bounds(   s) {
      s = attr("bounds")
      gsub(/[^0-9]+/, " ", s)
      split(substr(s, 2), b, " ")
    }
    index(attr("resource-id"), "soundscape-") == 1 && row == "" {
      bounds()
      row = int((b[2] + b[4]) / 2)
    }
    !found && (attr("text") == label || attr("content-desc") == label || attr("resource-id") == label) {
      bounds()
      found = 1
      x1 = b[1]; x2 = b[3]
    }
    END {
      if (found) {
        if (x2 - x1 >= min) print "none"
        else if ((x1 + x2) / 2 > width / 2) print "end " row
        else print "start " row
      } else if (row != "") print "unknown " row
      else print "norow"
    }' || true
}

# Device wall clock in seconds with a fraction, the format of `logcat -v epoch`.
device_epoch() { a shell 'echo $EPOCHREALTIME' | tr -d '\r'; }

# wait_log only sees lines at or after LOG_SINCE. mark_log moves it to now;
# a script's own `logcat -c` also counts as its start.
LOG_SINCE=
mark_log() { LOG_SINCE=$(device_epoch); }

# Prints the flutter log lines since LOG_SINCE.
flutter_log() {
  if [ -n "$LOG_SINCE" ]; then
    a shell logcat -d -v epoch -T "$LOG_SINCE" -s flutter:I | tr -d '\r'
  else
    a shell logcat -d -v epoch -s flutter:I | tr -d '\r'
  fi
}

# wait_log <pattern> <seconds>: polls once a second for a flutter line matching
# the extended regex <pattern>; prints the first match. The matched line's
# epoch is left in LOG_MATCH_EPOCH so a caller can wait for what follows it.
LOG_MATCH_EPOCH=
wait_log() {
  local pattern=$1 seconds=$2 line i
  for ((i = 0; i <= seconds; i++)); do
    line=$(flutter_log | grep -E -m 1 -- "$pattern" || true)
    if [ -n "$line" ]; then
      LOG_MATCH_EPOCH=$(awk '{print $1}' <<<"$line")
      echo "$line"
      return 0
    fi
    sleep 1
  done
  die "no log line matching '$pattern' within ${seconds}s"
}

# Force-stops and starts the app, then checks its process reaches logcat.
# This vivo sometimes drops every main-buffer line of a freshly started app
# process (its events-buffer lines still appear); the scripts read FSTAT and
# FSTATE from logcat, so such a process is restarted, up to three times.
start_app() {
  local attempt pid i
  for attempt in 1 2 3; do
    a shell am force-stop "$PKG"
    a shell am start -W -n "$PKG/.MainActivity" >/dev/null
    pid=$(a shell pidof "$PKG" | tr -d '\r')
    for ((i = 0; i < 10; i++)); do
      if [ -n "$(a shell logcat -d --pid "$pid" -s flutter:I | tr -d '\r' | grep -F ' flutter ' || true)" ]; then
        sleep 2
        return 0
      fi
      sleep 1
    done
    say "pid $pid wrote nothing to logcat; restarting ($attempt/3)"
  done
  die "logcat shows no lines from the app; FSTAT cannot be read"
}

# Moves LOG_SINCE just past the last wait_log match.
log_after_match() {
  LOG_SINCE=$(awk -v t="$LOG_MATCH_EPOCH" 'BEGIN { printf "%.3f", t + 0.001 }')
}

# Sets the sleep timer to Off from the main screen and waits for the write.
# The choice is stored, so a run that plays must not inherit an earlier one.
timer_off() {
  mark_log &&
    "$DEVICE_DIR/ui_tap.sh" timer-0 &&
    wait_log 'FSETTINGS saved .*"timerMinutes":0[,}]' 10 >/dev/null &&
    log_after_match &&
    say "sleep timer set to Off"
}

# select_soundscape <id>: selects soundscape <id> from the main screen unless
# it is already the stored one, then resets its sliders to their defaults.
# Like the timer, the selection and each soundscape's sliders are stored, so a
# run must not inherit an earlier run's choice. The current selection is the
# last FSETTINGS loaded/saved line of the whole log (waited for up to 10 s,
# since a fresh launch logs it shortly after its first line). Leaves LOG_SINCE
# just past the last match.
select_soundscape() {
  local id=$1 last i
  for ((i = 0; i <= 10; i++)); do
    last=$(a shell logcat -d -v epoch -s flutter:I | tr -d '\r' |
      grep -E 'FSETTINGS (loaded|saved) ' | tail -n 1 || true)
    [ -n "$last" ] && break
    sleep 1
  done
  [ -n "$last" ] || die "no FSETTINGS loaded/saved line; the stored soundscape is unknown"
  if [[ $last != *"\"soundscape\":\"$id\""* ]]; then
    mark_log || return
    "$DEVICE_DIR/ui_tap.sh" "soundscape-$id" || return
    wait_log "FSETTINGS saved .*\"soundscape\":\"$id\"" 10 >/dev/null || return
    log_after_match || return
  fi
  mark_log || return
  "$DEVICE_DIR/ui_tap.sh" resetParams || return
  wait_log 'FSETTINGS saved' 10 >/dev/null || return
  log_after_match || return
  say "soundscape $id selected with default sliders"
}

# soundscape_title <id>: the notification title of soundscape <id>, as the
# app's soundscape_names.dart names it.
soundscape_title() {
  case $1 in
    waterfall) echo Waterfall ;;
    ocean) echo Ocean ;;
    stream) echo Stream ;;
    forest) echo Forest ;;
    city) echo City ;;
    *) die "no title for soundscape $1" ;;
  esac
}

services_dump() { a shell dumpsys activity services "$PKG" | tr -d '\r'; }

# Whether the app's AudioService is a started foreground service.
service_foreground() {
  services_dump | awk '
    /^[[:space:]]*\* ServiceRecord\{/ { in_svc = ($0 ~ /AudioService[[:space:]}]/); next }
    /^ {0,2}[^ ]/ { in_svc = 0 }
    in_svc && /(^|[[:space:]])isForeground=true([[:space:]]|$)/ { found = 1 }
    END { exit !found }'
}

# Whether the app's AudioService is still started or in the foreground.
# A bound-only record does not count: the activity's MediaBrowser binds the
# service from launch, before any play, so the record outlives every stop.
service_present() {
  services_dump | awk '
    /^[[:space:]]*\* ServiceRecord\{/ { in_svc = ($0 ~ /AudioService[[:space:]}]/); next }
    /^ {0,2}[^ ]/ { in_svc = 0 }
    in_svc && /(^|[[:space:]])(isForeground|startRequested)=true([[:space:]]|$)/ { found = 1 }
    END { exit !found }'
}

# The isForeground= value of the AudioService record ("none" without one).
service_foreground_value() {
  services_dump | awk '
    /^[[:space:]]*\* ServiceRecord\{/ { in_svc = ($0 ~ /AudioService[[:space:]}]/); next }
    /^ {0,2}[^ ]/ { in_svc = 0 }
    in_svc && match($0, /(^|[[:space:]])isForeground=[a-z]+/) {
      value = substr($0, RSTART, RLENGTH); sub(/^[[:space:]]*/, "", value)
    }
    END { print (value == "" ? "isForeground=none" : value) }'
}

notification_dump() { a shell dumpsys notification --noredact | tr -d '\r'; }

# The NotificationRecord blocks of $PKG in the posted "Notification List"
# (records start at four spaces; their details are indented deeper).
notification_excerpt() {
  notification_dump | awk -v pkg="pkg=$PKG " '
    /^  Notification List:/ { in_list = 1; next }
    in_list && /^ {0,2}[^ ]/ { in_list = 0 }
    !in_list { show = 0; next }
    /^    [^ ]/ { show = (/NotificationRecord\(/ && index($0, pkg) > 0) }
    show'
}

# Whether a posted notification of $PKG exists.
notification_present() {
  [ -n "$(notification_excerpt)" ]
}

# Waits up to <seconds> for a predicate to become false.
wait_gone() {
  local what=$1 seconds=$2 i
  for ((i = 0; i < seconds; i++)); do
    "$what" || return 0
    sleep 1
  done
  ! "$what"
}

# Whether the "Wake Locks:" section of `dumpsys power` (the locks held now,
# not the wake lock logs further down) holds audio_service's lock.
audio_wake_lock_held() {
  a shell dumpsys power | tr -d '\r' |
    awk -v tag="'com.ryanheise.audioservice.AudioService'" '
      /^Wake Locks: size=/ { in_locks = 1; next }
      in_locks && /^$/ { in_locks = 0 }
      in_locks && index($0, tag) { found = 1 }
      END { exit !found }'
}

# Asserts the service, the notification of $PKG and audio_service's wake lock
# are all gone.
assert_stopped_clean() {
  wait_gone service_present 5 || die "the service is still started or in the foreground after stop"
  wait_gone notification_present 5 || die "a notification of $PKG remains after stop"
  wait_gone audio_wake_lock_held 5 || die "audio_service's wake lock is still held after stop"
  say "service and notification gone; wake lock released"
}

# install_apk <apk>: Play's developer verification rejects adb installs
# (INSTALL_FAILED_VERIFICATION_FAILURE) unless someone touched the phone
# recently. Retries once a minute for up to 30 minutes so the user can.
install_apk() {
  local apk=$1 attempt
  echo "TOUCH THE PHONE NOW: installing $(basename "$apk")"
  for attempt in $(seq 1 30); do
    wake_unlock
    if a install -r "$apk"; then return 0; fi
    [ "$attempt" -lt 30 ] || die "install failed $attempt times"
    say "install failed; touch the phone. Retrying in 60s"
    sleep 60
  done
}

# Resolves <dir> to an absolute path and creates it.
outdir() {
  mkdir -p "$1"
  (cd "$1" && pwd)
}

# The battery level in percent from `dumpsys battery`.
battery_level() {
  local dump
  dump=$(a shell dumpsys battery | tr -d '\r')
  awk '$1 == "level:" { print $2; exit }' <<<"$dump"
}

require_battery_at_least() {
  local pct=$1 level
  level=$(battery_level)
  [[ $level =~ ^[0-9]+$ ]] || die "cannot read the battery level"
  [ "$level" -ge "$pct" ] || die "battery at $level %, charge it to at least $pct %"
}

# Whether any power source (AC, USB, wireless, dock) powers the phone.
battery_powered() {
  local dump
  dump=$(a shell dumpsys battery | tr -d '\r')
  grep -Eq '^[[:space:]]*(AC|USB|Wireless|Dock) powered: true[[:space:]]*$' <<<"$dump"
}

# The first mWakefulness= line of `dumpsys power`.
wakefulness() {
  local dump
  dump=$(a shell dumpsys power | tr -d '\r')
  grep -m 1 'mWakefulness=' <<<"$dump" || true
}

# Whether the screen is off: wakefulness Asleep or Dozing.
screen_asleep() {
  grep -Eq 'mWakefulness=(Asleep|Dozing)([[:space:]]|$)' <<<"$(wakefulness)"
}

# wait_reachable <seconds>: polls every 10 s until adb sees the phone again
# (wireless adb may drop while the phone dozes).
wait_reachable() {
  local seconds=$1 waited=0
  until [ "$(adb -s "$SERIAL" get-state 2>/dev/null || true)" = device ]; do
    [ "$waited" -lt "$seconds" ] || die "phone $SERIAL unreachable for $seconds s"
    sleep 10
    waited=$((waited + 10))
  done
}

require_wireless_serial() {
  [[ $SERIAL == *_adb-tls-connect._tcp* || $SERIAL == *:* ]] ||
    die "FIATSONUS_SERIAL=$SERIAL is not a wireless adb serial; set it to the name 'adb devices' lists for wireless debugging"
}

# The phone's local clock, the clock of batterystats history stamps.
device_local() { a shell "date '+%Y-%m-%d %H:%M:%S'" | tr -d '\r'; }

# The sha256 of the installed APK of $PKG, computed on the phone.
installed_apk_sha256() {
  local paths path
  paths=$(a shell pm path "$PKG" | tr -d '\r')
  path=$(awk 'NR == 1 { sub(/^package:/, ""); print }' <<<"$paths")
  [ -n "$path" ] || die "$PKG is not installed"
  a shell sha256sum "$path" | tr -d '\r' | awk '{ print $1 }'
}

# install_checked <apk>: installs <apk>, grants the notification permission
# and checks the phone holds exactly that file. Prints only the two hash
# lines on stdout (the install's own output goes to stderr) so callers can
# record them.
install_checked() {
  local apk=$1 host dev
  install_apk "$apk" >&2
  a shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS >&2
  host=$(sha256sum "$apk" | awk '{ print $1 }')
  dev=$(installed_apk_sha256)
  [ "$dev" = "$host" ] || die "installed APK $dev is not $apk ($host)"
  echo "apk_sha256=$host"
  echo "device_apk_sha256=$dev"
}
