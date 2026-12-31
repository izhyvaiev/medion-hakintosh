#!/bin/bash
# Tests sleep: the lid puts the laptop to sleep and wakes it. Charger UNPLUGGED, work saved:
#   sudo bash ~/medion/sleep.sh         about 5 minutes, then one long sleep
#   sudo bash ~/medion/sleep.sh long    only the long sleep
export LC_ALL=C; [ "$(uname -s)" = Darwin ] && [ "$(id -u)" = 0 ] || { echo "Please run in macOS with sudo"; exit 1; }
[ -n "$(sysctl -n debug.medion_usbc_phy 2>/dev/null)" ] || { echo "This kernel does not have the sleep patches"; exit 1; }
S=/Users/Shared; mkdir -p $S/results; O=$S/results/sleep-$(date +%H%M%S).txt; T=$(mktemp -d /tmp/x1e-sl.XXXXXX) || exit 1
say() { echo "$*" | tee -a "$O"; }
trap 'chmod a+r "$O" 2>/dev/null; rm -rf "$T"; sync' EXIT
raw() { sysctl -n machdep.x1e_sleep; }
f() { raw | tr ' ' '\n' | sed -n "s/^$1=//p" | head -1; }
bat() { ioreg -r -c AppleSmartBattery -d 1 | awk 'function num(v){ if(length(v)==20) return substr(v,11)-3709551616; v+=0; return v>2147483647 ? v-4294967296 : v }
  /^[ |]*"[A-Za-z]+" = /{ k=$0; sub(/^[ |]*"/,"",k); v=k; sub(/".*/,"",k); sub(/^[^=]*= */,"",v); x[k]=v }
  END{ a=num(x["InstantAmperage"]); if(a==0)a=num(x["Amperage"]); printf "%s %s %.2f\n",x["ExternalConnected"],x["AppleRawCurrentCapacity"],-a*x["Voltage"]/1000000 }'; }
usb() { ioreg -p IOUSB -w0 | sed -n 's/.*+-o \([^<]*\)@.*/\1/p' | sort; }
net() { local n=0; while [ $n -lt 30 ]; do ping -c 1 -t 1 1.1.1.1 >/dev/null 2>&1 && { echo "$n s"; return; }; sleep 1; n=$((n+1)); done; echo "not back after 30 s"; }
klog() { dmesg | grep -E 'medion-|x1e-pd-native|x1e-sleep|x1e-rpmh|x1e-gpu|x1e-bt|PMRD|XnuDisplay|VPU' >> "$T/k" 2>/dev/null; }
# waits for a finished sleep after number $1; $2 = longest wait in seconds
woke() { local n=0; while [ "$(f count)" -le "$1" ]; do sleep 1; n=$((n+1)); [ $n -lt "$2" ] || { say "RESULT $3: did NOT fall asleep within $2 s"; return 1; }; done; return 0; }
after() { local d; for i in 1 2 3 4 5 6; do echo "  battery +$i s: $(bat)" >> "$O"; sleep 1; done; d=$(usb | diff "$T/usb0" - | grep '^[<>]' | sed 's/^</missing/;s/^>/new/' | tr '\n' ';')
  say "RESULT $1: woken by $(f last_reason), asleep $(( $(f last_ms) / 1000 )) s, given up $(f aborts), network after $(net), USB ${d:-all there}"; raw >> "$O"; klog; sync; }
finish() { klog; { echo "== end $(date)"; raw; bat; echo "== power log"; pmset -g log | tail -80; pmset -g; pmset -g assertions; echo "== kernel log"; awk '!s[$0]++' "$T/k"; } >> "$O" 2>&1; }

{ date; uname -v; sysctl kern.boottime; raw; bat; sysctl debug 2>/dev/null | grep -E 'medion_|sleep_|lid'; pmset -g; } >> "$O" 2>&1
n=0; while [ "$(f enable)" != 1 ]; do [ $n = 0 ] && echo "Sleep switches itself on one minute after the start, waiting..."; sleep 2; n=$((n+2)); [ $n -lt 120 ] || { say "STOP: sleep did not switch itself on"; finish; exit 1; }; done
BAD=; for w in medion_panel=2 medion_clocks=2 medion_dispcc=2 medion_sound=2 medion_adsp=1 medion_ec=1 medion_usb_u3=7 medion_usb_susphy=7 medion_usbc_phy=1 medion_retimer_rest=1 medion_rail_release=2 \
  x1e_vpu_sleep_mode=1 x1e_bt_sleep_mode=2 x1e_gpu_sleep_clk=1 x1e_dpu_sleep_mode=1 x1e_wifi_m3_sleep=1 x1e_sleep_pd_mode=4 x1e_sleep_pdc_mode=3 x1e_sleep_max=0; do
  v=$(sysctl -n debug.${w%=*} 2>/dev/null); [ "$((v))" = "${w#*=}" ] || BAD="$BAD $w(is ${v:-missing})"; done
say "settings: ${BAD:-all as they should be}"; usb > "$T/usb0"
[ "$(bat | cut -d' ' -f1)" = No ] || say "NOTE: the charger is connected, so there will be no power figure. Better unplug it now."
echo "If the screen stays dark after opening: wait 40 seconds, then press a key. No reaction for 2 minutes: hold the power button for 10 s."
if [ "$1" != long ]; then
  for k in 1 2; do c=$(f count); echo; echo ">>> $k of 4: CLOSE THE LID now, wait 20 seconds, open it."; woke "$c" 120 "lid $k" && after "lid $k"; done
  echo; read -r -p ">>> 3 of 4: press Enter. The screen goes dark. Wait 10 seconds, CLOSE THE LID, wait 30 seconds, open it. " _
  c=$(f count); pmset sleepnow >/dev/null 2>&1; woke "$c" 60 "menu sleep, then lid" && { sleep 12; after "menu sleep, then lid (sleeps: $(( $(f count) - c )), 2 expected)"; }
  echo; read -r -p ">>> 4 of 4: press Enter and leave the lid OPEN. When the screen has been dark for 10 seconds, press the space bar. If nothing happens, press the power button SHORTLY. " _
  c=$(f count); pmset sleepnow >/dev/null 2>&1; woke "$c" 120 "key" && after "key"
  read -r -p "Is the picture normal, and do sound, Bluetooth and the webcam work? " A; say "devices: $A"
fi
echo; echo ">>> Long sleep: press Enter, close the lid and leave it closed for AT LEAST ONE HOUR, better over night. Charger unplugged. Then open it."
read -r -p "(Enter, or Ctrl-C to skip) " _; c=$(f count); q0=$(bat | cut -d' ' -f2); m0=$(f total_ms); t0=$(date +%s); p0=$(bat | cut -d' ' -f1); klog; sync
if woke "$c" 300 long; then
  q1=$(bat | cut -d' ' -f2); sleep 5; q2=$(bat | cut -d' ' -f2); [ "$q2" -lt "$q1" ] && q1=$q2; m1=$(f total_ms); t1=$(date +%s); after long
  say "long: closed for about $(( (t1-t0)/60 )) min, asleep $(( (m1-m0)/60000 )) min, sleeps $(( $(f count) - c )), battery $q0 -> $q1 mAh"
  # one battery step is about 66 mAh (the driver divides mWh by 7.72 V), so the true value lies between the two figures
  [ "$p0$(bat | cut -d' ' -f1)" = NoNo ] && echo "$q0 $q1 $((t1-t0))" | awk '$3>600{ d=$1-$2; printf "RESULT long: between %.1f and %.1f W on average\n",(d>66?d-66:0)*7.72*3.6/$3,(d+66)*7.72*3.6/$3 }' | tee -a "$O"
  read -r -p "Is the picture normal, and do sound, Bluetooth, the webcam and USB work? " A; say "devices after long: $A"
fi
finish; echo "Finished. Saved: $O"
