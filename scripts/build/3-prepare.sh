#!/bin/bash
# Boot loader, Wi-Fi sources, this machine's identity and the kernel source tree. Needs in $APPLE (from YOUR restore image, see docs/install.md):
#   kc-26C62-vma2.bin   kc-x1e.macho.trustcache
set -euo pipefail; . "$(dirname "$0")/env.sh"
for f in kc-26C62-vma2.bin kc-x1e.macho.trustcache; do [ -s "$APPLE/$f" ] || die "missing $APPLE/$f"; done
# Medion's own firmware is not in linux-firmware: folder made by scripts/windows/get-firmware.ps1
FW=${FW:-$HOME/firmware}; M=/lib/firmware/qcom/x1e80100/Medion/sprchrgd-14-s1
[ -s "$FW/qcdxkmsuc8380.mbn" ] || die "missing $FW/qcdxkmsuc8380.mbn (scripts/windows/get-firmware.ps1, then set FW)"
mkdir -p "$M"; cp "$FW"/* "$M/"
for f in /lib/firmware/qcom/gen70500_{gmu.bin,sqe.fw} /lib/firmware/ath12k/WCN7850/hw2.0/{amss,board-2,m3}.bin /lib/firmware/qca/{hmtbtfw20.tlv,hmtnv20.b112,hmtnv20.bin}; do
  [ -e "$f" ] || { [ -e "$f.zst" ] && zstd -dq -o "$f" "$(readlink -f "$f.zst")"; } || die "missing $f (package linux-firmware)"; done
cd "$SH"
bash tools/fetch-refs.sh; bash tools/build-unixnu-efi.sh
[ -f config/machine.env ] || { cp config/machine.env.example config/machine.env; chmod 600 config/machine.env; python3 tools/gen-identity.py >/dev/null; echo "identity written to config/machine.env (private, never share it)"; }
bash tools/stage5-wifi/prepare-ath12k.sh
echo "== kernel tree of DroidVM $DVM_PIN"
cd "$DVM"; WANT=$(git show $DVM_PIN:configs/env.lock.json | python3 -c 'import json,sys; print(json.load(sys.stdin)["x12377"]["k27_tree"])')
git -C out/k27/xnu checkout -q --detach $DVM_KERNEL
[ "$(git -C out/k27/xnu rev-parse 'HEAD^{tree}')" = "$WANT" ] || die "kernel tree mismatch"
P=out/x12377/un/build/platform-12377-arm64e; U=out/x12377/un/drivers; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp $U/ArmCpu/ArmCpu.cpp $P/ArmCpu/; cp $U/ArmDTPlatform/ArmDTPlatform.cpp $P/ArmDTPlatform/; git archive $DVM_PIN patches/drivers k27 | tar x -C "$T"
for x in $(sed -n 's/^for patch in \(.*\); do$/\1/p' "$T/k27/build-platform-cpu.sh"); do patch -s -F0 -p1 -d $P/ArmCpu < "$T/patches/drivers/$x.patch"; done
for x in $(grep -oE 'ArmDTPlatform-[a-z0-9-]+\.patch' "$T/k27/build-platform-rtc.sh"); do patch -s -F0 -p1 -d $P/ArmDTPlatform < "$T/patches/drivers/$x"; done
for x in ArmCpu ArmDTPlatform; do ! cmp -s $U/$x/$x.cpp $P/$x/$x.cpp || die "$x patches had no effect"; done
cd "$SH"; mkdir -p build/26C60 build/efi build/xnu-x1e/26C60/efi "$DVM/out/kc"
cp "$APPLE/kc-26C62-vma2.bin" build/26C60/kc-26C60-vma2.bin; cp "$APPLE/kc-26C62-vma2.bin" "$DVM/out/kc/kc27.bin"      # 26C62 in the project's 26C60 profile
cp "$APPLE/kc-x1e.macho.trustcache" build/efi/; cp "$APPLE/kc-x1e.macho.trustcache" build/xnu-x1e/26C60/efi/
[ -f build/xnu-x1e/.prepared ] || { FORCE=1 bash tools/stage1-kernel/prepare-tree.sh; touch build/xnu-x1e/.prepared; }
bash "$KIT/scripts/build/apply-patches.sh" all
echo "PREPARED. Fill in the disk values in $SH/config/machine.env (docs/install.md), then 4-kernel.sh"
