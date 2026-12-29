#!/bin/bash
# Mac only, in Terminal (asks for the Mac's password once): installed tart VM disk -> finished mac.img for the Medion.
#   make-image.sh <work folder>      the folder that holds xnulinux/, Snapdragon-Hackintosh/, medion-hakintosh/ and firmware/
# NATIVE_GPU=0 leaves the native GPU bundle out (only the "safe" menu entries work then).
set -euo pipefail
W=$(cd "${1:?usage: make-image.sh <work folder>}" && pwd)
SRC=${SRC:-$HOME/.tart/vms/x1e-mac/disk.img}
OUT=$W/out/macvm
CPU=$W/xnulinux/gpu/xnu-cpu-metal/dist/XnuCpuMetal.bundle
GPU=$W/Snapdragon-Hackintosh/build/stage4-native-metal/NativeAdrenoMetalV2.bundle
ABSENTD=$W/Snapdragon-Hackintosh/build/stage4-absentd/x1e-absentd
[ "${NATIVE_GPU:-1}" = 1 ] || GPU=
[ -t 0 ] || { echo "ERROR: run this in the Terminal app, not from a tool" >&2; exit 1; }
for p in "$SRC" "$CPU/Contents/MacOS" "$ABSENTD" ${GPU:+"$GPU/Contents/MacOS"}; do [ -e "$p" ] || { echo "ERROR: missing $p" >&2; exit 1; }; done
[ ! -e "$OUT" ] || { echo "ERROR: $OUT exists. Rename it first; this script does not overwrite an image." >&2; exit 1; }
echo "This Mac's password is needed to change files inside the disk image. This Mac's own system is not changed."
sudo -v
( while kill -0 $$ 2>/dev/null; do sudo -n true; sleep 50; done ) & KEEP=$!
trap 'kill $KEEP 2>/dev/null || true' EXIT
mkdir -p "$W/out"
( cd "$W/xnulinux" && SRC="$SRC" GPU="$CPU" OUT_DIR="$OUT" bash scripts/mk-macvm-disk.sh ) 2>&1 | tee "$W/out/mk-macvm-disk.log"
bash "$W/medion-hakintosh/scripts/mac/prepare-data-volume.sh" "$OUT/mac.img" "$W/firmware" "$ABSENTD" "$CPU" ${GPU:+"$GPU"} 2>&1 | tee "$W/out/prepare-data-volume.log"
cat "$OUT/mac.conf"
echo "IMAGE READY: $OUT"
