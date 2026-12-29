#!/bin/bash
# Two-minute check of the automatic battery savers with real data. Charger unplugged:
#   sudo bash ~/medion/power-check.sh
export LC_ALL=C; [ "$(id -u)" = 0 ] || { echo "Please run with sudo"; exit 1; }
D=/Users/Shared/results; mkdir -p $D; O=$D/check-$(date +%H%M%S).txt; T=$D/.power-check; BAD=0
say() { echo "$*" | tee -a $O; }
trap 'rm -f $T.*; echo stopped; exit 1' INT TERM HUP
ioreg -r -c AppleSmartBattery -d 1 | grep -q '"ExternalConnected" = No' || { echo "Please unplug the charger first"; exit 1; }
[ "$(df -m /Users/Shared | awk 'NR==2{print $4}')" -gt 3000 ] || { echo "Less than 3 GB free, not testing"; exit 1; }
echo "Waiting for the savers..."; for i in $(seq 30); do [ "$(sysctl -n debug.x1e_nvme_aspm 2>/dev/null)" = 2 ] && break; sleep 3; done
for k in saver idle_state wifi_ps wifi_aspm nvme_apst nvme_aspm; do say "$k=$(sysctl -n debug.x1e_$k 2>&1)"; done
[ "$(sysctl -n debug.x1e_nvme_aspm 2>/dev/null)" = 2 ] || { say "SSD link sleep is not on: does this kernel have the patches?"; BAD=1; }
# random data out, caches dropped, pauses so the SSD falls asleep in between, then read back and compared
for n in 1 2 3; do
  dd if=/dev/urandom bs=1m count=400 2>/dev/null | tee $T.$n | shasum -a 256 | cut -d' ' -f1 > $T.sum$n; done
sync; sleep 5; purge
for n in 1 2 3; do sleep 6; [ "$(shasum -a 256 < $T.$n | cut -d' ' -f1)" = "$(cat $T.sum$n)" ] && say "SSD data $n: same" || { say "SSD data $n: DIFFERENT"; BAD=1; }; done
rm -f $T.*
# small reads after short pauses: how long waking takes
G=$(route -n get default 2>/dev/null | awk '/gateway/{print $2}')
[ -n "$G" ] && { say "router: $(ping -c 20 -i 0.5 -q "$G" 2>&1 | tail -2 | tr '\n' ' ')"; }
say "$(sysctl -n debug.x1e_wifi_power)"; say "$(sysctl -n debug.x1e_nvme_power)"; say "$(sysctl -n debug.x1e_idle_stats)"
[ $BAD = 0 ] && say "RESULT: all good" || say "RESULT: PROBLEM, start with x1e-link-save=0 and report it"
chmod a+r $O; sync; echo "Result: $O"
