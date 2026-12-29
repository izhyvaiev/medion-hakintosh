#!/bin/bash
# Medion, macOS: webcam check. Collects facts and switches on Apple's camera services if they are off. Run in Terminal:
#   sudo bash ~/medion/camera.sh
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != root ] || { echo "Please start it with sudo in front."; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; L="$H/results/camera-$(date +%H%M%S).txt"
U="$SUDO_USER"; ID="$(id -u "$U")"; PAT='cmio|camera|uvc|vdcassistant'
limit() { local s=$1; shift; "$@" & local p=$!; ( sleep "$s"; kill $p 2>/dev/null ) >/dev/null 2>&1 & local k=$!; wait $p 2>/dev/null; kill $k 2>/dev/null; }
services() { # domain, folder
  for f in $(ls "$2" 2>/dev/null | grep -i -E "$PAT"); do
    n=$(/usr/libexec/PlistBuddy -c 'Print :Label' "$2/$f" 2>/dev/null) || continue
    off=$(launchctl print-disabled "$1" 2>/dev/null | grep -F "\"$n\"" | grep -c -E 'disabled|true')
    if [ "$off" != 0 ]; then launchctl enable "$1/$n"; echo "switched on: $1/$n (was off), exit $?"; fi
    launchctl print "$1/$n" >/dev/null 2>&1 || { launchctl bootstrap "$1" "$2/$f"; echo "loaded: $1/$n, exit $?"; }
    echo "$1/$n: was_off=$off $(launchctl print "$1/$n" 2>/dev/null | grep -E '^[[:space:]]*(state|last exit code|program) =' | tr -s '\t\n' '  ')"
  done
}
cameras() { limit 40 system_profiler SPCameraDataType 2>&1; }
main() {
  sw_vers -buildVersion; uptime
  echo "== camera on USB"; ioreg -w0 -r -n "PC Camera" -l | head -220
  echo "== devices macOS still waits for"; ioreg -w0 -l | grep -E 'busy [1-9]' | head -30
  echo "== cameras before"; cameras
  echo "== all services that are off"; launchctl print-disabled system | grep -E 'disabled|true'; echo "-- user"; launchctl print-disabled "gui/$ID" | grep -E 'disabled|true'
  echo "== camera software"; ls -d /System/Library/DriverExtensions/* /System/Library/SystemExtensions/* 2>/dev/null | grep -i -E "$PAT|usb"
  find /System/Library/Frameworks/CoreMediaIO.framework /Library/CoreMediaIO /System/Library/CoreMediaIO -maxdepth 6 \( -iname '*assistant*' -o -iname '*.plugin' -o -iname '*extension*' \) 2>/dev/null | head -40
  echo "== services"; services system /System/Library/LaunchDaemons; services "gui/$ID" /System/Library/LaunchAgents
  sleep 8
  echo "== running"; ps axo pid,user,comm | grep -i -E "$PAT|sysextd|tccd" | grep -v grep
  echo "== extensions"; limit 15 systemextensionsctl list
  echo "== cameras after"; cameras
  echo "== messages"
  limit 60 log show --last 12m --style compact --predicate 'process CONTAINS[c] "UVC" OR process CONTAINS[c] "cmio" OR process CONTAINS[c] "camera" OR subsystem CONTAINS[c] "cmio" OR subsystem CONTAINS[c] "usbhost" OR eventMessage CONTAINS[c] "UVCAssistant" OR eventMessage CONTAINS "PC Camera"' 2>/dev/null | cut -c1-400 | tail -400
  echo "== crash reports"; ls -t /Library/Logs/DiagnosticReports "/Users/$U/Library/Logs/DiagnosticReports" 2>/dev/null | head -20
  for f in $(ls -t /Library/Logs/DiagnosticReports/*.ips "/Users/$U/Library/Logs/DiagnosticReports/"*.ips 2>/dev/null | grep -i -E "$PAT|photo" | head -4); do cp "$f" "$H/results/"; done
}
echo "Checking the webcam. This takes up to 3 minutes and shows nothing until it is done..."
main > "$L" 2>&1; sync
if grep -A12 '^== cameras after' "$L" | grep -q -E 'Unique ID|Model ID'; then echo "RESULT: macOS sees a camera. Open Photo Booth now."; else echo "RESULT: no camera yet. Open Photo Booth once anyway, and look into the result file."; fi | tee -a "$L"
sync; echo "Saved: $L"
