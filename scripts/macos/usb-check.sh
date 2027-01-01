#!/bin/bash
# Do all USB devices come back after a deep sleep? Lid open, work saved:
#   sudo bash ~/medion/usb-check.sh          two deep sleeps of 10 s, about 1 minute
#   sudo bash ~/medion/usb-check.sh 10       the same with ten sleeps
export LC_ALL=C; [ "$(uname -s)" = Darwin ] && [ "$(id -u)" = 0 ] || { echo "Please run in macOS with sudo"; exit 1; }
N=${1:-2}; case "$N" in ''|*[!0-9]*|0) echo "Number of sleeps?"; exit 1;; esac
S=${MEDION_SHARED:-/Users/Shared}; mkdir -p $S/results; O=$S/results/usb-check-$(date +%H%M%S).txt; T=$(mktemp -d /tmp/uc.XXXXXX) || exit 1
say() { echo "$*" | tee -a "$O"; }
f() { sysctl -n machdep.x1e_sleep | tr ' ' '\n' | sed -n "s/^$1=//p" | head -1; }
usb() { ioreg -p IOUSB -w0 | sed -n 's/.*+-o \([^<]*\)@.*/\1/p' | grep -vE '^(Root|X1EUsbXhci)' | sort; }
# the log without times; only lines that are new since the last call
klog() { dmesg | grep -E 'medion-usb|x1e-usb\] U3|X1EHubResume|x1e-collapse|AppleUSB|IOUSBHost|enumerat' > "$T/k"; }
CAF=; trap 'sysctl debug.x1e_sleep_max=0 >/dev/null 2>&1; [ -n "$CAF" ] && kill $CAF 2>/dev/null; rm -rf "$T"; chmod a+r "$O" 2>/dev/null; sync' EXIT; trap 'say interrupted; exit 1' INT TERM
WANT="PC Camera|Realtek USB2.0 Finger Print Bridge|USB2.1 Hub|USB3.1 Hub"
missing() { usb > $T/now; echo "$WANT" | tr '|' '\n' | while read -r d; do grep -qxF "$d" $T/now || printf '%s; ' "$d"; done; while read -r d; do grep -qxF "$d" $T/now || echo "$WANT" | tr '|' '\n' | grep -qxF "$d" || printf '%s; ' "$d"; done < $T/before; }
if diskutil list external physical 2>/dev/null | grep -q "^/dev/"; then echo "STOP: please eject and unplug the USB stick first (sleep with a stick is not tested yet), then run this again"; exit 1; fi
{ date; uname -v; sysctl kern.boottime machdep.x1e_sleep debug.x1e_collapse debug.medion_ssd_off; } >> "$O" 2>&1
n=0; while [ "$(f enable)" != 1 ]; do [ $n = 0 ] && echo "Sleep switches itself on one minute after the start, waiting..."; sleep 2; n=$((n+2)); [ $n -lt 120 ] || { say "STOP: sleep did not switch itself on"; exit 1; }; done
: > $T/before; M=$(missing); usb > $T/before; say "before: $(tr '\n' ';' < $T/before)"; [ -z "$M" ] || say "NOTE, missing before the first sleep: $M"
right() { ioreg -p IOUSB -w0 | sed -n 's/.*+-o \([^<]*\)@\(03[13]1[0-9a-f]*\).*/\1 (\2)/p' | tr '\n' ';'; }
say "right port at the start: $(right)"
echo "Leave the lid OPEN and touch nothing. The screen goes dark $N times for about 15 seconds."; sleep 3
BAD=0; FULL=0; k=0; while [ $k -lt $N ]; do k=$((k+1)); c=$(f count)
  sysctl debug.x1e_sleep_max=10 >/dev/null; sync; pmset sleepnow >/dev/null 2>&1
  n=0; while [ "$(f count)" -le "$c" ]; do sleep 1; n=$((n+1)); [ $n -lt 60 ] || { say "STOP: did not fall asleep"; exit 1; }; done
  [ -n "$CAF" ] && kill $CAF 2>/dev/null; caffeinate -d -u -t 60 >/dev/null 2>&1 & CAF=$!
  sysctl debug.x1e_sleep_max=0 >/dev/null
  sleep 4; n=4       # just after waking the list is still the old one
  while M=$(missing); [ -n "$M" ] && [ $n -lt 16 ]; do sleep 1; n=$((n+1)); done; sleep 2; M=$(missing)      # and they must still be there 2 s later
  L=$(sysctl -n debug.x1e_collapse_last); case "$L" in *full=1*) FULL=$((FULL+1));; esac
  if [ -z "$M" ]; then say "sleep $k: $(($(f last_ms)/1000)) s, all USB devices there ($n s after waking)"; else BAD=$((BAD+1)); say "sleep $k: MISSING: $M"; fi
  echo "   $L" >> "$O"; klog; { echo "== log $k"; cat $T/k; } >> "$T/all"; done
echo "== kernel log" >> "$O"; awk '!s[$0]++' $T/all >> "$O"
say "RESULT: $N sleeps, $FULL with everything off, USB complete after $((N-BAD)) of $N"
if [ -z "$(right)" ]; then echo; echo "Now plug the mouse into the RIGHT USB-A port (within 40 seconds; Ctrl-C to skip)."
  n=0; while [ -z "$(right)" ] && [ $n -lt 40 ]; do sleep 1; n=$((n+1)); done; sleep 2; fi
M=$(right); say "RESULT right port: ${M:-NOTHING FOUND}"; say "mouse driver: $(hidutil list 2>/dev/null | grep -ciE "0x46d +0xc077|USB Optical Mouse") entries"; { echo "== macOS's own USB messages"; log show --last 5m --style compact --predicate 'process == "kernel" OR processID == 0' 2>/dev/null | grep -E 'AppleUSB|IOUSBHost|HubResume|medion-usb' | tail -150; } >> "$O"
echo "Finished. Saved: $O"
