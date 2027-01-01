# Stand-in libraries for linking: name and version from Apple's .tbd, only the symbols the given objects need. usage: sdk outdir ld objects...
import sys, re, subprocess
sdk, out, ld, *objs = sys.argv[1:]
need = set()
for o in objs: need |= set(subprocess.run(['llvm-nm', '-uj', o], capture_output=True, text=True, check=True).stdout.split())
L = {'libSystem': 'usr/lib/libSystem.B.tbd', 'CoreAudio': 'System/Library/Frameworks/CoreAudio.framework/CoreAudio.tbd', 'CoreFoundation': 'System/Library/Frameworks/CoreFoundation.framework/CoreFoundation.tbd', 'IOKit': 'System/Library/Frameworks/IOKit.framework/IOKit.tbd'}
left = need - {'___dso_handle'}  # that one the linker makes itself
for n, p in L.items():
    t = open(f'{sdk}/{p}').read(); name = re.search(r"install-name:\s*'?([^'\s]+)", t).group(1); g = lambda k: (re.search(k + r":\s*'?([\d.]+)", t) or [0, '1.0'])[1].replace('0', '1.0') if k[0] == 'c' and re.search(k + r":\s*'?0\b", t) else (re.search(k + r":\s*'?([\d.]+)", t) or [0, '1.0'])[1]
    words = set(re.findall(r'[A-Za-z0-9_$.]+', t)); s = sorted(x for x in left if x in words); left -= set(s)
    a = '.section __TEXT,__text\n.p2align 2\n' + ''.join(f'.globl {x}\n{x}:\n ret\n' for x in s if not x.startswith(('_kCF', '_kIO', '__os_log_default', '_mach_task_self_', '___CFConstant', '___stack_chk_guard')))
    a += '.section __DATA,__data\n.p2align 3\n' + ''.join(f'.globl {x}\n{x}:\n .quad 0\n' for x in s if x.startswith(('_kCF', '_kIO', '__os_log_default', '_mach_task_self_', '___CFConstant', '___stack_chk_guard')))
    if n == 'libSystem': a += '.globl dyld_stub_binder\ndyld_stub_binder:\n .quad 0\n'
    open(f'{out}/{n}.s', 'w').write(a); subprocess.run(['clang', '-target', 'arm64e-apple-macos14.0', '-c', f'{out}/{n}.s', '-o', f'{out}/{n}.o'], check=True)
    subprocess.run([ld, '-dylib', '-arch', 'arm64e', '-platform_version', 'macos', '14.0', '26.1', '-install_name', '/usr/lib/system/libsystem_kernel.dylib' if n == 'libSystem' else name, '-current_version', g('current-version'), '-compatibility_version', g('compatibility-version'), '-o', f'{out}/{n}.dylib', f'{out}/{n}.o'] + ([f'{out}/libSystem.dylib'] if n != 'libSystem' else []), check=True)
    if n == 'libSystem': subprocess.run([ld.replace('-ld', '-install_name_tool'), '-id', name, f'{out}/{n}.dylib'], check=True)
    print(n, name, g('current-version'), len(s), 'symbols')
print('unknown symbols:', left); sys.exit(bool(left))
