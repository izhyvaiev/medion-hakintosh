#!/bin/bash
# Mac only. Put the Medion settings, firmware, helper and Metal bundles on the Data volume INSIDE a macOS disk image.
#   prepare-data-volume.sh <mac.img> <firmware dir> <x1e-absentd> <XnuCpuMetal.bundle> [NativeAdrenoMetalV2.bundle]
# Only the image's own disk is touched: the Data volume is accepted only when its physical store is partition 2 of the
# disk that this script attached. Run it in Terminal: it asks for the Mac's password (sudo). Safe to run again.
set -euo pipefail
[ "$(uname -s)" = Darwin ] || { echo "ERROR: run this on the Mac" >&2; exit 1; }
[ $# -ge 4 ] || { sed -n '2,6p' "$0"; exit 1; }
IMG=$1 FW=$2 ABSENTD=$3 CPU=$4 GPU=${5:-}
FWDST=private/var/firmware/qcom/x1e80100/Medion/sprchrgd-14-s1
[ -f "$IMG" ] || { echo "ERROR: no image $IMG" >&2; exit 1; }
for f in qcadsp8380.mbn adsp_dtbs.elf qccdsp8380.mbn cdsp_dtbs.elf qcvss8380.mbn qcdxkmsuc8380.mbn adspr.jsn adsps.jsn adspua.jsn battmgr.jsn cdspr.jsn; do
  [ -s "$FW/$f" ] || { echo "ERROR: missing firmware file $FW/$f" >&2; exit 1; }
done
[ -f "$ABSENTD" ] || { echo "ERROR: no $ABSENTD" >&2; exit 1; }
[ -d "$CPU/Contents/MacOS" ] || { echo "ERROR: no bundle $CPU" >&2; exit 1; }
[ -z "$GPU" ] || [ -d "$GPU/Contents/MacOS" ] || { echo "ERROR: no bundle $GPU" >&2; exit 1; }
sudo -v
MNT=$(mktemp -d /tmp/medion-data.XXXXXX) DISK=""
cleanup() {
  mount | grep -q " on \(/private\)\{0,1\}$MNT " && { sudo diskutil unmount "$MNT" >/dev/null || sudo diskutil unmount force "$MNT" >/dev/null || true; }
  rmdir "$MNT" 2>/dev/null || true
  [ -z "$DISK" ] || hdiutil detach "$DISK" >/dev/null 2>&1 || hdiutil detach "$DISK" -force >/dev/null || true
}
trap cleanup EXIT
DISK=$(hdiutil attach -imagekey diskimage-class=CRawDiskImage -nomount "$IMG" | awk '/GUID_partition_scheme/{print $1; exit}')
[ -n "$DISK" ] || { echo "ERROR: $IMG did not attach as a GPT disk" >&2; exit 1; }
sleep 3
DATA=""
for v in $(diskutil list | awk '/APFS Volume/{print $NF}'); do
  i=$(diskutil info "$v")
  echo "$i" | grep -q "APFS Physical Store: *$(basename "$DISK")s2\$" || continue
  echo "$i" | grep -q "Volume Name: *Data\$" && DATA=$v
done
[ -n "$DATA" ] || { echo "ERROR: no Data volume on ${DISK}s2" >&2; exit 1; }
echo "==> image $DISK, Data volume $DATA"
sudo diskutil mount -mountPoint "$MNT" "$DATA" >/dev/null
sudo diskutil enableOwnership "$MNT" >/dev/null
[ -d "$MNT/private/var/db/dslocal" ] || { echo "ERROR: $DATA does not look like a macOS Data volume" >&2; exit 1; }
echo "==> window server settings, automatic updates off"
for p in com.apple.windowserver .GlobalPreferences; do
  for k in CAEnableFramebufferCompression CAEnableIOSurfaceCompression CAEnableDeepFramebuffer; do
    sudo defaults write "$MNT/Library/Preferences/$p" "$k" -int 0
  done
  sudo chmod 644 "$MNT/Library/Preferences/$p.plist"
done
for k in AutomaticDownload AutomaticallyInstallMacOSUpdates ConfigDataInstall CriticalUpdateInstall; do
  sudo defaults write "$MNT/Library/Preferences/com.apple.SoftwareUpdate" "$k" -bool false
done
sudo chmod 644 "$MNT/Library/Preferences/com.apple.SoftwareUpdate.plist"
echo "==> x1e-absentd"
sudo mkdir -p "$MNT/usr/local/libexec"
sudo install -o root -g wheel -m 755 "$ABSENTD" "$MNT/usr/local/libexec/x1e-absentd"
echo "==> firmware"
sudo mkdir -p "$MNT/$FWDST"
sudo cp "$FW"/*.mbn "$FW"/*.elf "$FW"/*.jsn "$MNT/$FWDST/"
sudo chown -R root:wheel "$MNT/private/var/firmware"
echo "==> Metal bundles"
B="$MNT/Library/GPUBundles"; sudo mkdir -p "$B"
sudo rm -rf "$B/XnuCpuMetal.bundle"; sudo ditto "$CPU" "$B/XnuCpuMetal.bundle"
if [ -n "$GPU" ]; then
  sudo rm -rf "$B/NativeAdrenoMetalV2.bundle"; sudo ditto "$GPU" "$B/NativeAdrenoMetalV2.bundle"
  sudo chmod -R go-w "$B/NativeAdrenoMetalV2.bundle"
  sudo codesign --force --sign - --pagesize 4096 --identifier org.x1e.NativeAdrenoMetalV2 "$B/NativeAdrenoMetalV2.bundle"
  sudo touch "$B/NativeAdrenoMetal.publish"; sudo chmod 644 "$B/NativeAdrenoMetal.publish"
else
  echo "    no native GPU bundle given: only the macos-safe and macos-gop menu entries will work"
fi
sudo chown -R root:wheel "$B"
echo "==> checks"
bad=0; ok() { if "${@:2}" >/dev/null 2>&1; then echo "  ok    $1"; else echo "  FAIL  $1"; bad=1; fi; }
ok "CPU bundle signature" codesign --verify --strict "$B/XnuCpuMetal.bundle"
[ -z "$GPU" ] || ok "GPU bundle signature" codesign --verify --strict "$B/NativeAdrenoMetalV2.bundle"
ok "x1e-absentd signature" codesign --verify "$MNT/usr/local/libexec/x1e-absentd"
for f in "$FW"/*.mbn "$FW"/*.elf "$FW"/*.jsn; do ok "$(basename "$f")" sudo cmp "$f" "$MNT/$FWDST/$(basename "$f")"; done
for p in com.apple.windowserver .GlobalPreferences; do
  ok "$p" test "$(sudo defaults read "$MNT/Library/Preferences/$p" CAEnableFramebufferCompression)" = 0
done
sudo plutil -p "$MNT/private/var/db/com.apple.xpc.launchd/disabled.plist" | grep -q '"com.apple.watchdogd" => \(1\|true\)' \
  && echo "  ok    watchdogd disabled" || { echo "  FAIL  watchdogd is not disabled (did mk-macvm-disk.sh run on this image?)"; bad=1; }
sync
[ $bad = 0 ] && echo "ALL CHECKS PASSED" || { echo "SOME CHECKS FAILED" >&2; exit 1; }
