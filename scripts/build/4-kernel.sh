#!/bin/bash
# Tests, then the kernel for THIS laptop's disk. A kernel built with someone else's disk values may write to the wrong place.
set -euo pipefail; . "$(dirname "$0")/env.sh"
bash "$KIT/tests/run.sh"
cd "$SH"; E=config/machine.env; v() { sed -n "s/^$1=//p" $E; }
F=$(v X1E_NVME_SAFE_FIRST) L=$(v X1E_NVME_SAFE_LAST) R=$(v X1E_NVME_LOG_RING_LBA)
[[ $F =~ ^[0-9]+$ && $L =~ ^[0-9]+$ && $R =~ ^[0-9]+$ ]] && (( F < R && R + 1023 <= L )) || die "disk values in $E are missing or wrong"
O=build/xnu-x1e/26C60/efi; rm -f $O/kc-x1e.macho $O/kc-x1e.macho.adt; G=build/kernel-build.log
echo "building, log: $SH/$G"
X1E_KC_PROFILE=26C60 X1E_MACOS_BUILD=custom JOBS=$JOBS bash tools/stage1-kc/build-kc-x1e.sh > $G 2>&1 && [ -s $O/kc-x1e.macho ] || {
  grep -nE 'error:|ndefined symbol|ERROR' $G | tail; tail -3 build/xnu-x1e/26C60/kc-build.log; die "kernel build failed"; }
python3 -I - $O/kc-x1e.macho $F $L $R <<'P'
import struct,sys
b=open(sys.argv[1],'rb').read()
for v in map(int,sys.argv[2:]):      # the driver's machine code must contain exactly this laptop's limits
    c=0
    for rd in range(31):
        for a,h in ((0x52800000,0x72a00000),(0xd2800000,0xf2a00000)):
            lo=struct.pack('<I',a|((v&0xffff)<<5)|rd); hi=struct.pack('<I',h|((v>>16)<<5)|rd); i=b.find(lo)
            while i>=0: c+=hi in b[i:i+48]; i=b.find(lo,i+4)
    print('  disk value',v,'found' if c else 'NOT FOUND')
    if not c: sys.exit(1)
P
sha256sum $O/kc-x1e.macho; echo "KERNEL OK. Next: 5-stage.sh"
