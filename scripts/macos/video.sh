#!/bin/bash
# Video decoding on the chip instead of the processor (H.264, HEVC, VP9, AV1): tests it, then installs the helper. About 1 minute.
#   sudo bash ~/medion/video.sh          needs the folder "video" from scripts/build/6-video.sh next to it
#   sudo bash /Users/Shared/video/video.sh off          back to the processor
export LC_ALL=C; [ "$(uname -s)" = Darwin ] && [ "$(id -u)" = 0 ] || { echo "Please run in macOS with sudo"; exit 1; }
S=/Users/Shared; V=$S/video; L=/usr/local/libexec/x1e-vt-encoderd; P=/Library/LaunchDaemons/com.x1e.vt-encoderd.plist; J=system/com.x1e.vt-encoderd
X=/private/var/db/x1e-vtpv-av1-10-disabled; C=/private/var/db/x1e-vtpv-direct-disabled   # C: copy pictures instead of direct output
if [ "$1" = off ]; then launchctl bootout $J 2>/dev/null; rm -f $P $L; echo "Switched off. Quit Vivaldi and open it again."; exit 0; fi
H=$(cd "$(dirname "$0")" && pwd); mkdir -p $S/results $V; chmod 755 $V; O=$S/results/video-$(date +%H%M%S).txt; : > $O; chmod a+r $O
[ "$H" = $V ] || cp "$H/video.sh" "$H"/video/* $V/ || { echo "Files are missing"; exit 1; }
say() { echo "$*" | tee -a $O; }; note() { echo "$*" >> $O; }
limit() { local s=$1; shift; "$@" & local p=$!; ( sleep $s; kill -9 $p ) >/dev/null 2>&1 & local w=$!; wait $p 2>/dev/null; local r=$?; kill $w 2>/dev/null; wait $w 2>/dev/null; return $r; }
D=""; stopd() { [ -n "$D" ] && { kill $D 2>/dev/null; wait $D 2>/dev/null; D=""; }; }
startd() { X1E_VTPV_VERBOSE=0 $V/x1e-vt-encoderd >> $O 2>&1 & D=$!; sleep 3; kill -0 $D 2>/dev/null; }
service() { [ -s $L ] && [ -s $P ] || return 1; launchctl enable $J; launchctl bootstrap system $P 2>/dev/null; sleep 3; launchctl print $J 2>/dev/null | grep -q 'state = running'; }
trap 'stopd; service; echo stopped; exit 1' INT TERM HUP
field() { sysctl -n debug.x1e_vpu_status 2>&1 | sed -n "s/.* $1=\([0-9]*\).*/\1/p"; }
one() { # clip
  local d0 c0 d c; d0=$(field direct); c0=$(field copied); R=$(limit 25 $V/vt_dec_e2e d2 $V/$1.mp4 2>&1); d=$(( $(field direct) - d0 )); c=$(( $(field copied) - c0 )); DN=$((DN + d)); CN=$((CN + c))
  note "$(echo "$R" | grep -v 'submit #')"; F=$(echo "$R" | sed -n 's/.*fps=\([0-9]*\).*/\1/p'); E=$(echo "$R" | sed -n 's/.*: \([0-9]* of [0-9]*\) pictures identical.*/\1/p')
  case $R in *"-> PASS"*) say "$1: ok, $E pictures exactly right, $F per second, $d direct, $c copied";;
    *) BAD=$((BAD + 1)); FAILED="$FAILED $1"; note "$(dmesg | grep -E 'x1e-vpu33|x1e-vtpv' | grep -v mapDMA | tail -25)"
       say "$1: FAILED, $(echo "$R" | sed -n 's/.* decoded=\([0-9]*\) .*/\1/p') pictures came, ${E:-0} exactly right, $d direct, $c copied";; esac; }
tests() { BAD=0; FAILED=""; DN=0; CN=0; for f in h264 hevc8 hevc10 vp9 vp9-10 av1 av1-10 vp9-4k; do one $f; done; }
[ -n "$(field direct)" ] || { echo "This kernel is too old for this helper: use the kernel with patch 0016"; exit 1; }
[ -s /private/var/firmware/qcom/x1e80100/Medion/sprchrgd-14-s1/qcvss8380.mbn ] || { echo "Video firmware is missing"; exit 1; }
echo ">> Testing the video chip, about 1 minute. Please close or pause all videos."; sleep 3
launchctl bootout $J 2>/dev/null; sleep 1; rm -f $X $C
startd || { say "RESULT: the new helper does not start"; service; exit 1; }
say "-- chip writes straight into the app's pictures"; tests
[ $DN = 0 ] && say "the chip refused direct output, see the log"
if [ $BAD != 0 ]; then
  stopd; : > $C; startd; say "-- again with copying"; tests
fi
stopd; note "$(dmesg | grep -E 'x1e-vpu33|x1e-vtpv' | grep -v mapDMA | tail -60)"
case "$FAILED " in *" h264 "*|*" vp9 "*|*" av1 "*) say "RESULT: tests failed, new helper not installed"; service && say "the earlier helper runs again"; sync; echo "Saved: $O"; exit 1;; esac
case "$FAILED " in *" av1-10 "*) : > $X; say "10 bit AV1 stays on the processor";; esac
mkdir -p /usr/local/libexec; install -o root -g wheel -m 755 $V/x1e-vt-encoderd $L; install -o root -g wheel -m 644 $V/com.x1e.vt-encoderd.plist $P
service && say "helper installed and running" || say "helper: NOT running"
if [ -e $C ]; then say "RESULT: works, but pictures are still copied"; elif [ $DN -gt 0 ]; then say "RESULT: works without copying ($DN pictures direct, $CN copied)"; else say "RESULT: works, but the chip copied everything"; fi
sync; echo "Saved: $O"
