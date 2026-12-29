# Versions and folders shared by the build scripts. Sourced, not run. Folders can be changed in the environment.
KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export SH="${SH:-$HOME/Snapdragon-Hackintosh}"                      # sqlsec/Snapdragon-Hackintosh
export DVM="${DVM:-$HOME/Documents/Github/xnulinux-dvm}"            # Droid-VM/macOS-DroidVM, the project expects it exactly here
export ACER="${ACER:-$HOME/hackintosh-sfa14-x1e}"                   # brucekomike/hackintosh-sfa14-x1e
export APPLE="${APPLE:-$HOME/apple-local}"                          # your own files from the 26C62 restore image, never share them
SH_PIN=c0d3d9870e02ab16f64d8cd9a497426002b2ec89
ACER_PIN=b3774dea834f15971ed07822fff3841f51d51d45
DVM_PIN=524d27b                                                     # newer DroidVM changes clash with this version of the project
DVM_KERNEL=2681bf7
JOBS="${JOBS:-$(nproc)}"
die() { echo "ERROR: $*" >&2; exit 1; }
