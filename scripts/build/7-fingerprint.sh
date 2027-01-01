#!/bin/bash
# Optional: the fingerprint programs, docs/fingerprint.md. Result: build/fingerprint, which 5-stage.sh puts next to the boot files.
set -euo pipefail; . "$(dirname "$0")/env.sh"
O=$SH/build/fingerprint; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
TOOLCHAINS="${TOOLCHAINS:-$DVM/toolchains}" OUT="$T/b" bash "$KIT/fingerprint/build.sh"
rm -rf "$O"; mkdir -p "$O/bin"; cp -r "$KIT/fingerprint/files" "$KIT/fingerprint/fingerprint.sh" "$KIT/fingerprint/LICENSE" "$KIT/fingerprint/README.md" "$O/"
cp -r "$T"/b/{medion-fp,medion-pamcheck,pam_medion_fp.so,MedionUnlock.app} "$O/bin/"
(cd "$O" && find . -type f ! -name SHA256SUMS | sed 's#^\./##' | sort | xargs sha256sum > SHA256SUMS); echo "done: $O"
