#!/bin/bash
# Medion, macOS step 3: first sound test, quiet, only until the next restart. Run in Terminal:
#   sudo bash ~/medion/sound.sh
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != root ] || { echo "Please start it with sudo in front."; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; L="$H/results/sound-$(date +%H%M%S).txt"
U="$SUDO_USER"; asuser() { launchctl asuser "$(id -u "$U")" sudo -u "$U" "$@"; }
HAL=/Library/Audio/Plug-Ins/HAL; FW=/private/var/firmware/qcom/x1e80100/Medion/sprchrgd-14-s1
main() {
  echo "== screen mode"; system_profiler SPDisplaysDataType 2>/dev/null | grep -E 'Resolution|UI Looks'
  sysctl -n debug.x1e_audio_ctrl >/dev/null 2>&1 && sysctl -n debug.x1e_adsp_pas >/dev/null 2>&1 || { echo "RESULT: STOPPED, this kernel has no sound driver"; return 1; }
  [ -s "$FW/qcadsp8380.mbn" ] || { echo "RESULT: STOPPED, sound firmware missing"; return 1; }
  echo "== sound plug-in"
  T=$(mktemp -d /tmp/x1e-hal.XXXXXX); tar -xzf "$H/X1EAudio.driver.tgz" -C "$T" && codesign --verify "$T/X1EAudio.driver" || { echo "RESULT: STOPPED, the sound plug-in is damaged"; return 1; }
  mkdir -p $HAL; rm -rf $HAL/X1EAudio.driver; cp -R "$T/X1EAudio.driver" $HAL/; chown -R root:wheel $HAL/X1EAudio.driver; rm -rf "$T"
  echo "installed: $(ls $HAL)"
  echo "== starting the sound processor"; pmset -g batt | tail -1
  if [ "$(sysctl -n debug.x1e_adsp_pas)" -lt 12 ]; then
    sysctl -w debug.x1e_adsp_pas=2; echo "exit $?"
    for i in $(seq 1 25); do sleep 1; [ "$(sysctl -n debug.x1e_adsp_pas)" -ge 12 ] && break; done
  fi
  sysctl -n debug.x1e_adsp_pas_status
  [ "$(sysctl -n debug.x1e_adsp_pas)" -ge 12 ] || { echo "RESULT: STOPPED, the sound processor did not start"; return 1; }
  sleep 2; sysctl -w debug.x1e_audio_ctrl=50; echo "exit $?"
  for i in $(seq 1 20); do sleep 1; sysctl -n debug.x1e_audio_status | grep -q 'st=70' && break; done
  sysctl -n debug.x1e_audio_status
  echo "== macOS audio service"
  launchctl enable system/com.apple.audio.coreaudiod; launchctl enable system/com.apple.audiomxd
  for s in com.apple.audio.coreaudiod com.apple.audiomxd; do
    launchctl bootstrap system /System/Library/LaunchDaemons/$s.plist 2>/dev/null; launchctl kickstart -k system/$s
    echo "$s: $(launchctl print system/$s 2>/dev/null | grep -m1 'state =')"
  done
  sleep 5; system_profiler SPAudioDataType 2>/dev/null
  echo "== quiet test"; asuser osascript -e 'set volume output volume 20' -e 'get volume settings'
  for i in 1 2 3; do asuser afplay -t 3 /System/Library/Sounds/Glass.aiff; echo "test sound $i, exit $?"; done
  sysctl -n debug.x1e_audio_status; pmset -g batt | tail -1
  echo "== recent crash reports"
  ls -t "/Users/$U/Library/Logs/DiagnosticReports" /Library/Logs/DiagnosticReports 2>/dev/null | head -25
  for f in $(ls -t /Users/$U/Library/Logs/DiagnosticReports/*.ips /Library/Logs/DiagnosticReports/*.ips 2>/dev/null | grep -i -E 'VTDecoder|WebKit|Safari|coreaudiod|mediaplayback' | head -4); do cp "$f" "$H/results/"; done
  echo "RESULT: finished"
}
main 2>&1 | tee "$L"
sync; echo; echo "Did you hear three soft sounds? Then try YouTube again, starting quietly."
