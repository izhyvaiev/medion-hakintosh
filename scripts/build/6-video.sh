#!/bin/bash
# The macOS side of hardware video decoding: helper, test player and test clips, all in $SH/build/video. 5-stage.sh takes them along.
# Needs ffmpeg with libx264, libx265, libvpx and libsvtav1. The clips are test patterns with checksums from a software decoder.
set -euo pipefail; . "$(dirname "$0")/env.sh"
SRC=$SH/tools/stage1-kc/native-video; O=$SH/build/video; SDK=${SDK:-$DVM/toolchains/sdks/MacOSX26.1.sdk}; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
[ -d "$SDK" ] || die "missing $SDK (2-toolchain.sh, or set SDK)"
command -v ffmpeg >/dev/null || die "ffmpeg is missing"
mkdir -p "$O"; F="-target arm64-apple-macos14.0 -isysroot $SDK -std=c++20 -fobjc-arc -O2 -Wall -Wno-deprecated-declarations -I$SRC -I$SRC/daemon -fuse-ld=lld -Wl,-adhoc_codesign"
for x in Foundation IOKit CoreMedia CoreVideo VideoToolbox; do F="$F -framework $x"; done
clang++ $F "$SRC/daemon/x1e_vt_encoderd.mm" -o "$O/x1e-vt-encoderd" & A=$!
clang++ $F -framework AVFoundation "$SRC/daemon/vt_dec_e2e.mm" -o "$O/vt_dec_e2e" & B=$!
wait $A || die "the helper does not compile"; wait $B || die "the test player does not compile"
cp "$SRC/daemon/com.x1e.vt-encoderd.plist" "$O/"
gcc -O2 -o "$T/sum" "$KIT/scripts/build/checksums.c"
clip() { # name, pixel format, bits, size, rate, seconds, encoder...
  local n=$1 p=$2 b=$3 s=$4 r=$5 d=$6; shift 6; [ -s "$O/$n.mp4.fnv" ] && return
  ffmpeg -nostdin -y -hide_banner -loglevel error -f lavfi -i testsrc2=s=$s:r=$r:d=$d "$@" -pix_fmt $p "$O/$n.mp4" 2>"$T/$n.log" || { cat "$T/$n.log"; return 1; }
  ffmpeg -nostdin -hide_banner -loglevel error -i "$O/$n.mp4" -fps_mode passthrough -f rawvideo -pix_fmt $p - | "$T/sum" ${s/x/ } $b > "$T/$n.fnv"
  [ "$(wc -l < "$T/$n.fnv")" = $((r * d)) ] && mv "$T/$n.fnv" "$O/$n.mp4.fnv" && echo "  $n"; }
H="1920x1080 60 4"; VP="-c:v libvpx-vp9 -deadline realtime -cpu-used 8 -row-mt 1"; X5="-c:v libx265 -preset ultrafast -x265-params log-level=error -tag:v hvc1"; J=()
clip h264 yuv420p 8 $H -c:v libx264 -preset veryfast -profile:v high & J+=($!)
clip hevc8 yuv420p 8 $H $X5 & J+=($!)
clip hevc10 yuv420p10le 10 $H $X5 & J+=($!)
for j in "${J[@]}"; do wait $j || die "a clip failed"; done; J=()
clip vp9 yuv420p 8 $H $VP -b:v 6M & J+=($!)
clip vp9-10 yuv420p10le 10 $H $VP -b:v 6M -profile:v 2 & J+=($!)
clip vp9-4k yuv420p 8 3840x2160 30 2 $VP -tile-columns 2 -b:v 12M & J+=($!)
clip av1 yuv420p 8 $H -c:v libsvtav1 -preset 11 -b:v 6M & J+=($!)
clip av1-10 yuv420p10le 10 $H -c:v libsvtav1 -preset 11 -b:v 6M & J+=($!)
for j in "${J[@]}"; do wait $j || die "a clip failed"; done
ls -l "$O"; echo "VIDEO OK. Run 5-stage.sh again to take it along"
