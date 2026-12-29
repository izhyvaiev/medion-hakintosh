#!/bin/bash
# Host tests of the drivers' logic with the real headers from the patched sources, all at the same time. Under a minute.
set -uo pipefail; . "$(cd "$(dirname "$0")" && pwd)/../scripts/build/env.sh"; T=$KIT/tests; K=$SH/tools/stage1-kc; D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
I=""; for d in native-audio native-display native-input native-nvme native-usb; do I="$I -I$K/$d"; done
I="$I -I$SH/build/xnu-x1e/xnu/osfmk/arm64 -I$SH/build/xnu-x1e/platform/ArmDTPlatform"
for f in "$T"/*.cpp "$T"/*.c; do n=$(basename "${f%.*}")
  ( S="-g -fsanitize=address,undefined"; [ $n = delay ] && S=-O2            # a long simulation
    if [ "${f##*.}" = c ]; then gcc -Wall $S $I -o $D/$n "$f" $K/native-audio/X1EAudioReach.c $K/native-audio/X1EGpr.c; else g++ -std=c++17 -Wall -Wno-unused-function -O1 $S $I -o $D/$n "$f"; fi && $D/$n ) > $D/$n.log 2>&1
  echo $? > $D/$n.rc & done; wait
BAD=0; for r in "$D"/*.rc; do n=$(basename "${r%.rc}"); if [ "$(cat "$r")" = 0 ]; then echo "  ok    $n"; else echo "  FAIL  $n"; tail -20 "$D/$n.log"; BAD=1; fi; done; exit $BAD
