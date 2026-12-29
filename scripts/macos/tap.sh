#!/bin/bash
# Medion, macOS step 2: turn on tap to click, then collect facts about graphics and network.
# Run in Terminal WITHOUT sudo:  bash ~/medion/tap.sh
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" != 0 ] || { echo "Please run it without sudo: the setting belongs to your user."; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; L="$H/results/tap-$(date +%H%M%S).txt"
hide() { sed -E 's/([0-9a-fA-F]{1,2}:){5}[0-9a-fA-F]{1,2}/<mac>/g'; }
{
  echo "== tap to click, before"
  for d in com.apple.AppleMultitouchTrackpad com.apple.driver.AppleBluetoothMultitouch.trackpad; do
    echo "$d: $(defaults read $d Clicking 2>/dev/null || echo 'not set')"
    defaults write $d Clicking -bool true
  done
  defaults -currentHost write -g com.apple.mouse.tapBehavior -int 1
  defaults write -g com.apple.mouse.tapBehavior -int 1
  /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>&1 | head -3
  echo "== after: $(defaults read com.apple.AppleMultitouchTrackpad Clicking) $(defaults -currentHost read -g com.apple.mouse.tapBehavior)"
  echo "== boot options"; sysctl -n kern.bootargs | tr ' ' '\n' | grep -E 'native-metal|scale|flip'
  echo "== graphics"; system_profiler SPDisplaysDataType 2>/dev/null | grep -v -i serial
  echo "== busiest programs"; top -l 2 -n 8 -o cpu -stats command,cpu 2>/dev/null | tail -10; uptime
  echo "== network"; ipconfig getifaddr en0; scutil --nwi | hide; scutil -r captive.apple.com
  echo "router: $(route -n get default 2>/dev/null | awk '/gateway/{print $2}')"
  echo "name lookup:"; dscacheutil -q host -a name captive.apple.com | head -4
  echo "Apple's internet test (should contain Success):"; curl -s -m 8 http://captive.apple.com/hotspot-detect.html; echo " curl code $?"
  echo "https test: $(curl -s -m 8 -o /dev/null -w '%{http_code}' https://www.apple.com/)"
} 2>&1 | tee "$L"
sync; echo; echo "RESULT: done, saved. Now tap lightly with one finger, for example on the Apple menu."
echo "If a light tap still does nothing: Apple menu > Log Out, log in again, and try once more."
