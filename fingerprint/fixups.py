# Lists every pointer the macOS loader fills in (arm64e): where, what, how it is signed. With 2 files: compares them
import sys, struct, collections
def load(fn):
    d = open(fn, 'rb').read(); n = struct.unpack_from('<I', d, 16)[0]; o = 32; segs = []; secs = []; ch = None; syms = {}
    for _ in range(n):
        c, sz = struct.unpack_from('<II', d, o)
        if c == 0x19:
            nm = d[o+8:o+24].rstrip(b'\0').decode(); va, vs, fo, fs = struct.unpack_from('<QQQQ', d, o+24); segs.append((nm, va, vs, fo, fs)); ns = struct.unpack_from('<I', d, o+64)[0]
            for i in range(ns):
                q = o+72+80*i; secs.append((d[q:q+16].rstrip(b'\0').decode(), *struct.unpack_from('<QQ', d, q+32)))
        elif c == 0x80000034: ch = struct.unpack_from('<II', d, o+8)[0]
        elif c == 2:
            so, k, st, _x = struct.unpack_from('<IIII', d, o+8)
            for i in range(k):
                a, t, s, ds, v = struct.unpack_from('<IBBHQ', d, so+16*i)
                if t & 0xe == 0xe and not t & 0xe0: syms[v] = d[st+a:d.index(b'\0', st+a)].decode()
        o += sz
    assert ch, 'no chained fixups'; ver, so, io, sy, ni, fmt, sf = struct.unpack_from('<7I', d, ch); assert fmt == 1
    imp = []
    for i in range(ni):
        w, = struct.unpack_from('<I', d, ch+io+4*i); p = ch+sy+(w >> 9); imp.append((d[p:d.index(b'\0', p)].decode(), w & 255, w >> 8 & 1))
    base = [s for s in segs if s[0] == '__TEXT'][0][1]; sec = lambda v: next((s[0] for s in secs if s[1] <= v < s[1]+s[2]), '?'); R = []; F = set()
    k, = struct.unpack_from('<I', d, ch+so)
    for si in range(k):
        x, = struct.unpack_from('<I', d, ch+so+4+4*si)
        if not x: continue
        q = ch+so+x; sz, ps, pf, seg, mx, pc = struct.unpack_from('<IHHQIH', d, q); F.add(pf); stride = {1: 8, 9: 8, 12: 8}[pf]
        for pg in range(pc):
            st, = struct.unpack_from('<H', d, q+22+2*pg)
            if st == 0xffff: continue
            a = segs[si][3] + pg*ps + st
            while True:
                r, = struct.unpack_from('<Q', d, a); auth, bind = r >> 63, r >> 62 & 1; nx = r >> 51 & 0x7ff; va = a - segs[si][3] + segs[si][1]
                if bind: tgt = imp[r & (0xffffff if pf == 12 else 0xffff)][0]
                else:
                    t = (r & 0xffffffff) + base if auth else (r & (1 << 43)-1) + (base if pf in (9, 12) else 0); tgt = syms.get(t) or '<'+sec(t)+'>'
                    assert any(s[1] <= t < s[1]+s[2] for s in secs), 'target outside'
                sig = ('IA IB DA DB'.split()[r >> 49 & 3], hex(r >> 32 & 0xffff), 'addr' if r >> 48 & 1 else '-') if auth else ('plain',)
                R.append((sec(va), tgt, *sig))
                if not nx: break
                a += nx*stride
    return F, imp, R
A = [load(f) for f in sys.argv[1:]]
for f, (F, imp, R) in zip(sys.argv[1:], A):
    print(f, 'format', F, 'imports', len(imp), 'pointers', len(R)); [print('   %3d x' % n, k) for k, n in sorted(collections.Counter((r[0], *r[2:]) for r in R).items())]
if len(A) == 2:
    a, b = (collections.Counter(x[2]) for x in A); print('only in first:', dict(a-b)); print('only in second:', dict(b-a)); print('imports different:', {i[0] for i in A[0][1]} ^ {i[0] for i in A[1][1]})
