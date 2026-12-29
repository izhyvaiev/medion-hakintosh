#!/usr/bin/env python3
"""Toolchain and kernel environment of macOS-DroidVM on an ARM Linux host, without its Darling/AppleClang part (Intel only).
Uses DroidVM's own setup-env.py steps and applies the ARM changes listed in the Acer SFA14-11 guide, section 4.2."""
import importlib.util, json, os, re, subprocess, sys
from pathlib import Path

R = Path(os.environ['DVM'])
spec = importlib.util.spec_from_file_location('setup_env', R / 'scripts/setup-env.py')
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
JOBS = int(os.environ.get('JOBS', os.cpu_count()))
t = m.LOCK['toolchain']; linux = m.ROOT / t['linux']; sdk = m.ROOT / t['sdk']; llvm = m.LOCK['host']['llvm']['bin']
print('== SDKs', flush=True); m.sdks()
print('== cctools and MIG', flush=True)
src = m.ROOT / 'toolchains/linux-sources'
m.run(sys.executable, m.COMPAT / 'scripts/setup-linux.py', 'fetch', '--sources', src)
if not (linux / 'bin/linux-toolchain.json').exists():
    m.run(sys.executable, m.COMPAT / 'scripts/setup-linux.py', 'build', '--sources', src, '--sdk', sdk, '--output', linux, '--llvm-bin', llvm, '--jobs', JOBS)
b = linux / 'bin26'; b.mkdir(exist_ok=True)
for n in ('xcrun', 'target-clang', 'target-clang++', 'target-iig', 'plutil', 'ditto'):
    if not (b / n).is_symlink(): (b / n).symlink_to(m.COMPAT / 'linux/darwin-tool.py')
c = json.loads((linux / 'bin/linux-toolchain.json').read_text())
c.update(t['bin26'], sdk=str(sdk), sdk_version=json.loads((sdk / 'SDKSettings.json').read_text())['Version'], sdk_settings_sha256=m.sha256(sdk / 'SDKSettings.json'))
(b / 'linux-toolchain.json').write_text(json.dumps(c, indent=2) + '\n')
print('== kernel environment', flush=True)
orig = m.gunyah_mk
def gunyah_mk():
    orig()
    p = m.X / 'gunyah-linux.mk'; s = p.read_text()
    s = s.replace('/usr/lib/x86_64-linux-gnu/libbsd.a /usr/lib/x86_64-linux-gnu/libmd.a', '-lbsd -lmd').replace('x86_64-linux-gnu', 'aarch64-linux-gnu')
    s, n = re.subn(r'(?m)^((?:override )?LINUX_HOST_CFLAGS\s*:?=)', r'\1 -D__arm64__=1 -fsigned-char', s)
    if n != 1: raise SystemExit(f'gunyah-linux.mk: {n} LINUX_HOST_CFLAGS lines')
    p.write_text(s)
m.gunyah_mk = gunyah_mk
class A: jobs = JOBS
m.x12377(A)
print('TOOLCHAIN OK', flush=True)
