#!/bin/bash
# Host tests of the drivers' logic with the real headers from the patched sources, all at the same time. Under a minute.
set -uo pipefail; . "$(cd "$(dirname "$0")" && pwd)/../scripts/build/env.sh"; T=$KIT/tests; K=$SH/tools/stage1-kc; D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
I=""; for d in native-audio native-display native-input native-nvme native-usb; do I="$I -I$K/$d"; done
I="$I -I$SH/build/xnu-x1e/xnu/osfmk/arm64 -I$SH/build/xnu-x1e/platform/ArmDTPlatform"
for f in "$T"/*.cpp "$T"/*.c; do n=$(basename "${f%.*}")
  ( S="-g -fsanitize=address,undefined"; [ $n = delay ] && S=-O2            # a long simulation
    if [ $n = video-worker ]; then python3 -I "$T/video-worker.py" $K/native-video/daemon/X1EVtDecoder.h $D/loop.inc && g++ -std=c++20 -O1 $S -I$K/native-video -I$D -o $D/$n "$f"
    elif [ "${f##*.}" = c ]; then gcc -Wall $S $I -o $D/$n "$f" $K/native-audio/X1EAudioReach.c $K/native-audio/X1EGpr.c; else g++ -std=c++17 -Wall -Wno-unused-function -O1 $S $I -o $D/$n "$f"; fi && $D/$n ) > $D/$n.log 2>&1
  echo $? > $D/$n.rc & done
# tests that came with the changes of others
for x in native-bt/test_bt_h4_dlc.c native-bt/test_bt_h4_madv.c native-video/test_vpu_idle_policy.cpp native-wifi/test_wifi_power_policy.cpp native-video/test_vpu33_hfi_host.c native-usb/test_hub_resume.cpp \
  native-bt/test_bt_h4_ibs.c native-nvme/test_nvme_queue.cpp native-usb/test_usb_rx.cpp native-audio/test_audio_idle_policy.cpp native-display/test_core_span.cpp native-display/test_{typec_dp,medion_ext,medion_pins,dp_sound}.cpp \
  native-display/test_cursor_interaction.cpp native-gpu/test_gpu_{ring_deps,route2,saver}.cpp native-gpu/test_scanout_fences.cpp native-input/test_trackpad.cpp \
  native-video/test_video_clock.cpp native-wifi/test_{awdl_idle_ps,wifi_join_coverage,wifi_quality,wifi_scan_cache_notify}.cpp; do n=$(basename "${x%.*}")
  ( cd "$K/${x%/*}"; S="-g -O1 -fsanitize=address,undefined -I."; case $n in test_bt*) S="$S X1EBtH4.c";; test_vpu33*) S="$S X1EVpu33Hfi.c";; test_trackpad) S="$S -x c hid-mt2.c hid-ptp.c";; esac
    if [ "${x##*.}" = c ]; then gcc -std=gnu11 -o $D/$n ${x##*/} $S; else g++ -std=c++20 -o $D/$n ${x##*/} $S; fi && $D/$n ) > $D/$n.log 2>&1
  echo $? > $D/$n.rc & done; wait
BAD=0; for r in "$D"/*.rc; do n=$(basename "${r%.rc}"); if [ "$(cat "$r")" = 0 ]; then echo "  ok    $n"; else echo "  FAIL  $n"; tail -20 "$D/$n.log"; BAD=1; fi; done; exit $BAD
