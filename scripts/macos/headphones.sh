#!/bin/bash
# Medion, macOS: headphones and headset microphone as devices of their own. In Terminal:
#   sudo bash ~/medion/headphones.sh
# Later also:  sudo bash /Users/Shared/headphones.sh status | old   (old = previous sound plug-in back)
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please start it with sudo in front."; exit 1; }
S=/Users/Shared; HAL=/Library/Audio/Plug-Ins/HAL; D=$HAL/X1EAudio.driver; OLD=$S/X1EAudio-before.driver
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p $S/results; L=$S/results/headphones-$(date +%H%M%S).txt
log() { echo "$*" >> "$L"; }
st() { for i in 1 2 3 4 5; do sysctl -w debug.x1e_audio_ctrl=${1:-75} >/dev/null 2>&1 && break; sleep 0.5; done; sleep 0.5; sysctl -n debug.x1e_jack; }
devices() { perl -e 'alarm 20; exec @ARGV' system_profiler SPAudioDataType 2>/dev/null; }
has() { devices | grep -q "^ *$1:"; }
waitfor() { for i in $(seq 1 "$2"); do has "$1" && return 0; sleep 1; done; return 1; }
restart_audio() { launchctl kickstart -k system/com.apple.audio.coreaudiod; sleep 4; }
put() { rm -rf $D && cp -R "$1" $D && chown -R root:wheel $D && restart_audio; }
last() { [ -d $S/X1EAudio-last.driver ] && put $S/X1EAudio-last.driver && waitfor "Built-in Audio" 15; }
back() { last && return 0; [ -d $OLD ] || { echo "There is no older plug-in."; return 1; }; put $OLD; waitfor "Yoga Slim 7x Audio" 15; }
ask() { local a; read -r -p "$1 " a; log "Q: $1 A: $a"; }
case "$1" in
  status) st; devices; exit;;
  old) back && echo "Previous sound plug-in is back."; exit;;
esac
KERNEL=yes; sysctl -n debug.x1e_jack >/dev/null 2>&1 && sysctl -n debug.x1e_phones >/dev/null 2>&1 && KERNEL=no
sysctl -n debug.x1e_jack >/dev/null 2>&1 || KERNEL=no
[ $KERNEL = yes ] || { echo "This macOS start has no headphone detection. It needs the patched kernel."; exit 1; }
echo "Waiting for sound to start"; for i in $(seq 1 60); do sysctl -n debug.x1e_audio_status | grep -q 'st=70' && break; sleep 1; done
log "start: $(sysctl -n debug.x1e_audio_status)"

NEW=no
if ! /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' $D/Contents/Info.plist 2>/dev/null | grep -qx 2.1; then
  echo "Installing the new sound plug-in"
  NEW=yes
  T=$(mktemp -d /tmp/x1e-hal.XXXXXX)
  tar -xzf "$H/X1EAudio.driver.tgz" -C "$T" && codesign --force --sign - "$T/X1EAudio.driver" >> "$L" 2>&1 && codesign --verify --strict "$T/X1EAudio.driver" >> "$L" 2>&1 ||
    { echo "The plug-in file is damaged, nothing was changed."; log "RESULT: bad plug-in file"; exit 1; }
  [ -d $OLD ] || [ ! -d $D ] || cp -R $D $OLD
  [ ! -d $D ] || { rm -rf $S/X1EAudio-last.driver; cp -R $D $S/X1EAudio-last.driver; }
  put "$T/X1EAudio.driver"; rm -rf "$T"
  if ! waitfor "Built-in Audio" 25; then
    log "new plug-in not loaded:"; devices >> "$L"
    /usr/bin/log show --last 2m --style compact --predicate 'eventMessage CONTAINS "X1EAudio" OR process CONTAINS "Core-Audio-Driver"' 2>/dev/null | grep -v '(Security)' | tail -60 >> "$L"
    back && echo "macOS did not accept the new plug-in, so the previous one is back. Sound works as before."
    log "RESULT: plug-in refused"; sync; echo "Details are in the result file."; exit 1
  fi
fi
[ "$0" -ef $S/headphones.sh ] || cp "$0" $S/headphones.sh; echo "Sound plug-in: OK"; log "plug-in OK"; devices >> "$L"
[ "$1" = install ] && { sync; echo "Installed. Now unplug the headset and plug it in again."; exit 0; }
echo "Waiting for the headphone chip"
for i in $(seq 1 60); do case "$(sysctl -n debug.x1e_jack)" in WAITING*|FAILED*) sleep 1;; *) break;; esac; done
log "chip: $(st)"; case "$(sysctl -n debug.x1e_jack)" in WAITING*|FAILED*) echo "The headphone chip did not start. Details are in the result file."; log "RESULT: chip"; sync; exit 1;; esac

if [ $NEW = no ] && [ "$1" != full ]; then   # headphones already work: only the microphone
  echo; has "Headset Microphone" || echo "1) Plug the headset in."
  waitfor "Headset Microphone" 60 || { echo "   No headset microphone was detected."; log "plugged: $(st)"; log "RESULT: no headset"; sync; exit 1; }
  echo "   macOS sees: Headset Microphone"; log "plugged: $(st)"
  echo; echo "2) Open System Settings > Sound > Input, choose Headset Microphone and leave that window open."
  ask "Press Enter when it is chosen."; log "chosen: $(st 76)"
  echo "   Please wait 20 seconds. If the microphone is silent, the driver now looks for the signal by itself."
  sleep 20; log "after the search: $(st 76)"; sync
  echo; echo "3) Speak normally for a few seconds and watch the level bar."
  ask "Does the bar move when you speak? (yes/no)"; log "spoken: $(st 76)"; log "spoken: $(st)"
  echo; echo "4) If it moved: record yourself in QuickTime Player (File > New Audio Recording) and play it. Otherwise just press Enter."
  ask "How does it sound?"; log "end: $(st 76)"; log "$(sysctl -n debug.x1e_audio_status)"; log "RESULT: finished"; sync
  echo; echo "Done, saved."; exit 0
fi

echo; if has Headphones; then echo "macOS already shows the headphones."; else
  echo "1) Plug the headset in now (not on your ears yet)."; waitfor Headphones 40 && echo "   macOS sees: Headphones" || echo "   Nothing was detected."; fi
log "plugged: $(st)"; devices >> "$L"; sync
if has Headphones; then
  has "Headset Microphone" && echo "   macOS sees: Headset Microphone" || echo "   No microphone was detected in the plug."
  echo; echo "2) Sound icon in the menu bar (or System Settings > Sound): choose Headphones, volume LOW, then start YouTube."
  echo "   It can get much louder than last time. Raise the volume slowly, and keep it playing."
  ask "Do you hear it in the headphones, and is it loud enough now?"; log "playing: $(st)"
  if has "Headset Microphone"; then
    echo; echo "3) System Settings > Sound > Input: choose Headset Microphone and speak. Watch the level bar."
    ask "Does the bar move when you speak?"; log "microphone: $(st)"
  fi
  echo; echo "4) Pull the plug out."
  for i in $(seq 1 30); do has Headphones || break; sleep 1; done
  has Headphones && { echo "   macOS still shows the headphones."; log "unplug NOT seen"; } || { echo "   The headphones are gone from the list."; log "unplug seen"; }
  log "unplugged: $(st)"; ask "Does sound come from the speakers again?"
  echo; echo "5) Plug it in once more."; waitfor Headphones 30 && echo "   Found again." || echo "   Not found again."
  ask "Did macOS switch to the headphones by itself this time?"
else
  echo; echo "2) Test without detection: the headset is announced by hand for a moment."
  sysctl -w debug.x1e_audio_ctrl=73 >/dev/null; waitfor Headphones 15; log "pretend: $(st)"
  ask "Choose Headphones in the sound menu, volume LOW, play YouTube. Do you hear it?"; log "pretend, playing: $(st)"
  ask "System Settings > Sound > Input > Headset Microphone: does the bar move when you speak?"; log "pretend, microphone: $(st)"
fi
log "end: $(st)"; log "$(sysctl -n debug.x1e_audio_status)"; devices >> "$L"; log "RESULT: finished"; sync
echo; echo "Done, saved. Headphones now work without this script at every start."
