#!/bin/bash
# Medion, macOS step 4: sound starts by itself from now on, and Bluetooth is set up. Run in Terminal:
#   sudo bash ~/medion/sound-bluetooth.sh
# Undo: sudo launchctl bootout system/org.medion.audio; sudo rm /Library/LaunchDaemons/org.medion.audio.plist
#       sudo launchctl bootout system/org.x1e.bluetool; sudo rm /Library/LaunchDaemons/org.x1e.bluetool.plist
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please start it with sudo in front."; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; L="$H/results/sound-bluetooth-$(date +%H%M%S).txt"
B=/usr/local/libexec; D=/Library/LaunchDaemons
hide() { sed -E 's/([0-9a-fA-F]{2}[:-]){5}[0-9a-fA-F]{2}/<address>/g'; }
main() {
  mkdir -p $B
  echo "== sound at every start"
  [ -d /Library/Audio/Plug-Ins/HAL/X1EAudio.driver ] || { echo "RESULT: STOPPED, run sound.sh first"; return 1; }
  cat > $B/medion-sound-start <<'S'
#!/bin/bash
# Starts the sound processor and the speakers once per start (org.medion.audio)
st() { sysctl -n debug.x1e_adsp_pas 2>/dev/null || echo 0; }
sysctl -n debug.x1e_audio_status 2>/dev/null | grep -q 'st=70' && exit 0
if [ "$(st)" -lt 12 ]; then
  sysctl -w debug.x1e_adsp_pas=2 || exit 1
  for i in $(seq 1 30); do sleep 1; [ "$(st)" -ge 12 ] && break; done
fi
[ "$(st)" -ge 12 ] || { echo "sound processor did not start"; exit 1; }
sleep 2; sysctl -w debug.x1e_audio_ctrl=50
for i in $(seq 1 20); do sleep 1; sysctl -n debug.x1e_audio_status | grep -q 'st=70' && { echo "sound ready"; exit 0; }; done
echo "speakers did not start"; exit 1
S
  chown root:wheel $B/medion-sound-start; chmod 755 $B/medion-sound-start; bash -n $B/medion-sound-start || return 1
  cat > $D/org.medion.audio.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>org.medion.audio</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>/usr/local/libexec/medion-sound-start</string></array>
<key>RunAtLoad</key><true/>
<key>StandardOutPath</key><string>/var/log/medion-sound.log</string>
<key>StandardErrorPath</key><string>/var/log/medion-sound.log</string>
</dict></plist>
P
  chown root:wheel $D/org.medion.audio.plist; chmod 644 $D/org.medion.audio.plist; plutil -lint $D/org.medion.audio.plist
  launchctl bootout system/org.medion.audio 2>/dev/null; launchctl bootstrap system $D/org.medion.audio.plist; echo "sound job: exit $?"
  for i in $(seq 1 40); do sysctl -n debug.x1e_audio_status | grep -q 'st=70' && break; sleep 1; done
  sysctl -n debug.x1e_audio_status | cut -c1-20

  echo "== Bluetooth"
  sysctl -n debug.x1e_bt_stats 2>/dev/null | hide | head -20
  install -o root -g wheel -m 755 "$H/x1e-bluetool" $B/x1e-bluetool && { codesign --verify $B/x1e-bluetool || codesign --force --sign - $B/x1e-bluetool; }
  install -o root -g wheel -m 644 "$H/org.x1e.bluetool.plist" $D/org.x1e.bluetool.plist; plutil -lint $D/org.x1e.bluetool.plist
  launchctl disable system/com.apple.BlueTool; launchctl bootout system/com.apple.BlueTool 2>/dev/null
  launchctl enable system/org.x1e.bluetool; launchctl bootout system/org.x1e.bluetool 2>/dev/null; sleep 1
  launchctl bootstrap system $D/org.x1e.bluetool.plist; echo "helper: exit $?"
  launchctl enable system/com.apple.bluetoothd; launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.bluetoothd.plist 2>/dev/null
  launchctl kickstart -k system/com.apple.bluetoothd; echo "bluetoothd: exit $?"
  echo "waiting up to 40 seconds for Bluetooth"
  for i in $(seq 1 20); do sleep 2; system_profiler SPBluetoothDataType 2>/dev/null | grep -q 'State: On' && break; done
  for s in org.x1e.bluetool com.apple.bluetoothd; do echo "$s: $(launchctl print system/$s 2>/dev/null | grep -E '^\s(state|last exit code) =' | tr -s '\t\n' ' ')"; done
  sysctl -n debug.x1e_bt_stats 2>/dev/null | hide | head -20
  R="$(system_profiler SPBluetoothDataType 2>/dev/null)"; echo "$R" | grep -E 'State|Chipset|Firmware|Discoverable'
  echo "$R" | grep -q 'State: On' && echo "RESULT: Bluetooth is on" || echo "RESULT: Bluetooth is NOT on yet"
}
main 2>&1 | tee "$L"
sync; echo; echo "Now open System Settings > Bluetooth and try to connect a device."
