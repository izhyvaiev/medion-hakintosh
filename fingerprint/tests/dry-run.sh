#!/bin/bash
# fingerprint.sh from start to end in Linux: pretended macOS commands, pretended chip. Checks the files that remain
set -e; H=$(cd "$(dirname "$0")" && pwd); S=$H/../src; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT; U=nobody; ID=$(id -u $U); export TT=$B ID
R=$B/root; L=$R/Library/MedionFingerprint; mkdir -p $B/fake $B/pkg/bin/MedionUnlock.app/Contents/MacOS
clang -std=gnu11 -g -fsanitize=address,undefined -w -D_GNU_SOURCE -DFP_HOME="\"$L\"" -I$S -I$H $S/main.c $S/rtfp.c $S/store.c $S/seal.c $H/fake-mac.c -lcrypto -o $B/pkg/bin/medion-fp
clang -w -I$S -I$H $H/simctl.c -o $B/ctl; export SIM=$B/chip
f() { { echo '#!/bin/bash'; sed 's,[$]B/,$TT/,g'; } > $B/fake/$1; chmod 755 $B/fake/$1; }
f uname <<< '[ "$1" = -s ] && echo Darwin || { [ "$1" = -m ] && echo arm64 || echo "Darwin test"; }'
f sw_vers <<< 'echo 26C62'; f sysctl <<< 'echo "enable=1 count=3 x=1"'; f stat <<< 'echo $ID'; f ioreg <<< 'exit 0'; f tccutil <<< 'echo "tccutil $*" >> $B/log'; f open <<< 'exit 0'
f shasum <<< 'shift 2; exec sha256sum "$@"'; f security <<< 'exit 1'; f mktemp <<< 'mkdir -p "$(dirname "${!#}")"; exec /usr/bin/mktemp "$@"'
f codesign <<< 'case "$1" in -dvvv) [ -e "$2" ] && echo "CDHash=0123456789012345678901234567890123456789" >&2; exit 0;; --verify) [ -z "$BADSIG" ] && [ -e "$3" ];; *) exit 1;; esac'
f launchctl <<'X'
L=$B/root/Library/MedionFingerprint; echo "launchctl $*" >> $B/log
case "$1" in asuser) shift 2; exec "$@";; bootstrap) touch "$B/run-$(basename "$3" .plist)";; bootout) rm -f "$B/run-${2##*/}";; print) [ -e "$B/run-${2##*/}" ];; kill) touch $B/allowed;;
kickstart) [ -e $B/run-org.medionhack.fpunlock ] && echo "keys=$([ -e $B/allowed ] && echo 1 || echo 0) box=$([ -e $B/box ] && echo 1 || echo 0)" > $L/state/helper;; esac
X
f sudo <<'X'
L=$B/root/Library/MedionFingerprint; P=$B/root/etc/pam.d/sudo_local; load() { [ ! -f $P ] || ! grep -q pam_medion $P || { [ -z "$BROKEN" ] && [ -f $L/pam_medion_fp.so ]; }; }
load || { echo "sudo: unable to initialize PAM: No such file or directory" >&2; exit 1; }
case "$*" in "-n /usr/bin/true") exit 0;; *"sudo -k -n"*) echo "sudo: a password is required" >&2; exit 1;; *"sudo -k"*) exit ${SUDOFAIL:-0};; "-H -u"*) shift 3; exec "$@";; esac
exit 1
X
echo 'exit 0' | f x; cp $B/fake/x $B/pkg/bin/medion-pamcheck; echo module > $B/pkg/bin/pam_medion_fp.so
cat > $B/pkg/bin/MedionUnlock.app/Contents/MacOS/MedionUnlock <<'X'
#!/bin/bash
case "$1" in --setup) [ -z "$PWBAD" ] || exit 1; touch $TT/box; echo x >> $TT/setups;; --forget) rm -f $TT/box;; esac
X
echo plist > $B/pkg/bin/MedionUnlock.app/Contents/Info.plist
cp -r $H/../files $H/../fingerprint.sh $B/pkg/; find $B/pkg/bin $B/pkg/files -exec chmod 700 {} +; (cd $B/pkg; find . -type f ! -name SHA256SUMS | sed 's#^\./##' | xargs sha256sum > SHA256SUMS)
n=0; ok() { n=$((n+1)); [ "$2" = "$3" ] || { echo "FAILED $1: got '$2' expected '$3'"; tail -30 $B/out; tail -25 $B/log || true; bash -n $B/fake/launchctl; ls -l $B/fake; tail -n 30 $(ls -t $R/Users/Shared/results/*.txt | head -1); exit 1; }; }
fresh() { rm -rf $R $B/run-* $B/allowed $B/box; mkdir -p $R/etc/pam.d $R/Library/Launch{Agents,Daemons} $R/private/tmp $R/Users/Shared; printf 'auth       include        sudo_local\nauth       required       pam_opendirectory.so\n' > $R/etc/pam.d/sudo; $B/ctl $SIM new ${1:-3}; }
go() { set +e; env SUDO_USER=$U FP_TEST=$B/fake FP_TEST_ROOT=$R "$@" > $B/out 2>&1 < $B/in; r=$?; set -e; if grep -qE 'Sanitizer|syntax error|command not found|unbound|No such file' $B/out; then cat $B/out; exit 1; fi; }
SH="bash $B/pkg/fingerprint.sh"; chip() { $B/ctl $SIM show | cut -d' ' -f1,2; }; pam() { [ -f $R/etc/pam.d/sudo_local ] && { grep -c pam_medion $R/etc/pam.d/sudo_local || true; } || echo none; }
# PART=1 or 2: only one half, they can run at the same time
# the chip gets its touches in one row: 9 + test, then another finger
if [ "$PART" != 2 ]; then
fresh; printf 'n\n' > $B/in; go $SH; ok "PIN not tested" "$r $(chip) $(ls $R/Library | tr '\n' ' ')" "1 used=3 ours=0 LaunchAgents LaunchDaemons "
fresh 10; printf 'y\nn\n' > $B/in; go $SH; ok "full table" "$r $(grep -c 'all places are used' $B/out) $(ls $R/Library | wc -l)" "1 1 3"
fresh; echo "auth sufficient pam_tid.so" > $R/etc/pam.d/sudo_local; $B/ctl $SIM touch aaaaaaaaaab; printf 'y\nn\nring; finger\n\ny\ny\ny\nn\n' > $B/in; go $SH
ok "finger and sudo" "$r $(chip) $(pam) $(head -3 $R/etc/pam.d/sudo_local | tail -1) $(ls $R/Library/LaunchDaemons)" "0 used=4 ours=1 1 auth sufficient pam_tid.so org.medionhack.fpguard.plist"
ok name "$(cut -d' ' -f4- $L/state/prints)" "ring finger"; ok modes "$(/usr/bin/stat -c %a $L $L/state $L/state/key $L/state/prints | tr '\n' ' ')" "755 700 600 600 "
echo > $B/in; go bash $L/fingerprint.sh guard; ok "guard leaves it" "$r $(pam)" "0 1"; go env BROKEN=1 bash $L/fingerprint.sh guard; ok "guard removes a broken line" "$r $(pam) $(cat $R/etc/pam.d/sudo_local)" "0 0 auth sufficient pam_tid.so"
# second run: finger is there, everything else
( sleep 2; for i in $(seq 40); do echo "2027-01-01 lock screen: matched" >> $L/state/events; sleep 0.25; done ) & 
$B/ctl $SIM touch b; mkfifo $B/fifo; ( printf 'y\nn\n\ny\ny\ny\ny\n'; for i in 1 2 3 4 5 6 7 8; do sleep 1; printf 'y\n'; done ) > $B/fifo & rm -f $B/in; ln -s $B/fifo $B/in; go $SH; wait; rm $B/in
M=$L/MedionUnlock.app/Contents; ok "the user can start the helper" "$(/usr/bin/stat -c %a $L/MedionUnlock.app $M $M/MacOS $M/MacOS/MedionUnlock | tr '\n' ' ')" "755 755 755 755 "
ok "second run, everything" "$r $(chip) $(pam) $(grep -c 'screen by touch: yes' $B/out) $(ls $R/Library/LaunchAgents) $(cat $L/state/client)" "0 used=4 ours=1 1 1 org.medionhack.fpunlock.plist 0123456789012345678901234567890123456789"
( sleep 2; for i in $(seq 40); do echo "2027-01-01 lock screen: matched" >> $L/state/events; sleep 0.25; done ) &
$B/ctl $SIM touch b; chmod 700 $L/MedionUnlock.app $M $M/MacOS; mkfifo $B/fifo2; ( printf 'y\nn\n\ny\ny\ny\ny\n'; for i in 1 2 3 4 5 6 7 8; do sleep 0.5; printf 'y\n'; done ) > $B/fifo2 & rm -f $B/in; ln -s $B/fifo2 $B/in; go $SH; wait; rm $B/in
ok "rights of an old installation are repaired" "$(/usr/bin/stat -c %a $L/MedionUnlock.app $M $M/MacOS | tr '\n' ' ')$(grep -c 'cannot be started' $B/out)" "755 755 755 0"
echo > $B/in; go bash $L/fingerprint.sh off; ok off "$r $(ls $L/state | grep -c ^off-)" "0 2"; go bash $L/fingerprint.sh status; ok status "$r $(grep -c 'switched off' $B/out)" "0 2"; go bash $L/fingerprint.sh on; ok on "$r $(ls $L/state | grep -c ^off- || true)" "0 0"
rm -f $B/setups; go bash $L/fingerprint.sh password; ok "new password" "$r $(wc -l < $B/setups) $(grep -c 'new password' $B/out)" "0 1 1"; go env PWBAD=1 bash $L/fingerprint.sh password; ok "wrong new password changes nothing" "$r $(wc -l < $B/setups) $([ -e $B/box ] && echo box)" "1 1 box"
SIM_ABSENT=1 go bash $L/fingerprint.sh uninstall; ok "uninstall without reader keeps the list" "$r $(chip) $(pam) $(wc -l < $L/state/prints) $([ -e $B/box ] && echo box) $([ -e $L/state/key ] && echo key)" "1 used=4 ours=1 0 1  "
go bash $L/fingerprint.sh uninstall; ok uninstall "$r $(chip) $(ls $R/Library | tr '\n' ' ')$(ls $R/Library/LaunchDaemons $R/Library/LaunchAgents | grep -c medionhack || true) $(cat $R/etc/pam.d/sudo_local)" "0 used=3 ours=0 LaunchAgents LaunchDaemons 0 auth sufficient pam_tid.so"
fi; if [ "$PART" != 1 ]; then
# a finger of Windows: as the only one in macOS, next to ours, after the chip refused to store it, in a full reader, and with the separate command
fresh; $B/ctl $SIM touch xxb; printf 'y\ny\nright; thumb\n\ny\ny\ny\nn\n' > $B/in; go $SH; ok "finger of Windows" "$r $(chip) $(pam) $(cut -d' ' -f3- $L/state/accepted) $(/usr/bin/stat -c %a $L/state/accepted)" "0 used=3 ours=0 1 right thumb 600"
$B/ctl $SIM touch wwb; printf 'y\ny\nindex\n\nn\nn\n' > $B/in; go $SH; ok "a second one" "$r $(wc -l < $L/state/accepted) $(grep -c 'from Windows, accepted' $B/out)" "0 2 3"
echo > $B/in; go bash $L/fingerprint.sh accept none; ok "accept none" "$r $(chip) $([ -e $L/state/accepted ] && echo file)" "0 used=3 ours=0 "; $B/ctl $SIM touch yy; echo little > $B/in; go bash $L/fingerprint.sh accept; ok "accept" "$r $(cut -d' ' -f3- $L/state/accepted)" "0 little"
echo > $B/in; go bash $L/fingerprint.sh uninstall; ok "uninstall leaves Windows alone" "$r $(chip) $([ -e $L ] && echo there)" "0 used=3 ours=0 "
fresh; $B/ctl $SIM touch wwwwwwwwwwwb; printf 'y\nn\nx\ny\nindex\n\nn\nn\n' > $B/in; go $SH; ok "refused by the chip, then accepted" "$r $(chip) $(wc -l < $L/state/accepted)" "0 used=3 ours=0 1"
fresh; $B/ctl $SIM touch aaaaaaaaaaxxb; printf 'y\nn\nring\n\nn\nn\n' > $B/in; $B/ctl $SIM touch aaaaaaaaaab; go $SH; $B/ctl $SIM touch xxb; printf 'y\ny\nindex\n\nn\nn\n' > $B/in; go $SH; ok "next to ours" "$r $(chip) $(wc -l < $L/state/accepted)" "0 used=4 ours=1 1"
fresh 10; $B/ctl $SIM touch xxb; printf 'y\ny\nindex\n\nn\nn\n' > $B/in; go $SH; ok "full reader, finger of Windows" "$r $(chip)" "0 used=10 ours=0"
fresh; $B/ctl $SIM touch xxx; printf 'y\ny\nindex\n\ny\n' > $B/in; go $SH; ok "wrong finger accepted: nothing stays allowed" "$r $(chip) $([ -e $L/state/accepted ] && echo file)" "1 used=3 ours=0 "
fresh; echo > $B/in; go bash $B/pkg/fingerprint.sh accept; ok "accept without installation" "$r" 1
# trouble
fresh; echo > $B/in; go bash $B/pkg/fingerprint.sh password; ok "password without installation" "$r" "1"
fresh; $B/ctl $SIM touch aaaaaaaaaab; printf 'y\nn\nx\n\ny\nn\n' > $B/in; go env BROKEN=1 $SH; ok "module does not load: sudo_local is gone again" "$r $(pam) $(grep -c 'does not accept the module' $B/out)" "0 none 1"
fresh; $B/ctl $SIM touch aaaaaaaaaab; printf 'y\nn\nx\n\ny\nn\n' > $B/in; go env SUDOFAIL=1 $SH; ok "sudo test fails" "$r $(pam)" "0 none"
fresh; $B/ctl $SIM touch aaaaaaaaaaaaaa; printf 'y\nn\nx\n\ny\n' > $B/in; go $SH; ok "wrong finger accepted: removed" "$r $(chip) $(pam)" "1 used=3 ours=0 none"
fresh; $B/ctl $SIM touch wwwwwwwww; printf 'y\nn\nx\nn\n' > $B/in; go $SH; ok "finger of Windows" "$r $(chip)" "1 used=3 ours=0"
fresh; printf 'y\n' > $B/in; go env SIM_ABSENT=1 $SH; ok "no reader" "$r $(grep -c 'reader was not found' $B/out)" "1 1"; go env BADSIG=1 $SH; ok signature "$r $(grep -c 'not accept the signatures' $B/out)" "1 1"
echo x >> $B/pkg/files/org.medionhack.fpd.plist; go $SH; ok "damaged stick" "$r $(grep -c damaged $B/out)" "1 1"
fi
echo "fingerprint.sh ${PART:+part $PART}: $n cases passed"
