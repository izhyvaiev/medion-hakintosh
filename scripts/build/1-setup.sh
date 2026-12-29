#!/bin/bash
# Packages, sources at the tested versions, patches. Ubuntu on Arm64 (WSL or installed), as root: takes a few GB.
set -euo pipefail; . "$(dirname "$0")/env.sh"
[ "$(uname -m)" = aarch64 ] || die "this needs an Arm64 Linux"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >/dev/null
apt-get install -y -q --no-install-recommends ca-certificates curl git python3 python3-venv python3-pip build-essential clang lld llvm llvm-dev \
  llvm-21 clang-21 lld-21 llvm-21-dev cmake ninja-build meson bison flex nasm gperf autoconf automake libtool pkg-config patch gdisk uuid-dev \
  libbsd-dev libmd-dev libssl-dev zlib1g-dev unifdef tcsh pax ccache glslang-tools rsync zstd xz-utils unzip bc file cpio m4 mtools \
  python3-mako python3-yaml python3-packaging 7zip linux-firmware
get() { [ -d "$2" ] || git clone -q "$1" "$2"; }
get https://github.com/sqlsec/Snapdragon-Hackintosh.git "$SH"; git -C "$SH" checkout -q "$SH_PIN"
get https://github.com/brucekomike/hackintosh-sfa14-x1e.git "$ACER"; git -C "$ACER" checkout -q "$ACER_PIN"
get https://github.com/Droid-VM/macOS-DroidVM.git "$DVM"
bash "$KIT/scripts/build/apply-patches.sh"
echo "SETUP OK. Next: 2-toolchain.sh"
