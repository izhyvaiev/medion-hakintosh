#!/bin/bash
# Does the screen keep the brightness you chose, also through a sleep? About 2 minutes:
#   sudo bash ~/medion/brightness.sh
export LC_ALL=C; [ "$(uname -s)" = Darwin ] && [ "$(id -u)" = 0 ] || { echo "Please run in macOS with sudo"; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; O=$H/results/bright-$(date +%H%M%S).txt; W=${WATCH:-45}; CAF=; BAD=
say() { echo "$*" | tee -a "$O"; }
get() { sysctl -n debug.$1 2>/dev/null; }
f() { sysctl -n machdep.x1e_sleep | tr ' ' '\n' | sed -n "s/^$1=//p" | head -1; }
trap 'sysctl debug.x1e_sleep_max=0 >/dev/null 2>&1; [ -n "$CAF" ] && kill $CAF 2>/dev/null; chmod a+r "$O" 2>/dev/null; sync' EXIT; trap 'say interrupted; exit 1' INT TERM HUP
{ date; sysctl kern.uuid kern.boottime; } >> "$O"; A=$(get x1e_als_status); say "light sensor: $A"
case "$A" in up=0*) ;; *) say "ATTENTION: a light sensor is announced. Patch 0043 is missing in this kernel."; BAD=1;; esac
watch() { # name; lowest and highest brightness in that time
  local n=0 b lo=101 hi=-1 l=; while [ $n -lt $W ]; do b=$(get x1e_brightness); l="$l $b"; [ "$b" -lt $lo ] && lo=$b; [ "$b" -gt $hi ] && hi=$b; sleep 3; n=$((n+3)); done
  echo "$1:$l" >> "$O"; say "$1: $lo to $hi %"; LO=$lo; HI=$hi; }
say "since the start, untouched: $(get x1e_brightness) %"
read -r -p "Set the brightness you like with the keys, then press Enter and do not touch the keys again. " _
sleep 3; B=$(get x1e_brightness); say "chosen: $B %"; caffeinate -d -u -t 300 >/dev/null 2>&1 & CAF=$!
same() { [ $((LO-B)) -ge -2 ] && [ $((HI-B)) -le 2 ] || { say "CHECK: $1, the brightness moved by itself"; BAD=1; }; }
watch "before sleep"; same "before sleep"; kill $CAF 2>/dev/null; CAF=
n=0; while [ "$(f enable)" != 1 ]; do sleep 2; n=$((n+2)); [ $n -lt 150 ] || { say "sleep is not switched on"; exit 1; }; done
c=$(f count); echo "The screen goes dark for about 15 seconds."; sync; sysctl debug.x1e_sleep_max=10 >/dev/null; pmset sleepnow >/dev/null 2>&1
n=0; while [ "$(f count)" -le "$c" ]; do sleep 1; n=$((n+1)); [ $n -lt 60 ] || { say "did not fall asleep"; exit 1; }; done
caffeinate -d -u -t 200 >/dev/null 2>&1 & CAF=$!; sysctl debug.x1e_sleep_max=0 >/dev/null; sleep 5; say "sleep: $(get x1e_collapse_last | tr ' ' '\n' | grep -E '^(full|kept)=' | tr '\n' ' ')"
watch "after sleep"; same "after sleep"
[ -z "$BAD" ] && say "RESULT: all good, the brightness stays" || say "RESULT: to check"
printf '\a'; echo "Saved: $O"
