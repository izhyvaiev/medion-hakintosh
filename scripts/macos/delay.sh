#!/bin/bash
# Medion, macOS: how short can the headphone delay get? In Terminal:
#   sudo bash ~/medion/delay.sh
# Later: sudo bash /Users/Shared/delay.sh 79 (as before) | 80 | 81 | 82 | 83 (shortest), until the next start
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please start it with sudo in front."; exit 1; }
S=/Users/Shared; mkdir -p $S/results; L=$S/results/delay-$(date +%H%M%S).txt
ctl() { for i in 1 2 3 4 5 6; do sysctl -w debug.x1e_audio_ctrl=$1 >/dev/null 2>&1 && break; sleep 0.3; done; sleep "${2:-0.5}"; }
num() { ctl 84; sysctl -n debug.x1e_jack; }
mic() { sysctl -w debug.x1e_mic_lab="mic $1" >/dev/null 2>&1; }
log() { echo "$(date +%H:%M:%S) $*" >> "$L"; sync; }
ask() { read -r -p "$1 " A; log "Q: $1 A: $A"; }
f() { echo "$N" | sed -n "s/.*[ (]$1=\(-\{0,1\}[0-9]*\).*/\1/p"; }
num | grep -q '^NUMBERS' || { echo "This is not the newest test kernel. It needs the patched kernel and the sound plug-in 2.1."; exit 1; }
case "$1" in 78|79|80|81|82|83) ctl "$1" 2; num; echo "Now quit FarPlay (or your music app) and open it again."; exit;; esac
[ "$0" -ef $S/delay.sh ] || cp "$0" $S/delay.sh
trap 'mic 0; kill $P 2>/dev/null; rm -rf "$T"' EXIT
T=$(mktemp -d /tmp/x1e-delay.XXXXXX); P=
wav() { perl -e '($n,$a)=@ARGV; $s=48000*$n; print pack("A4VA4A4VvvVVvvA4V","RIFF",36+$s*4,"WAVE","fmt ",16,1,2,48000,192000,4,16,"data",$s*4);
  for $i (0..$s-1){ $e=$i<4800?$i/4800:1; $v=int($a*$e*sin(6.2831853*330*$i/48000)); print pack("s<2",$v,$v) }' "$1" "$2" > "$3"; }
wav 14 0 $T/silence.wav; wav 10 3000 $T/tone.wav
echo "Please quit FarPlay and everything else that plays sound."
echo "Plug the headset in and choose Headphones as sound output, volume about one third."
ask "Press Enter when that is done."
afplay $T/silence.wav & P=$!; sleep 2; N=$(num); kill $P 2>/dev/null
[ "$(f 'run')" = 1 ] || { log "no output: $N"; echo "Sound does not go to the headphones. Choose Headphones in the sound menu and start this again."; exit 1; }
BEST=79
for LV in 79 80 81 82 83; do
  echo; echo "=== Level $LV ==="; ctl $LV 5; mic 1
  if [ $LV = 79 ]; then echo "Take the headphones OFF your ears and hold one ear pad right against the microphone. Keep it there during the ticks."; else echo "Ear pad against the microphone again."; fi
  ask "Press Enter, then hold still for 10 seconds."
  afplay $T/silence.wav & P=$!; sleep 2.5; num >/dev/null; ctl 85 7; N=$(num); kill $P 2>/dev/null; wait $P 2>/dev/null; log "ticks: $N"
  if [ "$(f heard)" -ge 4 ] 2>/dev/null; then
    MS=$(( ($(f mid) + $(f out) + $(f in)) / 48 )); echo "   Measured: sound needs about $MS ms from the microphone to your ear (without the app's own part)."; log "sum $MS ms"
  else echo "   The microphone did not hear the ticks. Not important, we go on."; fi
  echo "Put the headphones on. You will hear an even tone for 10 seconds."
  ask "Press Enter to start it."
  afplay $T/tone.wav & P=$!; sleep 2; num >/dev/null; sleep 6; N=$(num); wait $P 2>/dev/null; log "tone: $N"
  BAD=$(( $(f late) + $(f dry) + $(f slips) )); [ "$(f run)" = 1 ] || { log "output stopped"; BAD=999; }
  ask "Was the tone even, without clicks or crackling? (yes/no)"
  case "$A" in [nN]*) BAD=$((BAD + 1000));; esac
  mic 0
  if [ $BAD -gt 0 ]; then log "level $LV not clean ($BAD)"; echo "   Level $LV is not clean, so the lowest good one is $BEST."; break; fi
  BEST=$LV; echo "   Level $LV is clean."
done
mic 0; log "lowest clean level: $BEST"
if [ $BEST -gt 79 ]; then
  LV=$BEST
  while [ $LV -gt 79 ]; do
    ctl $LV 4; num >/dev/null
    echo; echo "=== FarPlay with level $LV ==="; echo "Open FarPlay, check that Headphones and Headset Microphone are selected, start a session, video ON, and play or sing for a minute."
    ask "Is the sound clean? (yes/no)"; OK=$A; N=$(num); log "farplay: $N"
    ask "How does the delay feel now, and which Local Latency does it show?"
    case "$OK" in [nN]*) LV=$((LV - 1)); [ $LV -gt 79 ] && echo "Then one level back. Please quit FarPlay first." && ask "Press Enter when it is closed.";; *) break;; esac
  done
  [ $LV = 79 ] && ctl 79 2
  log "chosen level: $LV"; echo; echo "Level $LV stays on until the next start. After a restart: sudo bash $S/delay.sh $LV"
fi
/usr/bin/log show --last 5m --style compact --predicate 'process == "coreaudiod" AND eventMessage CONTAINS "verload"' 2>/dev/null | cut -c1-600 | tail -60 >> "$L"
log "RESULT: finished"; echo "Done, saved."
