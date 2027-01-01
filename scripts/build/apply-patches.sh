#!/bin/bash
# Applies every patch whose target exists. Safe to run again, also after a git pull that brought new patches.
#   apply-patches.sh          Snapdragon-Hackintosh
#   apply-patches.sh all      also the trees that exist only after 3-prepare.sh (kernel, platform driver, Wi-Fi, DroidVM)
set -euo pipefail; . "$(dirname "$0")/env.sh"
[ "$(git -C "$SH" rev-parse HEAD)" = "$SH_PIN" ] || die "$SH is not at $SH_PIN"
[ "$(git -C "$ACER" rev-parse HEAD)" = "$ACER_PIN" ] || die "$ACER is not at $ACER_PIN"
S=$SH/.medion-patches
if [ ! -f "$S" ]; then
  [ -z "$(git -C "$SH" status --porcelain --untracked-files=no)" ] || die "$SH has changes of its own; start from a clean checkout"
  for p in "$ACER"/patches/000{1,4,5,6}-*.patch; do git -C "$SH" apply "$p"; echo "  $(basename "$p")"; done
  printf '%s\n' "$SH_PIN" 0000 > "$S"; grep -qx .medion-patches "$SH/.git/info/exclude" || echo .medion-patches >> "$SH/.git/info/exclude"
elif [ "$(wc -l < "$S")" = 1 ]; then echo 0021 >> "$S"; fi      # patched before this file kept count
last=$(tail -1 "$S")
for p in "$KIT"/patches/snapdragon-hackintosh/*.patch; do n=$(basename "$p"); [[ ${n%%-*} > $last ]] || continue
  git -C "$SH" apply "$p"; echo "${n%%-*}" >> "$S"; echo "  $n"; done
[ "$(tail -1 "$S")" != "$last" ] || echo "  Snapdragon-Hackintosh: already patched"
[ "${1:-}" = all ] || exit 0
there() { patch -s -R -p1 -f --dry-run -d "$1" < "$2" >/dev/null 2>&1; }      # folder, patch: already applied?
outer() { # folder, patch
  if there "$1" "$2"; then echo "  $(basename "$2"): already applied"
  else patch -s -p1 -f --dry-run -d "$1" < "$2" >/dev/null || die "$(basename "$2") does not fit $1"; patch -s -p1 -d "$1" < "$2"; echo "  $(basename "$2")"; fi; }
series() { # folder, patches that build on each other: only what comes after the newest one that is there
  local d=$1 i n=0; shift; local a=("$@"); for ((i=${#a[@]}; i>0; i--)); do if there "$d" "${a[i-1]}"; then n=$i; break; fi; done
  [ $n = 0 ] || echo "  up to $(basename "${a[n-1]}"): already applied"; for ((i=n; i<${#a[@]}; i++)); do outer "$d" "${a[i]}"; done; }
B=$SH/build; K3=$KIT/patches/kernel/0003-xnu-light-and-deep-sleep.patch; K5=$KIT/patches/kernel/0005-xnu-supplies-off-in-deep-sleep.patch
KN=("$K3" "$K5" "$KIT"/patches/kernel/000[6-9]-*.patch); first=1      # 0001 is inside 0003; once one of the later ones is there, it no longer matches
for p in "${KN[@]}"; do if there "$B/xnu-x1e" "$p"; then first=; fi; done
[ -z "$first" ] || outer "$B/xnu-x1e" "$KIT/patches/kernel/0001-xnu-core-and-cluster-idle.patch"
outer "$B/xnu-x1e" "$KIT/patches/kernel/0002-platform-hardware-clock.patch"
outer "$B/xnu-x1e" "$KIT/patches/kernel/0004-xnu-nullfs.patch"
series "$B/ath12k/src" "$KIT"/patches/ath12kwifi/*.patch
series "$DVM" "$KIT"/patches/macos-droidvm/*.patch
rm -f "$B/ath12k/obj/src_nw_mainline.o" "$B/ath12k/obj/src_nw_wifi.o" "$B/ath12k/obj/ath12k_mac.o" "$B/ath12k/obj/ath12k_wmi.o" "$B/ath12k/obj/ath12k_wifi7_dp_rx.o" \
  "$B"/ath12k/obj/src_nw_awdl_bridge.o* "$B"/ath12k/obj/*lx_rt.o*      # the object cache does not notice changed sources
for f in "$B"/xnu-x1e/platform/ArmCpu/ArmCpu.cpp "$B"/xnu-x1e/26C60/platform/ArmCpu/ArmCpu.cpp; do
  [ ! -f "$f" ] || python3 "$KIT/scripts/build/fix-armcpu-irq-order.py" "$f"; done
series "$B/xnu-x1e" "${KN[@]}"      # last: it expects the fixed ArmCpu.cpp
