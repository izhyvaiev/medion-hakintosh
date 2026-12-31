#!/bin/bash
# Applies every patch whose target exists. Safe to run again: an applied patch is recognised and skipped.
#   apply-patches.sh          Snapdragon-Hackintosh
#   apply-patches.sh all      also the trees that exist only after 3-prepare.sh (kernel, platform driver, Wi-Fi, DroidVM)
set -euo pipefail; . "$(dirname "$0")/env.sh"
[ "$(git -C "$SH" rev-parse HEAD)" = "$SH_PIN" ] || die "$SH is not at $SH_PIN"
[ "$(git -C "$ACER" rev-parse HEAD)" = "$ACER_PIN" ] || die "$ACER is not at $ACER_PIN"
S=$SH/.medion-patches
if [ ! -f "$S" ]; then
  [ -z "$(git -C "$SH" status --porcelain --untracked-files=no)" ] || die "$SH has changes of its own; start from a clean checkout"
  for p in "$ACER"/patches/000{1,4,5,6}-*.patch "$KIT"/patches/snapdragon-hackintosh/*.patch; do git -C "$SH" apply "$p"; echo "  $(basename "$p")"; done
  echo "$SH_PIN" > "$S"; grep -qx .medion-patches "$SH/.git/info/exclude" || echo .medion-patches >> "$SH/.git/info/exclude"
else echo "  Snapdragon-Hackintosh: already patched"; fi
[ "${1:-}" = all ] || exit 0
outer() { # folder, patch
  if patch -s -R -p1 -f --dry-run -d "$1" < "$2" >/dev/null 2>&1; then echo "  $(basename "$2"): already applied"
  else patch -s -p1 -f --dry-run -d "$1" < "$2" >/dev/null || die "$(basename "$2") does not fit $1"; patch -s -p1 -d "$1" < "$2"; echo "  $(basename "$2")"; fi; }
B=$SH/build
outer "$B/xnu-x1e" "$KIT/patches/kernel/0001-xnu-core-and-cluster-idle.patch"
outer "$B/xnu-x1e" "$KIT/patches/kernel/0002-platform-hardware-clock.patch"
outer "$B/xnu-x1e" "$KIT/patches/kernel/0004-xnu-nullfs.patch"
for p in "$KIT"/patches/ath12kwifi/*.patch; do outer "$B/ath12k/src" "$p"; done
outer "$DVM" "$KIT/patches/macos-droidvm/0001-kc-build-best-fit-data-segments.patch"
rm -f "$B/ath12k/obj/src_nw_mainline.o" "$B/ath12k/obj/src_nw_wifi.o" "$B/ath12k/obj/ath12k_mac.o"      # the object cache does not notice changed sources
for f in "$B"/xnu-x1e/platform/ArmCpu/ArmCpu.cpp "$B"/xnu-x1e/26C60/platform/ArmCpu/ArmCpu.cpp; do
  [ ! -f "$f" ] || python3 "$KIT/scripts/build/fix-armcpu-irq-order.py" "$f"; done
outer "$B/xnu-x1e" "$KIT/patches/kernel/0003-xnu-light-and-deep-sleep.patch"      # last: it expects the fixed ArmCpu.cpp
