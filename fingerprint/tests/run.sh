#!/bin/bash
# Host tests in Linux: simulated reader, sanitizers on. No hardware is touched
set -e; H=$(cd "$(dirname "$0")" && pwd); S=$H/../src; B=$(mktemp -d); trap 'rm -rf "$B"' EXIT; cd "$B"
C="clang -std=gnu11 -g -O1 -Wall -Wextra -Wno-unused-function -fsanitize=address,undefined -fno-sanitize-recover=all -I$S -I$H -D_GNU_SOURCE"
$C $H/test-reader.c $S/rtfp.c $S/store.c $S/seal.c -lcrypto -o t1; ./t1
$C -I$H/shim -DFP_TOOL="\"$B/tool\"" -DFP_LIMIT=1000 -Wno-deprecated-declarations $H/test-pam.c -o t2; ./t2
clang -g -O1 -fsanitize=fuzzer,address,undefined -fno-sanitize-recover=all -I$S $H/fuzz.c $S/rtfp.c -o t3; ./t3 -max_total_time=${FUZZ:-40} -max_len=3000 -print_final_stats=1 -verbosity=0 2>&1 | grep -E 'ERROR|SUMMARY|number_of_executed|crash' ; [ "${PIPESTATUS[0]}" = 0 ]
# the whole program with a pretended chip that remembers its table between runs
mkdir -p home/state; $C -DFP_HOME="\"$B/home\"" $S/main.c $S/rtfp.c $S/store.c $S/seal.c $H/fake-mac.c -lcrypto -o fp; $C $H/simctl.c -o ctl; export SIM=$B/chip
n=0; ok() { n=$((n+1)); [ "$2" = "$3" ] || { echo "FAILED: $1: got '$2', expected '$3'"; cat log; exit 1; }; }
U=$(id -u nobody); run() { set +e; ./fp "$@" > log 2>&1; r=$?; set -e; if grep -qE 'Sanitizer|runtime error|Assertion' log; then cat log; exit 1; fi; }
new() { rm -f home/state/*; ./ctl chip new $1; ./fp init > /dev/null; }; show() { ./ctl chip show | cut -d' ' -f1,2; }
new 3; run info; ok info $r 0; ok counts "$(grep -c 'used, not by us' log)" 3; grep -q 'free=7 ours=0 others=3' log
./ctl chip touch aaaaaaaaaa; run enroll $U "right ring finger"; ok enroll $r 0; ok table "$(show)" "used=4 ours=1"; grep -q 'Other prints: unchanged' log
./ctl chip touch a; set +e; setsid -w ./fp match nobody > log 2>&1; r=$?; script -qec "./fp match nobody" /dev/null > log2 2>&1; r2=$?; set -e; ok "match without and with a terminal" "$r $r2" "5 42"; grep -q 'Touch the fingerprint reader' log2
./ctl chip touch bbb; set +e; for i in 1 2 3; do ./ctl chip touch bbb; script -qec "./fp match nobody" /dev/null > log2 2>&1; r=$?; done; set -e; ok "paused after wrong fingers" $r 4; rm home/state/wrong-sudo
 ./ctl chip touch a; run try $U; ok try $r 42; ./ctl chip touch b; run try $U; ok wrong $r 14; ./ctl chip touch a; run try 12345; ok otheruser $r 17
./ctl chip touch a; SIM_SCREEN=2 run match nobody; ok locked $r 3; SIM_SCREEN=0 run match nobody; ok ssh $r 3; : > home/state/off-sudo; run match nobody; ok off $r 2; rm home/state/off-sudo
SIM_ABSENT=1 run try $U; ok absent $r 19; SIM_ABSENT=1 run remove-ours; ok "absent, kept" "$r $(wc -l < home/state/prints)" "19 1"
run remove-ours; ok remove $r 0; ok after "$(show)" "used=3 ours=0"; run remove-ours; ok again $r 0
# a finger of Windows: w x y are stored by Windows
new 3; ./ctl chip touch x; run try $U; ok "Windows finger, not allowed" $r 17; ./ctl chip touch xx; run accept $U "right thumb"; ok accept "$r $(show) $(wc -l < home/state/accepted)" "0 used=3 ours=0 1"
./ctl chip touch x; run try $U; ok "accepted finger" $r 42; ./ctl chip touch w; run try $U; ok "other Windows finger" $r 14; ./ctl chip touch x; run try 12345; ok "other user" $r 17; run info; ok "info accepted" "$(grep -c 'from Windows, accepted: right thumb' log) $(grep -o 'accepted=1' log)" "1 accepted=1"
./ctl chip touch x; set +e; script -qec "./fp match nobody" /dev/null > log2 2>&1; r=$?; set -e; ok "sudo with the accepted finger" $r 42; ./ctl chip touch xx; run accept $U "thumb"; ok "twice is once" "$r $(wc -l < home/state/accepted)" "0 1"
run remove-ours; ok "Windows print stays" "$r $(show)" "0 used=3 ours=0"; run accept-none; ./ctl chip touch x; run try $U; ok "no longer accepted" "$r $(show)" "17 used=3 ours=0"
./ctl chip touch xy; run accept $U z; ok "two different fingers" "$r $([ -e home/state/accepted ] && echo file)" "14 "; ./ctl chip touch bbb; run accept $U z; ok "unknown finger" $r 14; ./ctl chip touch ""; run accept $U z; ok nobody $r 13
./ctl chip touch aaaaaaaaaa; run enroll $U ring; ./ctl chip touch a; run accept $U z; ok "our own finger" $r 15; ./ctl chip touch ww; run accept $U z; ./ctl chip touch a; run try $U; a=$r; ./ctl chip touch w; run try $U; ok "both kinds" "$a $r" "42 42"; run remove-ours; ok "only ours removed" "$r $(show)" "0 used=3 ours=0"
for k in 0 1 3; do for a in $(seq 0 1 24); do rm -f home/state/accepted; ./ctl chip touch xx; ./ctl chip fail $a $k; run accept $U x; e=$r; ./ctl chip fail -1 0; ok "accept with fault $k at $a ($e)" "$(show)" "used=3 ours=0"; [ $e = 0 ] || [ ! -e home/state/accepted ] || { echo "FAILED half accepted"; exit 1; }; done; done
new 3; ./ctl chip touch aaaaaaaaab; run enroll $U x; ok "test finger differs, print taken back" "$r $(show) $(wc -l < home/state/prints)" "13 used=3 ours=0 0"
new 3; ./ctl chip touch wwwwwwwww; run enroll $U x; ok duplicate "$r $(show)" "15 used=3 ours=0"
new 10; run enroll $U x; ok full "$r $(show)" "16 used=10 ours=0"
new 3; ./ctl chip rogue 3; ./ctl chip touch aaaaaaaaaa; run enroll $U x; ok "chip used another place" "$(show)" "used=3 ours=0"
new 3; ./ctl chip rogue 1; ./ctl chip touch aaaaaaaaaa; run enroll $U x; ok "foreign print lost is reported" "$r $(grep -c DIFFERENT log)" "4 1"
for k in 0 1 3 4; do for a in $(seq 0 3 75); do new 3; ./ctl chip touch aaaaaaaaaa; ./ctl chip fail $a $k; run enroll $U x; e=$r; ./ctl chip fail -1 0; run remove-ours; ok "clean after fault $k at $a (enroll $e)" "$r $(show)" "0 used=3 ours=0"; done; done
echo "whole program: $n cases passed"
