# Independent look at the signatures: every page hash, every special slot, sizes. usage: check-sign.py file [App.app]
import hashlib, struct, sys
d = open(sys.argv[1], 'rb').read(); app = sys.argv[2] if len(sys.argv) > 2 else None; be = lambda b, o, f: struct.unpack_from('>' + f, b, o)
def one(m):
    n, = struct.unpack_from('<I', m, 16); p = 32; end = 0
    for _ in range(n):
        c, s = struct.unpack_from('<II', m, p)
        if c == 0x1d: off, size = struct.unpack_from('<II', m, p + 8)
        if c == 0x19: vs, fo, fs = struct.unpack_from('<QQQ', m, p + 32); end = max(end, fo + fs); assert fs <= vs
        p += s
    assert off + size == end == len(m), (off, size, end, len(m)); sb = m[off:off + size]; magic, total, cnt = be(sb, 0, 'III'); assert magic == 0xfade0cc0 and total <= size
    blobs = {be(sb, 12 + 8 * i, 'I')[0]: be(sb, 16 + 8 * i, 'I')[0] for i in range(cnt)}; cd = sb[blobs[0]:]; cd = cd[:be(cd, 4, 'I')[0]]
    _, _, ver, flags, ho, io, ns, nc, lim = be(cd, 0, 'IIIIIIIII'); hs, ht, _, ps = cd[36:40]; assert (hs, ht, ps, lim) == (32, 2, 12, off) and nc == (off + 4095) // 4096
    for i in range(nc): assert hashlib.sha256(m[i * 4096:min(off, (i + 1) * 4096)]).digest() == cd[ho + 32 * i:ho + 32 * i + 32], i
    sl = lambda k: cd[ho - 32 * k:ho - 32 * k + 32]; r = sb[blobs[2]:]; assert hashlib.sha256(r[:be(r, 4, 'I')[0]]).digest() == sl(2)
    if app: assert ns == 3 and hashlib.sha256(open(app + '/Contents/Info.plist', 'rb').read()).digest() == sl(1) and hashlib.sha256(open(app + '/Contents/_CodeSignature/CodeResources', 'rb').read()).digest() == sl(3)
    return cd[io:cd.index(b'\0', io)].decode(), hex(ver), hex(flags), hashlib.sha256(cd).hexdigest()[:40]
if d[:4] == b'\xca\xfe\xba\xbe':
    for i in range(be(d, 4, 'I')[0]): ct, st, o, s, al = be(d, 8 + 20 * i, 'IIIII'); assert o % (1 << al) == 0; print(hex(ct), hex(st), *one(d[o:o + s]))
else: print(*one(d))
