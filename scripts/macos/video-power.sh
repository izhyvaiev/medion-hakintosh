#!/bin/bash
# Battery power while Vivaldi plays a 1080p video. 1 minute settling + 2 minutes measuring.
#   sudo bash ~/medion/video-power.sh
export LC_ALL=C; [ "$(uname -s)" = Darwin ] && [ "$(id -u)" = 0 ] || { echo "Please run in macOS with sudo"; exit 1; }
SETTLE=60; SECS=120; STEP=4; S=/Users/Shared; H=$(cd "$(dirname "$0")" && pwd)
field() { sysctl -n debug.x1e_vpu_status 2>&1 | sed -n "s/.* $1=\([0-9]*\).*/\1/p"; }
[ -n "$(field direct)" ] || { echo "This kernel is too old: it needs patch 0016"; exit 1; }
raw() { ioreg -r -c AppleSmartBattery -d 1; }
# only the battery's own lines, not the BatteryData summary; currents may be printed as unsigned 32 or 64 bit
# (awk rounds 64 bit numbers to steps of 2048, so subtract 2^64 using only the last 10 digits)
parse() { awk 'function num(v){ if(length(v)==20) return substr(v,11)-3709551616; v+=0; return v>2147483647 ? v-4294967296 : v }
  /^[ |]*"[A-Za-z]+" = /{ k=$0; sub(/^[ |]*"/,"",k); val=k; sub(/".*/,"",k); sub(/^[^=]*= */,"",val); x[k]=val }
  END{ a=num(x["InstantAmperage"]); if(a==0)a=num(x["Amperage"])
       printf "%s %d %d %.2f %d\n",x["ExternalConnected"],x["Voltage"],a,-a*x["Voltage"]/1000000,x["AppleRawCurrentCapacity"] }'; }
bat() { raw | parse; }
flips() { ioreg -l -w 0 2>/dev/null | grep -oE '"X1EDpu(Flips|FlipFallbacks|FlipMode)" = [^ ]*' | tr -d '"' | tr '\n' ' '; }
N=$H/video/x1e-vt-encoderd
if [ -s "$N" ] && ! cmp -s "$N" /usr/local/libexec/x1e-vt-encoderd; then
  echo "First the new video helper has to be tested and installed (about 1 minute, only this once)."; bash "$H/video.sh" || echo "The measurement goes on with what is installed."
  echo; echo "Vivaldi has to be started again now: quit it completely with Command+Q."
fi
echo; echo "Charger unplugged? Then open Vivaldi and play a YouTube video in 1080p (gear menu, Quality, 1080p, not Auto),"
read -r -p "at least 5 minutes long, not full screen, everything else closed. Press Enter when it plays. " _
[ "$(bat | cut -d' ' -f1)" = No ] || { echo "The charger is still connected. Unplug it and start this again."; exit 1; }
mkdir -p $S/results; O=$S/results/final-$(date +%H%M%S).txt; T=$(mktemp -d /tmp/x1e-final.XXXXXX) || exit 1; trap 'rm -rf "$T"' EXIT
say() { echo "$*" | tee -a "$O"; }
{ date; uname -v; sysctl kern.boottime; } >> "$O" 2>&1
echo "Settling $SETTLE s. Please do not touch the laptop until it is done, 3 minutes in total."; sleep $SETTLE
top -l 2 -s $((SECS - 10)) -n 16 -o cpu -stats pid,command,cpu,idlew,threads > "$T/top" 2>/dev/null & TP=$!
d0=$(field dec); r0=$(field direct); c0=$(field copied); f0=$(flips); t0=$(date +%s); echo "Measuring $SECS s..."
while [ $(( $(date +%s) - t0 )) -lt $SECS ]; do bat >> "$T/w"; sleep $STEP; done; t=$(( $(date +%s) - t0 )); d=$(( $(field dec) - d0 )); wait $TP
if awk '$1!="No"{f=1} END{exit !f}' "$T/w"; then say "The charger was connected in between: no valid result, please repeat."; exit 1; fi
A=$(cut -d' ' -f4 "$T/w" | sort -n | awk '{a[NR]=$1; s+=$1} END{printf "%.1f %.1f %.1f %.1f",s/NR,a[1],a[NR],a[int((NR+1)/2)]}'); set -- $A
size=$(dmesg | grep 'DEC PSC ready' | tail -1 | sed -n 's/.*active=\([0-9x]*\).*/\1/p')
echo; say "RESULT: $1 W on average (lowest $2, highest $3, middle value $4)"
say "Video: ${size:-size unknown}, $((d / t)) pictures per second from the video chip, $(( $(field direct) - r0 )) direct, $(( $(field copied) - c0 )) copied"
[ $d -gt $((t * 10)) ] || say "ATTENTION: the video chip was hardly used. Was the video playing?"
case ${size:-1920x1080} in *x1080) ;; *) say "ATTENTION: this was not a 1080p video";; esac
say "Without the patches the same thing took 24.7 W: $(echo "$1" | awk '{printf "%.0f",100-$1*100/24.7}') % less now, battery time x $(echo "$1" | awk '{printf "%.1f",24.7/$1}')"
{ echo "screen before: $f0"; echo "screen after:  $(flips)"; echo "== each reading (charger, mV, mA, W, mAh)"; cat "$T/w"; echo "== processor"; awk '/^PID/{c++} c==2' "$T/top"
  echo "== log"; sysctl debug.x1e_vpu_status debug.x1e_vtpv_status debug.x1e_idle_state; tail -20 /var/log/x1e-vt-encoderd.log; dmesg | grep -E 'x1e-vpu33|x1e-vtpv|XnuDisplay' | grep -v mapDMA | tail -60; } >> "$O" 2>&1
read -r -p "Did the video look right and smooth? (yes, or what was wrong) " A; say "picture: $A"
chmod a+r "$O"; sync; echo "Saved: $O"
