# The structure rules of Apple's `codesign --verify --strict` (Security, macho++.cpp) for our programs. usage: strict.py file...
import struct, sys
def thin(d, n):
    p = 32
    for _ in range(struct.unpack_from('<I', d, 16)[0]):
        c, s = struct.unpack_from('<II', d, p)
        if c == 0x19 and d[p + 8:p + 24].rstrip(b'\0') == b'__LINKEDIT': o, z = struct.unpack_from('<QQ', d, p + 40); assert o + z == len(d), n + ': __LINKEDIT does not end at the end of the file'; return
        assert c != 2, n + ': symbols before __LINKEDIT'; p += s
    raise AssertionError(n + ': no __LINKEDIT')
for f in sys.argv[1:]:
    d = open(f, 'rb').read()
    if d[:4] != b'\xca\xfe\xba\xbe': thin(d, f)
    else:
        k = struct.unpack_from('>I', d, 4)[0]; end = first = 8 + 20 * k
        for o, s, a in sorted(struct.unpack_from('>III', d, 16 + 20 * i) for i in range(k)):
            assert o >= end and a <= 15 and not any(d[end:o]) and (end == first or o - end < 1 << a), f + ': bad gap between the parts'; thin(d[o:o + s], f); end = o + s
        assert end == len(d), f + ': %d bytes after the last part' % (len(d) - end)
    print('strict rules ok:', f)
