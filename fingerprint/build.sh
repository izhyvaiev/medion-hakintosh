#!/bin/bash
# Builds everything for macOS in Linux (arm64) and signs it ad hoc. TOOLCHAINS = folder with sdks/MacOSX26.1.sdk and
# linux/toolchain/bin (see docs/development.md), OUT = result
set -e; H=$(cd "$(dirname "$0")" && pwd); S=$H/src; B=${OUT:-/tmp/fpbuild}; rm -rf $B; mkdir -p $B; cd $B
T=${TOOLCHAINS:?}; SDK=$T/sdks/MacOSX26.1.sdk; LD=$T/linux/toolchain/bin/aarch64-apple-darwin-ld
F="-target arm64-apple-macos14.0 -isysroot $SDK -O2 -Wall -Wextra -Werror -fstack-protector-strong -D_FORTIFY_SOURCE=2 -Wno-unused-command-line-argument -fuse-ld=lld -Wl,-adhoc_codesign"
clang $F -std=c11 -Wno-deprecated-declarations -c $S/usb_mac.c -o usb.o
for x in rtfp store seal session main; do clang $F -std=c11 -c $S/$x.c -o $x.o; done
clang $F -fobjc-arc -c $S/daemon.m -o daemon.o
clang $F usb.o rtfp.o store.o seal.o session.o main.o daemon.o -framework Foundation -framework CoreFoundation -framework IOKit -framework OpenDirectory -lbsm -o medion-fp
A=MedionUnlock.app; mkdir -p $A/Contents/MacOS
cat > $A/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>MedionUnlock</string>
<key>CFBundleIdentifier</key><string>org.medionhack.fpunlock</string>
<key>CFBundleExecutable</key><string>MedionUnlock</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAccessibilityUsageDescription</key><string>Types your password into the lock screen after your finger was recognised.</string>
</dict></plist>
P
clang $F -Wno-deprecated-declarations -fobjc-arc $S/agent.m seal.o store.o session.o -framework AppKit -framework ApplicationServices -framework Security -framework LocalAuthentication -framework IOKit -lbsm -o $A/Contents/MacOS/MedionUnlock
clang $F -std=c11 $S/pamcheck.c -lpam -o medion-pamcheck
# The sudo module for both kinds of programs. sudo itself is arm64e: Apple's linker, as for the sound plug-in
clang $F -std=c11 -fvisibility=hidden -bundle $S/pam.c -lpam -o pam64
clang ${F/arm64-/arm64e-} -std=c11 -fvisibility=hidden -c $S/pam.c -o pame.o 2>/dev/null || clang -target arm64e-apple-macos14.0 -isysroot $SDK -O2 -Wall -Wextra -fvisibility=hidden -c $S/pam.c -o pame.o
mkdir -p stubs; sed "s#^L = {#L = {'libpam': 'usr/lib/libpam.2.tbd', #; s#for n, p in L.items()#for n, p in sorted(L.items(), key=lambda x: x[0] != 'libSystem')#" $H/make-stubs.py > make-stubs.py
python3 make-stubs.py $SDK stubs $LD pame.o
$LD -bundle -arch arm64e -platform_version macos 14.0 26.1 -fixup_chains -headerpad 0x400 -o pame pame.o stubs/{libpam,libSystem}.dylib 2>&1 | grep -v 'directory not found' || true
llvm-lipo -create pam64 pame -output pam_medion_fp.so
{ python3 $H/sign.py medion-fp org.medionhack.fp --runtime; python3 $H/sign.py medion-pamcheck org.medionhack.pamcheck
  python3 $H/sign.py pam_medion_fp.so org.medionhack.pam; python3 $H/sign.py $A/Contents/MacOS/MedionUnlock org.medionhack.fpunlock --runtime --bundle $A; } | tee cdhash.txt
for x in medion-fp medion-pamcheck pam_medion_fp.so $A/Contents/MacOS/MedionUnlock; do python3 -I $H/tests/strict.py $x; done
python3 -I $H/fixups.py pame 2>&1 | tail -15; llvm-lipo -archs pam_medion_fp.so; for x in medion-fp medion-pamcheck pam_medion_fp.so $A/Contents/MacOS/MedionUnlock; do echo "== $x"; llvm-otool -L $x | tail -n +2; done
llvm-nm -gU pam_medion_fp.so; ls -l
