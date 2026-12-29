#!/bin/bash
# Cross toolchain, SDKs and kernel environment of macOS-DroidVM on Arm64 Linux. Long: downloads and compiles.
set -euo pipefail; . "$(dirname "$0")/env.sh"; export JOBS
cd "$DVM"; python3 "$KIT/scripts/build/toolchain.py"; python3 -B "$KIT/scripts/build/runtime.py"
echo "TOOLCHAIN OK. Next: 3-prepare.sh"
