#!/bin/bash
# Medion, macOS step 1: Wi-Fi. Run in Terminal:  sudo bash ~/medion/wifi.sh
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please start it with sudo in front."; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; L="$H/results/wifi-$(date +%H%M%S).txt"
{
  echo "== $(sw_vers -productVersion) $(sw_vers -buildVersion), kernel $(uname -r)"
  T=$(mktemp /tmp/x1e-wifi.XXXXXX)
  if ! sysctl -b debug.x1e_wifi_install > "$T" || [ ! -s "$T" ]; then echo "RESULT: STOPPED, the kernel does not offer the Wi-Fi installer"; exit 1; fi
  echo "== installing (takes about 40 seconds; 'no address yet' is normal here)"
  sh "$T"; echo "installer exit code: $?"; rm -f "$T"
  launchctl print system/org.x1e.wifi.supplicant 2>/dev/null | grep -E "state|pid|runs|last exit"
  if pgrep -f x1e-wpa_supplicant >/dev/null; then echo "RESULT: OK, the Wi-Fi helper is running"; else echo "RESULT: PROBLEM, the Wi-Fi helper is not running"; fi
} 2>&1 | tee "$L"
sync
echo; echo "Now open System Settings > Wi-Fi, wait up to 1 minute and choose your network."
