"""Only the kernel runtime library of Apple's Command Line Tools package (pinned by DroidVM), no Darling."""
import os, sys, struct, subprocess, lzma, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
D = Path(os.environ['DVM']); sys.path.insert(0, str(D / 'compat/xnu-linux/scripts'))
import importlib.util
s = importlib.util.spec_from_file_location('ac', D / 'compat/xnu-linux/scripts/setup-appleclang.py'); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
A = D / 'toolchains/linux/appleclang'; A.mkdir(parents=True, exist_ok=True); e = m.LOCK['apple']; p = A / e['file']
print('package', e['size'] // 2**20, 'MiB', flush=True)
if not p.exists():
    t = p.with_suffix('.part'); n = 8; step = e['size'] // n + 1
    with t.open('wb') as f: f.truncate(e['size'])
    def part(i):
        a, b = i * step, min((i + 1) * step, e['size']) - 1
        with urllib.request.urlopen(urllib.request.Request(e['url'], headers={'Range': f'bytes={a}-{b}'}), timeout=90) as r, t.open('r+b') as f:
            if r.status != 206: raise SystemExit('server ignored the range')
            f.seek(a)
            while d := r.read(1 << 20): f.write(d)
    with ThreadPoolExecutor(n) as x: list(x.map(part, range(n)))
    t.rename(p)
m.verified(A, e); print('checksum OK', flush=True)
out = A / 'apple-tools'; out.mkdir(exist_ok=True); lib = out / m.KERNEL_RUNTIME
if not lib.exists():
    with p.open('rb') as st:
        st.seek(e['payload_offset']); assert st.read(4) == b'pbzx'; flags, = struct.unpack('>Q', st.read(8))
        with subprocess.Popen(['cpio', '-id', '--no-absolute-filenames', '--quiet', m.KERNEL_RUNTIME, './' + m.KERNEL_RUNTIME], cwd=out, stdin=subprocess.PIPE) as c:
            while flags & 0x1000000:
                flags, ln = struct.unpack('>QQ', st.read(16)); d = st.read(ln)
                c.stdin.write(lzma.decompress(d) if d.startswith(b'\xfd7zXZ\0') else d)
            c.stdin.close()
if m.sha256(lib) != m.KERNEL_RUNTIME_SHA256: raise SystemExit('runtime checksum mismatch')
print('RUNTIME OK', lib.stat().st_size, flush=True)
