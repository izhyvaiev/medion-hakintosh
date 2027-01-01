#!/bin/bash
# Fingerprint reader of the MEDION 14 S1 Elite in macOS: store a finger, sudo by touch, unlock the screen by touch.
#   sudo bash /Volumes/MACBOOT/fingerprint/fingerprint.sh              everything, step by step (about 10 minutes, can be repeated)
#   sudo bash /Library/MedionFingerprint/fingerprint.sh status         what is installed, which places in the reader are used
#   sudo bash /Library/MedionFingerprint/fingerprint.sh off | on       switch touch off and on again (also: off sudo, off unlock)
#   sudo bash /Library/MedionFingerprint/fingerprint.sh accept         use a finger in macOS that Windows stored (accept none = no longer)
#   sudo bash /Library/MedionFingerprint/fingerprint.sh password       after you changed your login password: store the new one
#   sudo bash /Library/MedionFingerprint/fingerprint.sh uninstall      removes everything: our prints, the password, the sudo line, the programs
export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin${FP_TEST:+:$FP_TEST}; [ -n "$FP_TEST" ] && PATH=$FP_TEST:$PATH
T=$FP_TEST_ROOT                  # only for the dry run on another system
H=/Library/MedionFingerprint; MOD=$H/pam_medion_fp.so; PL=$T/etc/pam.d/sudo_local; PS=$T/etc/pam.d/sudo; TAG="# medion-fingerprint: touch first, the password always remains. Remove with fingerprint.sh uninstall"
D=org.medionhack.fpd; A=org.medionhack.fpunlock; G=org.medionhack.fpguard; APP=$H/MedionUnlock.app; AX=$APP/Contents/MacOS/MedionUnlock
PD=$T/Library/LaunchDaemons/$D.plist; PA=$T/Library/LaunchAgents/$A.plist; PG=$T/Library/LaunchDaemons/$G.plist; ST=$T$H/state; FP=$T$H/medion-fp
[ "$(uname -s)" = Darwin ] && [ "$(id -u)" = 0 ] || { echo "Please run in macOS with sudo"; exit 1; }
umask 022; CMD=${1:-install}; O=/dev/null
say() { echo "$*" | tee -a "$O"; }
yes_no() { local a; while :; do read -r -p "$1 [y/n] " a || return 1; case "$a" in y|Y|yes) echo "$1 yes" >> "$O"; return 0;; n|N|no) echo "$1 no" >> "$O"; return 1;; esac; done; }

# ---- sudo line: switch off, and test. sudo loads the module at every start, also for root, so this test needs no password
line_there() { [ -f "$PL" ] && grep -qF "$MOD" "$PL"; }
pam_off() { line_there || return 0; local n; n=$(mktemp "$PL.XXXXXX") || n=
  if [ -n "$n" ]; then grep -vF "$MOD" "$PL" | grep -vF "# medion-fingerprint:" > "$n"
    if grep -q '[^[:space:]]' "$n"; then chmod 444 "$n"; mv -f "$n" "$PL"; else rm -f "$n" "$PL"; fi; fi
  if line_there; then rm -f "$PL"; fi; ! line_there; }          # last resort: without this file macOS uses its own rules
sudo_ok() { sudo -n /usr/bin/true > /dev/null 2>&1; }

if [ "$CMD" = guard ]; then      # at every start: if sudo cannot load the module, take the line out
  line_there || exit 0; n=0; while [ $n -lt 3 ]; do [ -f "$T$MOD" ] && sudo_ok && exit 0; n=$((n+1)); [ -n "$FP_TEST" ] || sleep 5; done
  pam_off; echo "$(date) sudo did not work with the fingerprint line, line removed" >> "$ST/guard.log"; exit 0; fi

U=$SUDO_USER; ID=$(id -u "$U" 2>/dev/null); CON=$(stat -f %u /dev/console 2>/dev/null)
case "$CMD" in install|status|on|off|accept|password|uninstall) ;; *) echo "Use: fingerprint.sh [status | off | on | accept | password | uninstall]"; exit 64;; esac
[ -n "$U" ] && [ "${ID:-0}" -ge 501 ] && [ "$ID" = "$CON" ] || { echo "Please log in at the laptop itself, open Terminal and use sudo there"; exit 1; }
as_user() { launchctl asuser "$ID" sudo -H -u "$U" "$@"; }
svc_stop() { launchctl bootout "gui/$ID/$A" > /dev/null 2>&1; launchctl bootout "system/$D" > /dev/null 2>&1; local n=0
  while launchctl print "system/$D" > /dev/null 2>&1 || launchctl print "gui/$ID/$A" > /dev/null 2>&1; do sleep 0.5; n=$((n+1)); [ $n -lt 16 ] || return 1; done; return 0; }

# A finger that Windows stored: two touches, then only this one entry of the reader is allowed. The reader itself is not changed
guest() { local n r c=0; read -r -p "Name of this finger (for example: right thumb): " n; n=$(printf '%s' "${n:-finger}" | tr -cd 'A-Za-z0-9 ' | cut -c1-38)
  while :; do "$FP" accept "$ID" "${n:-finger}" 2>&1 | tee -a "$O"; r=${PIPESTATUS[0]}; c=$((c+1))
    case $r in 0|15) return 0;; 14) say "The reader does not know this finger, or these were two different ones.";; 18) return 1;; *) say "That did not work (code $r), nothing was changed.";; esac
    [ $c -lt 4 ] && yes_no "Try again?" || return 1; done; }

case "$CMD" in
accept) [ -x "$FP" ] && [ -d "$ST" ] || { echo "Not installed. Start fingerprint.sh from MACBOOT first."; exit 1; }
  if [ "$2" = none ]; then "$FP" accept-none && echo "Fingers of Windows are no longer accepted in macOS. Windows keeps them."; exit $?; fi
  guest; exit $?;;
off|on) w=${2:-both}; case "$w" in both|sudo|unlock) ;; *) echo "off or on, then sudo, unlock or nothing"; exit 64;; esac; [ -d "$ST" ] || { echo "Not installed"; exit 1; }
  for x in sudo unlock; do [ "$w" = both ] || [ "$w" = $x ] || continue; if [ "$CMD" = off ]; then : > "$ST/off-$x"; chmod 600 "$ST/off-$x"; else rm -f "$ST/off-$x" "$ST/wrong-$x"; fi; echo "$x by touch: $CMD"; done
  [ "$CMD" = off ] || launchctl kickstart -k "gui/$ID/$A" > /dev/null 2>&1; exit 0;;
password) [ -x "$T$AX" ] && [ -f "$PA" ] || { echo "Screen unlock is not installed. sudo by touch needs no stored password."; exit 1; }
  # the old one stays until the new one was checked by macOS
  as_user "$T$AX" --setup || { echo "Nothing was changed. Is this the password you log in with now?"; exit 1; }
  launchctl kickstart -k "gui/$ID/$A" > /dev/null 2>&1; echo "Done. Touch works with the new password."; exit 0;;
status) [ -x "$FP" ] || { echo "Not installed"; exit 1; }; "$FP" info
  line_there && echo "sudo by touch: installed$([ -e "$ST/off-sudo" ] && echo ', switched off')" || echo "sudo by touch: not installed"
  [ -f "$PA" ] && echo "screen by touch: installed$([ -e "$ST/off-unlock" ] && echo ', switched off'); $(cat "$ST/helper" 2>/dev/null)" || echo "screen by touch: not installed"
  tail -5 "$ST/events" "$ST/guard.log" 2>/dev/null; exit 0;;
uninstall) [ -d "$T$H" ] || { echo "Not installed"; exit 0; }; BAD=0
  pam_off && sudo_ok && echo "sudo: back to the password only" || { echo "ATTENTION: please check sudo in a second window before you close this one"; BAD=1; }
  if [ -x "$T$AX" ]; then as_user "$T$AX" --forget || as_user security delete-generic-password -s $A > /dev/null 2>&1; as_user security find-generic-password -s $A > /dev/null 2>&1 && { echo "The encrypted password is still in the keychain: open Keychain Access and delete \"$A\""; BAD=1; } || echo "stored password: removed"; fi
  svc_stop; launchctl bootout "system/$G" > /dev/null 2>&1; rm -f "$PD" "$PA" "$PG"; rm -f "$ST/key"          # without this key a left-over copy of the password is worthless
  [ -d "$T$APP" ] && as_user tccutil reset All $A > /dev/null 2>&1; rm -rf "$T$APP" "$T$MOD"
  if "$FP" remove-ours; then rm -rf "$T$H"; echo "Programs and settings removed. Other prints in the reader were not touched."
  else echo "Our prints could not all be removed. The small program and its list stay in $H: restart, then run uninstall again."; BAD=1; fi
  echo "If MedionUnlock is still listed in System Settings > Privacy & Security, select it there and press the minus button."; exit $BAD;; esac

# ---- guided installation
[ -t 0 ] || [ -n "$FP_TEST" ] || { echo "Please run this in a Terminal window"; exit 1; }
S=$(cd "$(dirname "$0")" && pwd); [ -d "$S/bin" ] || S=$S/fingerprint; [ -f "$S/SHA256SUMS" ] && [ -d "$S/bin" ] || { echo "The folder with the programs is missing. Start this from the stick: /Volumes/MACBOOT/fingerprint/fingerprint.sh"; exit 1; }
RD=$T/Users/Shared/results; mkdir -p "$RD"; O=$RD/fingerprint-$(date +%H%M%S).txt; rm -f "$O"; : > "$O"
W=$(mktemp -d "$T/private/tmp/fp.XXXXXX") || exit 1; ARMED=
finish() { [ -n "$ARMED" ] && { pam_off; echo "sudo line taken back"; }; rm -rf "$W"; rm -f "$T/etc/pam.d/medion-fp-check"; chmod a+r "$O" 2>/dev/null; sync; }
trap finish EXIT; trap 'say interrupted; exit 1' TERM HUP; trap 'echo; say interrupted; exit 1' INT
{ date; uname -v; sw_vers; sysctl kern.boottime machdep.x1e_sleep; } >> "$O" 2>&1
say "== 1 Checks"
[ "$(uname -m)" = arm64 ] && sysctl -n machdep.x1e_sleep > /dev/null 2>&1 || { say "STOP: this is not the Medion with our macOS kernel"; exit 1; }
B=$(sw_vers -buildVersion); [ "$B" = 26C62 ] || { say "This was made for macOS 27.3 (26C62), here it is $B."; yes_no "Go on anyway?" || exit 1; }
cp -R "$S/bin" "$S/files" "$S/SHA256SUMS" "$S/fingerprint.sh" "$W/" && ( cd "$W" && grep -E '  (bin/|files/|fingerprint\.sh$)' SHA256SUMS | shasum -a 256 -c - ) >> "$O" 2>&1 || { say "STOP: the files on the stick are damaged, copy them again"; exit 1; }
# The stick is mounted for root only, and cp keeps that. The helper runs as the user, who must be able to open its folders
find "$W" -name '._*' -delete; chown -R 0:0 "$W"; find "$W/bin" "$W/files" -type d -exec chmod 755 {} +; find "$W/bin" "$W/files" -type f -exec chmod 644 {} +; chmod 755 "$W/bin/medion-fp" "$W/bin/medion-pamcheck" "$W/bin/pam_medion_fp.so" "$W/bin/MedionUnlock.app/Contents/MacOS/MedionUnlock"
# our own ad hoc signatures. If macOS does not accept one, it signs the file itself (codesign is part of macOS)
sig() { codesign --verify --strict "$W/bin/$1" >> "$O" 2>&1 && return 0; say "note: $1 is signed again on this laptop"; codesign -f -s - -i "$2" $3 "$W/bin/$1" >> "$O" 2>&1 && codesign --verify --strict "$W/bin/$1" >> "$O" 2>&1; }
sig medion-fp org.medionhack.fp "--options runtime" && sig medion-pamcheck org.medionhack.pamcheck && sig pam_medion_fp.so org.medionhack.pam && sig MedionUnlock.app $A "--options runtime" || { say "STOP: macOS does not accept the signatures"; exit 1; }
cat <<'X'

The reader stores fingers in its own chip, and Windows Hello most likely uses the same chip.
This program never deletes prints of Windows. Still, be prepared that Windows may ask you to set up the finger again.
For that you need your Windows PIN: in Windows, lock the screen (Win+L) and sign in once with the PIN, not the finger.
X
yes_no "Did you test the Windows PIN, and does it work?" || { say "Please do that first, then start this again. Nothing was changed."; exit 1; }

say "== 2 Places in the reader (only looking)"
# On the first run the program works from the temporary folder and writes nothing
"$W/bin/medion-fp" info > "$W/info" 2>&1; r=$?; tee -a "$O" < "$W/info"
[ $r = 0 ] || { case $r in 19) say "STOP: the reader was not found. Restart the laptop (not sleep) and try again.";; 20) say "STOP: another program uses the reader.";; *) say "STOP: the reader does not answer as expected (code $r).";; esac; exit 1; }
num() { sed -n "s/.*[ ]*$1=\([0-9]*\).*/\1/p" "$2" | tail -1; }
own() { [ -f "$ST/prints" ] && grep -q "^A $ID " "$ST/prints"; }
guests() { [ -f "$ST/accepted" ] && grep -q "^$ID " "$ST/accepted"; }
have() { own || guests; }
if ! have && [ "$(num free "$W/info")" = 0 ] && [ "$(num others "$W/info")" = 0 ]; then say "STOP: all places are used, nothing was changed. Remove one finger in Windows (Settings > Accounts > Sign-in options), then start this again."; exit 1; fi

mkdir -p "$T$H" "$ST" && chown 0:0 "$T$H" "$ST" && chmod 755 "$T$H" && chmod 700 "$ST" || exit 1
[ ! -L "$T$H" ] && [ ! -L "$ST" ] || { say "STOP: $H is a link"; exit 1; }
put() { cp "$1" "$2.new" && chown 0:0 "$2.new" && chmod "$3" "$2.new" && mv -f "$2.new" "$2"; }   # never half a file
put "$W/bin/medion-fp" "$FP" 755 && put "$W/fingerprint.sh" "$T$H/fingerprint.sh" 755 && "$FP" init >> "$O" 2>&1 || { say "STOP: installation failed"; exit 1; }

say "== 3 Your finger"
own && say "A finger for macOS is stored already."
if [ "$(num others "$W/info")" -gt 0 ] 2>/dev/null; then
  guests && say "A finger from Windows is accepted already."
  echo "Windows has fingers in this reader. You can allow one of them in macOS too, it stays as it is for Windows."
  if yes_no "Use $(guests && echo another || echo a) finger from Windows?"; then guest || say "No finger from Windows was added."; fi
fi
if have; then :
elif [ "$(num free "$W/info")" = 0 ]; then say "STOP: all places are used. Allow a finger from Windows, or remove one in Windows."; exit 1
else
  echo "Choose a finger that you do NOT use in Windows, for example the ring finger. The same finger is refused by the chip."
  read -r -p "Name of the finger (for example: right ring finger): " NAME; NAME=$(printf '%s' "${NAME:-finger}" | tr -cd 'A-Za-z0-9 ' | cut -c1-38)
  echo "Touch lightly, do not press. Lift the finger after every beep and move it a little each time."
  n=0; while :; do "$FP" enroll "$ID" "${NAME:-finger}" 2>&1 | tee "$W/enroll"; r=${PIPESTATUS[0]}; grep -vE '^.?  [0-9]+ of' "$W/enroll" >> "$O"; n=$((n+1))
    case $r in 0) break;; 4) say "ATTENTION: another print in the reader changed while storing. Please stop here and check the finger in Windows."; "$FP" info | tee -a "$O"; exit 1;;
    15) say "The chip knows this finger already, from Windows."; if yes_no "Use it as Windows stored it?"; then guest && break; fi;; 16) exit 1;; 18) say "Cancelled, nothing was stored."; exit 1;; *) say "That did not work (code $r), nothing was stored.";; esac
    [ $n -lt 4 ] && yes_no "Try again?" || exit 1; done
fi
n=0; while :; do echo; read -r -p "Now the opposite test: press Enter, then touch with a finger that is NOT allowed here. " _; "$FP" try "$ID" > "$W/try" 2>&1; r=$?
  case $r in 14) say "RESULT: other finger rejected, right"; break;;
  42) say "RESULT: FINGER ACCEPTED"; yes_no "Was it really a finger you did not store or allow?" && { say "STOP: the reader accepts a wrong finger. Everything is removed again."; "$FP" accept-none; "$FP" remove-ours | tee -a "$O"; exit 1; };;
  *) say "No result (code $r).";; esac; n=$((n+1)); [ $n -lt 4 ] || { say "STOP: the test did not work"; exit 1; }; done

say "== 4 sudo by touch"
SUDO=no
pam_part() { local r n
  grep -qE '^[[:space:]]*auth[[:space:]]+include[[:space:]]+sudo_local' "$PS" || { say "This macOS does not use sudo_local, left out."; return 1; }
  [ ! -L "$PL" ] || { say "sudo_local is a link, left out."; return 1; }
  pam_off; sudo_ok || { say "The sudo test does not work even without our change, left out."; return 1; }
  put "$W/bin/pam_medion_fp.so" "$T$MOD" 755 || return 1
  printf 'auth sufficient %s check\nauth required pam_deny.so\naccount required pam_permit.so\n' "$MOD" > "$T/etc/pam.d/medion-fp-check"
  "$W/bin/medion-pamcheck" medion-fp-check >> "$O" 2>&1; r=$?; rm -f "$T/etc/pam.d/medion-fp-check"; [ $r = 0 ] || { say "macOS cannot load the module (code $r), sudo was not touched."; return 1; }
  put "$W/files/$G.plist" "$PG" 644 || return 1
  # From here on: taken back on any problem, when this window closes, and by a second process after 6 minutes
  ARMED=1; rm -f "$T$H/.sudo-ok"; : > "$W/armed"
  ( trap '' HUP INT TERM; n=0; while [ $n -lt 72 ] && [ -e "$W/armed" ] && kill -0 $$ 2>/dev/null; do sleep 5; n=$((n+1)); done; [ -e "$T$H/.sudo-ok" ] || pam_off ) > /dev/null 2>&1 &
  n=$(mktemp "$PL.XXXXXX") || return 1
  { echo "$TAG"; echo "auth       sufficient     $MOD"; [ ! -f "$PL" ] || cat "$PL"; } > "$n"; chmod 444 "$n"; mv -f "$n" "$PL"
  sudo_ok || { pam_off; say "sudo does not accept the module, taken back."; return 1; }
  r=$(sudo -u "$U" sudo -k -n /usr/bin/true 2>&1); echo "sudo -n as user: $r" >> "$O"; case "$r" in ''|*"password is required"*) ;; *) pam_off; say "sudo reports: $r. Taken back."; return 1;; esac
  say "The module loads in sudo. Now try it:"; echo "Touch the reader with your finger when sudo asks for it. To test a finger from Windows, use that one."
  n=0; while ! sudo -u "$U" sudo -k /usr/bin/true; do n=$((n+1)); [ $n -lt 2 ] || { pam_off; say "sudo test failed, taken back."; return 1; }; done
  yes_no "Did sudo accept the FINGER (without a password)?" && say "RESULT: sudo by touch works" || { say "RESULT: sudo did not take the finger"; tail -3 "$ST/events" >> "$O" 2>/dev/null; pam_off; return 1; }
  echo; echo "Now the way with the password: press Ctrl-C when the finger is asked for, then type your macOS password."
  trap : INT; sudo -u "$U" sudo -k /usr/bin/true; r=$?; trap 'echo; say interrupted; exit 1' INT       # this Ctrl-C is meant for sudo, not for us
  [ $r = 0 ] && yes_no "Did that work with the PASSWORD?" && say "RESULT: the password still works" || { say "RESULT: the way with the password did not work, taken back"; pam_off; return 1; }
  line_there && sudo_ok || { say "The line is no longer there (too slow?). Start this again."; return 1; }
  : > "$T$H/.sudo-ok"; rm -f "$W/armed"; ARMED=; launchctl bootout "system/$G" > /dev/null 2>&1; launchctl bootstrap system "$PG" >> "$O" 2>&1; return 0; }
echo "With this, sudo asks for a touch first (10 seconds). Ctrl-C or waiting brings the password question. Over ssh only the password is asked."
if yes_no "Set this up?"; then if pam_part; then SUDO=yes; else pam_off; ARMED=; rm -f "$W/armed"; rm -f "$PG"; fi; fi

say "== 5 Unlock the screen by touch"
UNL=no
unlock_part() { local n r old new c
  [ "$(codesign -dvvv "$T$APP" 2>&1 | sed -n 's/^CDHash=//p')" = "$(codesign -dvvv "$W/bin/MedionUnlock.app" 2>&1 | sed -n 's/^CDHash=//p')" ] && old=1 || old=0
  svc_stop || { say "An old helper does not stop. Restart and try again."; return 1; }
  # the same version stays where it is, otherwise macOS would forget the permission
  if [ $old = 0 ]; then rm -rf "$T$APP.new" && cp -R "$W/bin/MedionUnlock.app" "$T$APP.new" && chown -R 0:0 "$T$APP.new" && rm -rf "$T$APP" && mv "$T$APP.new" "$T$APP" || return 1; fi
  codesign --verify --strict "$T$APP" >> "$O" 2>&1 || { say "Signature of the helper is wrong."; return 1; }
  find "$T$APP" -type d -exec chmod 755 {} +; find "$T$APP" -type f -exec chmod 644 {} +; chmod 755 "$T$AX"      # an earlier version left folders only root could open
  as_user test -x "$T$AX" && as_user test -r "$T$APP/Contents/Info.plist" || { say "The helper cannot be started by the user $U (file rights)."; return 1; }
  new=$(codesign -dvvv "$T$APP" 2>&1 | sed -n 's/^CDHash=//p'); [ ${#new} = 40 ] || { say "No code hash."; return 1; }
  ( umask 077; printf %s "$new" > "$ST/client.new" ) && mv -f "$ST/client.new" "$ST/client"; rm -f "$ST/helper"
  put "$W/files/$D.plist" "$PD" 644 && put "$W/files/$A.plist" "$PA" 644 || return 1
  launchctl bootstrap system "$PD" >> "$O" 2>&1 && launchctl bootstrap "gui/$ID" "$PA" >> "$O" 2>&1 || { say "The services do not start."; return 1; }
  helper() { rm -f "$ST/helper"; launchctl kickstart -k "gui/$ID/$A" > /dev/null 2>&1; n=0; while [ ! -f "$ST/helper" ] && [ $n -lt 50 ]; do sleep 0.5; n=$((n+1)); done; cat "$ST/helper" 2>/dev/null || echo "no answer"; }
  r=$(helper); echo "helper: $r" >> "$O"; case "$r" in keys=*) ;; *) say "The helper does not answer the root service ($r)."; return 1;; esac
  c=0; while case "$r" in keys=1*) false;; *) true;; esac; do
    launchctl kill USR1 "gui/$ID/$A" > /dev/null 2>&1; as_user open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility" > /dev/null 2>&1
    cat <<X

MedionUnlock must be allowed to type into the lock screen. Please do this (names as in the English macOS 27.3, they may differ a little):
  1. System Settings > Privacy & Security > System & App Protection Override
  2. If MedionUnlock is not in the list: plus button, then Shift-Command-G, paste  $APP  and add it
  3. macOS first offers control of single apps only. That was NOT enough for the lock screen on a sister laptop:
     choose the full override for MedionUnlock, confirm the warnings, and do not choose "ask every time"
  4. If MedionUnlock also appears under Privacy & Security > Accessibility, switch it on there too
This is a wide permission: it covers all apps. Only this one small program gets it, and you can take it back at any time.
X
    read -r -p "Press Enter when done (or type s to leave this part out). " n; [ "$n" != s ] || return 1; r=$(helper); say "permission: $r"; c=$((c+1)); [ $c -lt 5 ] || { say "The permission did not arrive."; return 1; }; done
  c=0; while case "$r" in *box=1*) false;; *) true;; esac; do echo; echo "The helper types your login password after a match, so it needs it once. It is checked, encrypted and put into your login keychain."
    as_user "$T$AX" --setup; r=$(helper); echo "helper: $r" >> "$O"; c=$((c+1)); [ $c -lt 4 ] || { say "No password stored."; return 1; }; done
  rm -f "$ST/off-unlock" "$ST/wrong-unlock"; hits() { grep -c 'lock screen: matched' "$ST/events" 2>/dev/null; }
  c=0; while :; do n=$(hits); echo; echo "Test: lock the screen with Control-Command-Q, wait 2 seconds, then touch the reader. Do not type."; read -r -p "Back here? Press Enter. " _
    if [ "$(hits)" -gt "${n:-0}" ] 2>/dev/null; then yes_no "Did the screen open without typing?" && { say "RESULT: screen unlock by touch works"; break; }; say "matched, but the password did not arrive"; else say "no match was recorded: $(tail -1 "$ST/events" 2>/dev/null)"; fi
    c=$((c+1)); [ $c -lt 3 ] && yes_no "Once more?" || { say "RESULT: screen unlock does NOT work"; return 1; }; done
  c=$(sysctl -n machdep.x1e_sleep | tr ' ' '\n' | sed -n 's/^count=//p' | head -1); n=$(hits); echo; echo "Last test, with sleep: close the lid for about 30 seconds, open it, wait until the lock screen is there, count to 5, touch the reader."
  read -r -p "Back here? Press Enter (or type s to leave it out). " r
  if [ "$r" != s ]; then r=$(sysctl -n machdep.x1e_sleep | tr ' ' '\n' | sed -n 's/^count=//p' | head -1); [ "$(hits)" -gt "${n:-0}" ] 2>/dev/null && say "RESULT: touch after lid sleep works (sleeps: $c -> $r)" || say "RESULT: touch after lid sleep did NOT work (sleeps: $c -> $r)"; fi
  return 0; }
cat <<'X'
Please read this before you decide:
 - It is a convenience. Your login password is stored on the laptop, encrypted. A program with root rights could get it.
 - After a restart you always type the password yourself. After 5 wrong fingers only the password works.
 - MedionUnlock needs a wide permission in System Settings. sudo by touch (part 4) works without all this.
X
if yes_no "Set this up?"; then if unlock_part; then UNL=yes; else svc_stop; rm -f "$PD" "$PA"; [ -x "$T$AX" ] && as_user "$T$AX" --forget > /dev/null 2>&1; say "Screen unlock is not active, its stored password was deleted."; fi; fi

say "== 6 At the end"
"$FP" info 2>&1 | tee -a "$O"
# nobody may hold the reader now, otherwise the USB hub cannot rest
if ioreg -l -w0 -r -n "Realtek USB2.0 Finger Print Bridge" > "$W/reg" 2>/dev/null; then say "programs holding the reader: $(sed -n 's/.*"IOUserClientCreator" = "pid [0-9]*, \(.*\)"/\1/p' "$W/reg" | sort -u | tr '\n' ' ')(none is best)"; fi
{ echo "== history"; cat "$ST/events"; } >> "$O" 2>/dev/null
say "RESULT: finger stored, sudo by touch: $SUDO, screen by touch: $UNL"
echo "Next time in Windows: check that the Windows finger still works."; echo "Switch off: sudo bash $H/fingerprint.sh off     Remove everything: sudo bash $H/fingerprint.sh uninstall"
printf '\a'; echo "Finished. Saved: $O"
