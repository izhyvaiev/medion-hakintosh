#!/bin/bash
# Plan B for the screen: make macOS forget the saved screen mode (a copy is kept). Run:  sudo bash ~/medion/screen-reset.sh
[ "$(uname -s)" = Darwin ] || { echo "Run this in macOS."; exit 1; }
[ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] && [ "$SUDO_USER" != root ] || { echo "Please start it with sudo in front."; exit 1; }
H="$(cd "$(dirname "$0")" && pwd)"; mkdir -p "$H/results"; S=$(date +%H%M%S); P=/Library/Preferences/com.apple.windowserver.displays
defaults export $P "$H/results/displays-system-$S.plist" && defaults delete $P
sudo -u "$SUDO_USER" defaults -currentHost export com.apple.windowserver.displays "$H/results/displays-user-$S.plist" && sudo -u "$SUDO_USER" defaults -currentHost delete com.apple.windowserver.displays
sync; echo "RESULT: done. Now restart the laptop and choose macOS again."
