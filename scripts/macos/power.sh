#!/bin/bash
# Measures battery power with each power saver, about 12 minutes: unplug the charger, then
#   sudo bash ~/medion/power.sh
export LC_ALL=C
raw() { ioreg -r -c AppleSmartBattery -d 1; }
# only the battery's own lines, not the BatteryData summary; currents may be printed as unsigned 32 or 64 bit
# (awk rounds 64 bit numbers to steps of 2048, so subtract 2^64 using only the last 10 digits)
parse() { awk 'function num(v){ if(length(v)==20) return substr(v,11)-3709551616; v+=0; return v>2147483647 ? v-4294967296 : v }
  /^[ |]*"[A-Za-z]+" = /{ k=$0; sub(/^[ |]*"/,"",k); val=k; sub(/".*/,"",k); sub(/^[^=]*= */,"",val); x[k]=val }
  END{ a=num(x["InstantAmperage"]); if(a==0)a=num(x["Amperage"])
       printf "%s %d %d %.2f %d\n",x["ExternalConnected"],x["Voltage"],a,-a*x["Voltage"]/1000000,x["AppleRawCurrentCapacity"] }'; }
if [ "$1" = parse ]; then parse; exit; fi
[ "$(id -u)" = 0 ] || { echo "Please run with sudo"; exit 1; }
sysctl -n debug.x1e_nvme_apst >/dev/null 2>&1 || { echo "This kernel does not have the power switches"; exit 1; }
S=/Users/Shared; H=$(cd "$(dirname "$0")" && pwd); [ "$H" = $S ] || cp "$0" $S/ 2>/dev/null; chmod a+rw $S/power.sh 2>/dev/null
D=$S/results; mkdir -p $D; O=$D/power-$(date +%H%M%S).txt
bat() { raw | parse; }
raw | grep -v Serial >> $O
[ "$(bat | cut -d' ' -f1)" = No ] || { echo "Please unplug the charger first"; exit 1; }
W=$(bat | cut -d' ' -f4); echo "Right now: $W W" | tee -a $O
K="saver idle_state wifi_ps wifi_aspm nvme_apst nvme_aspm gpu_slumber"
OLD=; for k in $K; do v=$(sysctl -n debug.x1e_$k); eval "o_$k=$v"; OLD="$OLD debug.x1e_$k=$v"; done; echo "before:$OLD" >> $O
back() { for s in $OLD; do sysctl $s >/dev/null 2>&1; done; sync; }
trap 'back; echo "stopped, normal settings are back"; exit 1' INT TERM HUP
SETTLE=60; MEASURE=30; : > /tmp/power.all
take() { # seconds, file: one reading per second; everything also goes to power.all with the time
  local e=$((SECONDS+$1)) n=0 b; while [ $SECONDS -lt $e ]; do b=$(bat); echo "$b" >> $2; echo "$b $(date +%s)" >> /tmp/power.all
    n=$((n+1)); [ $2 != /dev/null ] && [ $((n % 8)) = 0 ] && sysctl -n debug.x1e_cpufreq_clusters >> $O; sleep 1; done; }
# charge moves in steps of 1 % (about 64 units), so it can only check the whole run, not one phase
total() { awk '{ if(NR>1 && $5!=c){ if(!t0){t0=$6;c0=$5;s=0;n=0} else {t1=$6;c1=$5;S=s;N=n} } c=$5; s+=$4; n++ }
  END{ if(t1>t0) printf "Whole run: %.1f W by the charge used (%d units in %d s), %.1f W by the current over the same time\n",(c0-c1)*7.72*3.6/(t1-t0),c0-c1,t1-t0,S/N; else print "Whole run: charge changed too little to compare" }' /tmp/power.all; }
phase() { # name, then one value per name in K
  echo "== $1" | tee -a $O; shift; for k in $K; do v=$1; [ "$v" = = ] && eval "v=\$o_$k"; sysctl debug.x1e_$k=$v >/dev/null 2>>$O; shift; done
  # the battery's own reading is smoothed and lags by more than 30 s: let it settle, then measure
  sync; : > /tmp/power.p; take $SETTLE /dev/null; take $MEASURE /tmp/power.p
  sysctl -n debug.x1e_idle_stats debug.x1e_wifi_power debug.x1e_nvme_power >> $O; for k in $K tsens_max_mc; do sysctl debug.x1e_$k; done >> $O 2>&1
  tr '\n' ';' < /tmp/power.p >> $O; echo >> $O
  sort -k4 -n /tmp/power.p | awk '{w[NR]=$4; s+=$4; if($4!=l)u++; l=$4} END{printf "   %.1f W on average (middle %.1f, %d different readings)\n",s/NR,w[int((NR+1)/2)],u}' | tee -a $O
  sync
}
{ date; ps -Aro %cpu,comm | head -8; } >> $O
check() { # network and SSD must still answer; otherwise go back at once
  local p=ok d=ok
  [ -n "$G" ] && { ping -c 5 -t 8 -q "$G" > /tmp/power.ping 2>&1 || p=FAILED; tail -1 /tmp/power.ping >> $O; }
  dd if=/dev/zero of=$D/.power-test bs=1m count=32 2>/dev/null && sync && [ "$(stat -f %z $D/.power-test)" = 33554432 ] || d=FAILED; rm -f $D/.power-test
  dd if=/dev/rdisk0 of=/dev/null bs=1m count=64 skip=$((RANDOM % 1000)) 2>/dev/null || d="$d (raw read not possible)"
  echo "   check: network $p, SSD $d" | tee -a $O; [ $p = ok ] && [ "${d%% *}" = ok ] || { back; echo "Stopped here, normal settings are back." | tee -a $O; exit 1; }; }
echo "Quit all apps, save your work, then leave the laptop alone for about 11 minutes with only this window open."
G=$(route -n get default 2>/dev/null | awk '/gateway/{print $2}'); ping -c 2 -t 4 -q "$G" >/dev/null 2>&1 || { echo "(the router does not answer pings, so Wi-Fi is not checked)" | tee -a $O; G=; }
printf 'Press Enter to start. '; read -r _; sleep 3
phase "1 battery saver (automatic)"     2 1 0 0 0 0 0
phase "2 + Wi-Fi power save"            2 1 1 0 0 0 0; check
phase "3 + Wi-Fi link sleep"            2 1 1 2 0 0 0; check
phase "4 + SSD sleep states"            2 1 1 2 1 0 0; check
phase "5 + SSD link sleep"              2 1 1 2 1 2 0; check
phase "6 + processor cluster sleep"     2 2 1 2 1 2 0; check
phase "7 + graphics power-off"          2 2 1 2 1 2 1; check
total | tee -a $O
back; chmod a+rwx $D 2>/dev/null; chmod a+r $O
echo "Done, normal settings are back. Result: $O"
