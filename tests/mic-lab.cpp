#include "X1EMicLab.h"
#include <cstdio>
#include <cstdlib>
#include <initializer_list>
using namespace x1e_lab;
#define T(x) do { if (!(x)) { printf("FAILED %d %s\n", __LINE__, #x); exit(1); } } while (0)
int main() {
    Cmd c = parse("w txm 404 90"); T(c.op == kWrite && c.where == kTxm && c.a == 0x404 && c.b == 0x90);
    c = parse("dsp 3 1 1"); T(c.op == kDsp && c.a == 3 && c.b == 1 && c.c == 1); T(parse("peak").op == kPeak && parse(" mic  1 ").op == kMic && parse("bank").op == kBank && parse("r chip 300f").op == kRead);
    for (const char *s : { "", " ", "x", "r", "r txm", "r txm zz", "r foo 0", "w txm 0 0", "w txm 8 0", "w rxm 400 0", "w vam 80 0", "w vam 8 0", "w vam 0 0", "w vam 400 0", "w vam e0 0", "w chip 3009 f4", "w chip 30d3 a0", "w chip 30d6 a0", "w chip 3023 7f", "w chip 3008 0", "w chip 3014 0", "w chip 3465 0", "w chip 300f 100", "w txb 1124 0", "w txb 5020 1", "r txb 5024", "r txm 401", "r txm 123456789", "mic 2", "dsp 0 1 1", "dsp 3 9 1", "dsp 3 1 0", "peak x", "r txm 400 1", "wwwwwwwwwwwwwwwwwwwwww 1" }) T(parse(s).op == kBad);
    T(parse("w vam d8 cc").op == kWrite && parse("r vam dc").op == kRead && parse("r txb 100").op == kRead); uint32_t k; T(mayWrite(kChip, 0x3409, 0, k) && k == 7); int n = 0; for (uint32_t r = 0; r < 0x10000; r++) { if (mayWrite(kChip, r, 0, k)) { n++; T(!(r >= 0x3008 && r <= 0x300D) && !(r >= 0x30C0 && r <= 0x3126) && !(r >= 0x3128 && r <= 0x31DB) && !(r >= 0x3412 && r <= 0x3416) && !(r >= 0x3418 && r <= 0x3456)); } for (uint32_t w = 0; w < 5; w++) if (mayWrite(w, r, 0, k)) T(mayRead(w, r)); }
    srand(1); for (int i = 0; i < 2000000; i++) { char b[24]; int l = rand() % 23; for (int j = 0; j < l; j++) b[j] = "rwtxmbchip 0123456789af"[rand() % 23]; b[l] = 0; c = parse(b); if (c.op == kWrite) T(mayWrite(c.where, c.a, c.b, k)); if (c.op == kRead) T(mayRead(c.where, c.a)); }
    printf("mic lab rules: OK (%d chip settings may be changed)\n", n); }
