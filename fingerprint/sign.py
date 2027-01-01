#!/usr/bin/env python3
# Ad hoc code signature for Mach-O files (thin or universal), like `codesign -s -`. usage: sign.py file identifier [--runtime] [--bundle App.app]
import hashlib, struct, sys, plistlib, os
f, ident = sys.argv[1:3]; runtime = '--runtime' in sys.argv; bundle = sys.argv[sys.argv.index('--bundle') + 1] if '--bundle' in sys.argv else None
H = lambda b: hashlib.sha256(b).digest(); blob = lambda m, d: struct.pack('>II', m, len(d) + 8) + d
special = {}
if bundle:
    os.makedirs(bundle + '/Contents/_CodeSignature', exist_ok=True)
    rules = {'^Resources/': True, '^Resources/.*\\.lproj/': {'optional': True, 'weight': 1000.0}, '^Resources/.*\\.lproj/locversion.plist$': {'omit': True, 'weight': 1100.0}, '^Resources/Base\\.lproj/': {'weight': 1010.0}, '^version.plist$': True}
    rules2 = {'.*\\.dSYM($|/)': {'weight': 11.0}, '^(.*/)?\\.DS_Store$': {'omit': True, 'weight': 2000.0}, '^(Frameworks|SharedFrameworks|PlugIns|Plug-ins|XPCServices|Helpers|MacOS|Library/(Automator|Spotlight|LoginItems))/': {'nested': True, 'weight': 10.0}, '^.*': True, '^Info\\.plist$': {'omit': True, 'weight': 20.0}, '^PkgInfo$': {'omit': True, 'weight': 20.0}, '^Resources/': {'weight': 20.0}, '^Resources/.*\\.lproj/': {'optional': True, 'weight': 1000.0}, '^Resources/.*\\.lproj/locversion.plist$': {'omit': True, 'weight': 1100.0}, '^Resources/Base\\.lproj/': {'weight': 1010.0}, '^[^/]+$': {'nested': True, 'weight': 10.0}, '^embedded\\.provisionprofile$': {'weight': 20.0}, '^version\\.plist$': {'weight': 20.0}}
    cr = plistlib.dumps({'files': {}, 'files2': {}, 'rules': rules, 'rules2': rules2}); open(bundle + '/Contents/_CodeSignature/CodeResources', 'wb').write(cr)
    special = {1: H(open(bundle + '/Contents/Info.plist', 'rb').read()), 3: H(cr)}
req = blob(0xfade0c01, struct.pack('>I', 0)); special[2] = H(req)
def sign(m):
    m = bytearray(m); assert m[:4] == b'\xcf\xfa\xed\xfe'; ftype, n, size = struct.unpack_from('<III', m, 12); p = 32; cs = le = None; text = None
    for _ in range(n):
        c, s = struct.unpack_from('<II', m, p)
        if c == 0x1d: cs = p
        if c == 0x19 and m[p + 8:p + 24].rstrip(b'\0') == b'__LINKEDIT': le = p
        if c == 0x19 and m[p + 8:p + 24].rstrip(b'\0') == b'__TEXT': text = struct.unpack_from('<QQ', m, p + 40)
        p += s
    lo, lsz = struct.unpack_from('<QQ', m, le + 40)
    if cs is None:                      # Apple's old linker leaves no room: add the load command in the header padding
        sect = min(struct.unpack_from('<I', m, q)[0] for q in sections(m)); assert 32 + size + 16 <= sect
        cs = 32 + size; struct.pack_into('<II', m, 16, n + 1, size + 16); end = (len(m) + 15) & ~15; m += b'\0' * (end - len(m)); struct.pack_into('<IIII', m, cs, 0x1d, 16, end, 0)
    off = struct.unpack_from('<I', m, cs + 8)[0]; assert off % 16 == 0 and lo <= off; del m[off:]
    pages = (off + 4095) // 4096; idb = ident.encode() + b'\0'; ns = max(special); hl = 96 if runtime else 88
    hoff = hl + len(idb) + ns * 32; cdlen = 8 + hoff - 8 + pages * 32; total = 12 + 3 * 8 + cdlen + len(req) + 8; room = (total + 15) & ~15
    struct.pack_into('<I', m, cs + 12, room); fs = off + room - lo; struct.pack_into('<Q', m, le + 48, fs); struct.pack_into('<Q', m, le + 32, (fs + 0x3fff) & ~0x3fff)
    flags = 2 | (0x10000 if runtime else 0)
    cd = struct.pack('>IIIIIIIII', 0xfade0c02, cdlen, 0x20500 if runtime else 0x20400, flags, hoff, hl, ns, pages, off) + bytes([32, 2, 0, 12]) + struct.pack('>IIIIQQQQ', 0, 0, 0, 0, 0, text[0], text[1], 1 if ftype == 2 else 0)
    if runtime: cd += struct.pack('>II', 0x1a0100, 0)
    assert len(cd) == hl; cd += idb + b''.join(special.get(i, b'\0' * 32) for i in range(ns, 0, -1))
    cd += b''.join(H(bytes(m[i * 4096:min(off, i * 4096 + 4096)])) for i in range(pages)); assert len(cd) == cdlen
    o = 36; sb = struct.pack('>III', 0xfade0cc0, total, 3) + struct.pack('>IIIIII', 0, o, 2, o + cdlen, 0x10000, o + cdlen + len(req)) + cd + req + blob(0xfade0b01, b'')
    m += sb + b'\0' * (room - total); return bytes(m), H(cd)[:20].hex()
def sections(m):
    n = struct.unpack_from('<I', m, 16)[0]; p = 32
    for _ in range(n):
        c, s = struct.unpack_from('<II', m, p)
        if c == 0x19:
            for i in range(struct.unpack_from('<I', m, p + 64)[0]):
                q = p + 72 + i * 80 + 48
                if struct.unpack_from('<I', m, q)[0]: yield q
        p += s
d = open(f, 'rb').read(); out = []
if d[:4] == b'\xca\xfe\xba\xbe':
    a = [list(struct.unpack_from('>IIIII', d, 8 + 20 * i)) for i in range(struct.unpack_from('>I', d, 4)[0])]; at = 0x4000; body = b''; head = struct.pack('>II', 0xcafebabe, len(a))
    for ct, st, o, s, al in a:
        b, h = sign(d[o:o + s]); out.append(h); body += b'\0' * (-len(body) % 0x4000)      # no filling after the last part: codesign --strict refuses the file then
        head += struct.pack('>IIIII', ct, st, at + len(body), len(b), 14); body += b
    d = head.ljust(0x4000, b'\0') + body
else: d, h = sign(d); out.append(h)
open(f, 'wb').write(d); print(os.path.basename(f), *out)
