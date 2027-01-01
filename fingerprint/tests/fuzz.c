// The reader answers with arbitrary bytes and lengths. Nothing may be read or written out of bounds, nothing may run for ever,
// no command outside the list may leave, above all never "delete all", and a match needs our full label.
#include "rtfp.h"
#include <stdlib.h>
#include <string.h>
typedef struct { const uint8_t *d; size_t n; uint64_t t; unsigned steps, places; uint8_t last[12]; bool label; } F;
static const char L[1][FP_LABEL + 1] = { "MDN1ABCDEFGHIJKLMNOPQRSTUVWX" };
static const uint8_t G[1][FP_ID] = { { 0xf5, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32 } };
static uint8_t b(F *f) { if (!f->n) return 0; f->n--; return *f->d++; }
static bool info(void *c, uint8_t o[8]) { memset(o, 0, 8); return b(c) != 1; }
static bool out(void *c, const uint8_t *h, size_t n) {
    F *f = c; if (++f->steps > 20000) abort();
    if (n == 32) return b(f) != 1;
    if (n != 12) abort();
    unsigned op = h[0] << 8 | h[1];
    static const unsigned good[] = { 0x0505, 0x0507, 0x0513, 0x0520, 0x050f, 0x4506, 0x4508, 0x450d, 0x450e, 0x4510, 0x4522, 0x8521 };
    unsigned i = 0; while (i < 12 && good[i] != op) i++; if (i == 12) abort();
    if (op == 0x050f && (h[2] >= 32 || h[3] || h[4] || h[5])) abort();
    memcpy(f->last, h, 12); return b(f) != 1;
}
static long in(void *c, uint8_t *d, size_t cap, unsigned w) {
    F *f = c; (void)w; if (++f->steps > 20000) abort();
    uint8_t k = b(f); unsigned want = f->last[10] | f->last[11] << 8;
    if (k == 1) return -1; if (k == 2) return 0; if (k == 3) return (long)cap + 1;
    size_t n = k == 4 ? b(f) : k == 5 ? cap : want > 1 ? want : 1;
    memset(d, 0, n); if (k & 0x80) { for (size_t i = 0; i < n && i < 64; i++) d[i] = b(f); }
    if (k & 0x20) { if (f->last[1] == 0x0e && n >= 70) { d[35] = 1; memcpy(d + 37, G[0], 33); } if (f->last[1] == 0x22 && n >= 34) { d[0] = 0; memcpy(d + 1, G[0], 33); } }
    if (k & 0x40) { if (n >= 2) d[1] = f->last[1] == 0x0d ? 10 : 0xff; if (f->last[1] == 0x0e && n >= 35) { d[0] = 1; d[2] = 0xff; memcpy(d + 3, L[0], 28); } if (f->last[1] == 0x22 && n >= 30) { memcpy(d + 2, L[0], 28); f->label = true; } if (f->last[1] == 0x10) d[0] = 11; }
    return (long)n;
}
static void rec(void *c) { (void)c; }
static uint64_t now(void *c) { F *f = c; return f->t += 3; }
static void nap(void *c, unsigned ms) { ((F *)c)->t += ms; }
static bool stop(void *c) { (void)c; return false; }
int LLVMFuzzerTestOneInput(const uint8_t *d, size_t n) {
    if (!n) return 0;
    F f = { d + 1, n - 1, 0, 0, 0, { 0 }, false }; fp_io io = { &f, info, out, in, rec, now, nap, stop }; fp_reader r; int p; unsigned w, x;
    if (fp_start(&r, &io) != FP_OK && !(*d & 8)) return 0;
    if (*d & 1) fp_enroll(&r, L[0], 8000, NULL, NULL, &p);
    if (*d & 2) { char l[1][FP_LABEL]; memcpy(l[0], L[0], FP_LABEL); fp_rc q = fp_identify(&r, (const char (*)[FP_LABEL])l, 1, (const uint8_t (*)[FP_ID])G, 1, 8000, 3, NULL, NULL, &w, &x); if (q == FP_OK && (w > 1 || (w == 1 && fp_find_id(&r.t, G[0]) < 0))) abort(); }
    if (*d & 16) { int pl; if (fp_which(&r, 8000, 3, NULL, NULL, &pl) == FP_OK ? !fp_used(&r.t, (unsigned)pl) : pl != -1) abort(); }
    if (*d & 4) fp_remove(&r, L[0]);
    return 0;
}
