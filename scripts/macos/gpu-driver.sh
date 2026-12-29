#!/bin/bash
# Medion, macOS: install the rebuilt graphics driver. In Terminal:  sudo bash ~/medion/gpu-driver.sh
# Later:  sudo bash /Users/Shared/gpu-driver.sh old     (previous driver back, then restart)
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS on the Medion."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "Please start it with sudo in front."; exit 1; }
sysctl -n debug.x1e_jack >/dev/null 2>&1 || { echo "This is not the Medion."; exit 1; }
G=/Library/GPUBundles; D=$G/NativeAdrenoMetalV2.bundle; S=/Users/Shared; K=$S/NativeAdrenoMetalV2-before.bundle; X=/usr/local/libexec/x1e-gpu-guard.sh; P=/Library/LaunchDaemons/org.medion.gpuguard.plist
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p $S/results; L=$S/results/gpu-driver-$(date +%H%M%S).txt
log() { echo "$(date +%H:%M:%S) $*" >> "$L"; sync; }
put() { rm -rf $G/.new.bundle; cp -R "$1" $G/.new.bundle && chown -R root:wheel $G/.new.bundle && chmod -R go-w $G/.new.bundle && codesign --verify --strict $G/.new.bundle >> "$L" 2>&1 || { rm -rf $G/.new.bundle; return 1; }
  rm -rf $D && mv $G/.new.bundle $D && sync; }
back() { launchctl bootout system/org.medion.gpuguard 2>/dev/null; rm -f $P $X; put $K && log "previous driver is back" && echo "The previous graphics driver is back."; }
if [ "$1" = old ]; then [ -d $K ] || { echo "There is no saved driver."; exit 1; }; back && echo "Please restart."; exit; fi
F=$H/NativeAdrenoMetalV2.bundle.tgz; [ -f "$F" ] || { echo "NativeAdrenoMetalV2.bundle.tgz is missing next to this script. It comes from the other Mac."; exit 1; }
(cd "$H" && shasum -a 256 -c NativeAdrenoMetalV2.bundle.tgz.sha256) >> "$L" 2>&1 || { echo "The file is damaged, nothing was changed."; exit 1; }
T=$(mktemp -d /tmp/x1e-gpu.XXXXXX); trap 'rm -rf "$T"' EXIT; tar -xzf "$F" -C "$T" || exit 1
N=$T/NativeAdrenoMetalV2.bundle; lipo -archs $N/Contents/MacOS/NativeAdrenoMetalV2 | grep -qw arm64e || { echo "Wrong file format, nothing was changed."; exit 1; }
codesign --force --sign - --pagesize 4096 --identifier org.x1e.NativeAdrenoMetalV2 $N >> "$L" 2>&1
[ -d $K ] || cp -R $D $K || { echo "Could not save the old driver, nothing was changed."; exit 1; }
codesign --verify --strict $K >> "$L" 2>&1 || { echo "The saved copy is not valid, nothing was changed."; exit 1; }
[ "$0" -ef $S/gpu-driver.sh ] || cp "$0" $S/gpu-driver.sh
log "old $(shasum -a 256 $D/Contents/MacOS/* | cut -c1-16) new $(shasum -a 256 $N/Contents/MacOS/* | cut -c1-16)"
put $N || { echo "Installing failed."; [ -d $D ] || back; exit 1; }
echo "Installed. The desktop still runs on the old one, only newly opened apps use the new one."
echo; read -r -p "Open Telegram or another app that crashed before. Does it look right? (yes/no) " A; log "app: $A"
read -r -p "Open Safari with YouTube, and Photo Booth. Do they look right? (yes/no) " B; log "others: $B"
case "$A$B" in *[nN]*) /usr/bin/log show --last 6m --style compact --predicate 'eventMessage CONTAINS "AIR compile failed" OR eventMessage CONTAINS "newRenderPipelineState"' 2>/dev/null | tail -60 >> "$L"
  back; log "RESULT: put back"; echo "Close the apps you just opened. Details are in the result file."; exit 1;; esac
# One guarded start: if the desktop does not stay up, the old driver comes back by itself
mkdir -p /usr/local/libexec
cat > $X <<G
#!/bin/bash
sleep 100; a=\$(pgrep -x WindowServer); sleep 60; b=\$(pgrep -x WindowServer)
if [ -n "\$a" ] && [ "\$a" = "\$b" ] && pgrep -x Dock >/dev/null; then echo "\$(date) desktop is stable" >> "$L"; rm -f $P $X; exit 0; fi
echo "\$(date) desktop NOT stable (\$a/\$b), previous driver back" >> "$L"
rm -rf $D && cp -R $K $D && chown -R root:wheel $D && chmod -R go-w $D; rm -f $P $X; sync; reboot
G
chown root:wheel $X; chmod 755 $X
cat > $P <<G
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Label</key><string>org.medion.gpuguard</string><key>ProgramArguments</key><array><string>/bin/bash</string><string>$X</string></array><key>RunAtLoad</key><true/></dict></plist>
G
chown root:wheel $P; chmod 644 $P; plutil -lint $P >> "$L"; log "RESULT: installed, guarded start prepared"
echo; echo "Good. Now restart into macOS. If the desktop does not come up, wait 3 minutes: the old driver returns by itself and the laptop restarts."
