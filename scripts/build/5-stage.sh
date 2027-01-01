#!/bin/bash
# Collects the boot files in one folder. Copy its content to the boot partition (docs/install.md, docs/boot-menu.md).
#   5-stage.sh <folder> [daily folder]    the new kernel is the entry "macOS test"; "macOS" is the proven one in [daily folder]
set -euo pipefail; . "$(dirname "$0")/env.sh"
O=${1:?usage: 5-stage.sh <folder> [daily folder]}; N=$SH/build/xnu-x1e/26C60/efi; D=${2:-$N}
[ ! -e "$O" ] || die "$O exists; give a new folder"
mkdir -p "$O/EFI/UniXNU/Drivers" "$O/EFI/UniXNU/Payloads/test"
cp "$SH/build/efi/UniXNU.efi" "$O/EFI/UniXNU/"; cp "$SH/build/efi/DarwinBoot.efi" "$O/EFI/UniXNU/Drivers/"
for f in kc-x1e.macho kc-x1e.macho.adt kc-x1e.macho.trustcache kc-x1e.macho.gpuaddon; do cp "$D/$f" "$O/EFI/UniXNU/Payloads/"; cp "$N/$f" "$O/EFI/UniXNU/Payloads/test/"; done
cp "$KIT/config/unixnu.toml" "$O/EFI/UniXNU/"; mkdir "$O/macos"; cp "$KIT"/scripts/macos/*.sh "$O/macos/"
[ ! -s "$SH/build/video/x1e-vt-encoderd" ] || cp -r "$SH/build/video" "$O/macos/video"      # made by 6-video.sh
[ ! -s "$SH/build/fingerprint/SHA256SUMS" ] || cp -r "$SH/build/fingerprint" "$O/fingerprint"      # made by 7-fingerprint.sh
python3 "$SH/tools/check-bootargs-len.py" "$O/EFI/UniXNU/unixnu.toml"
(cd "$O" && find . -type f ! -name SHA256SUMS | sort | xargs sha256sum > SHA256SUMS); du -sh "$O"
