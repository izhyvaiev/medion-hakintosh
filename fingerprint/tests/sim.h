// A pretended reader with its table, its state and its bad days
#pragma once
#include "rtfp.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef struct {
    unsigned places; uint8_t e[32][35]; char who[32];     // who: which finger lies in the place
    char fingers[256]; unsigned fn;                       // coming touches: letter = finger, '.' = nobody, '?' = bad sample
    unsigned saves, deletes, stops, sent, all_deletes;
    int fail_at;                                          // this packet (counted over both directions) fails, -1 = never
    int fail_kind;                                        // 0 error, 1 short, 2 empty for ever, 3 unplugged from here on, 4 save/delete works but the answer is lost
    int packets; bool gone; int rogue;                    // rogue 1: a foreign print vanishes while saving. 2: while deleting. 3: other slot used
    uint64_t t; uint64_t stop_at;
} sim_state;
typedef struct { sim_state *s; uint8_t q[4][2048]; unsigned ql[4], qn; uint8_t cmd[12]; bool want; unsigned place; unsigned samples; char cur; } sim;

static void sq(sim *m, const void *d, unsigned n) { assert(m->qn < 4); memcpy(m->q[m->qn], d, n); m->ql[m->qn++] = n; }
static void sst(sim *m, uint8_t v) { sq(m, &v, 1); }
static int fate(sim *m) { sim_state *s = m->s; if (s->gone) return 3; if (s->packets++ == s->fail_at) { if (s->fail_kind == 3) s->gone = true; return s->fail_kind; } return -1; }
static bool sim_info(void *c, uint8_t o[8]) { sim *m = c; memset(o, 0, 8); return fate(m) < 0; }
static void sim_done(sim *m, const uint8_t *d) {
    sim_state *s = m->s; const uint8_t *h = m->cmd; uint8_t r[2048] = { 0 };
    for (int i = 3; i < 10; i++) assert(!h[i]);
    switch (h[0] << 8 | h[1]) {
    case 0x0513: assert(h[2] == 1); sst(m, 0); break;
    case 0x450d: r[1] = (uint8_t)s->places; sq(m, r, 2); sst(m, 0); break;
    case 0x450e: for (unsigned i = 0; i < s->places && i < 32; i++) memcpy(r + 35 * i, s->e[i], 35);
        sq(m, r, 35 * s->places); sst(m, 0); break;
    case 0x0520: assert(h[2] < s->places && !s->e[h[2]][0]); m->place = h[2]; m->samples = 0; sst(m, 0); break;
    case 0x0505: sst(m, 0); break;
    case 0x4506: { char f = s->fingers[s->fn] ? s->fingers[s->fn++] : '.'; m->cur = f; r[0] = f == '.'; sq(m, r, 5); sst(m, 0); break; }
    case 0x4508: r[0] = m->cur == '?' ? 7 : 0; if (h[2] == 4 && !r[0]) m->samples++; sq(m, r, 9); sst(m, 3); break;
    case 0x4510: assert(m->samples == 9); r[0] = 11; for (unsigned i = 0; i < s->places; i++) if (s->e[i][0] && s->who[i] == m->cur) r[0] = 0; sq(m, r, 34); sst(m, r[0]); break;
    case 0x8521: { assert(h[2] == 0xff && h[10] == 32); unsigned p = s->rogue == 3 ? m->place + 1 : m->place; s->e[p][0] = 1; s->e[p][1] = 9; s->e[p][2] = 0xff; memcpy(s->e[p] + 3, d, 32); s->who[p] = m->cur; s->saves++;
        if (s->rogue == 1) s->e[0][0] = 0; sst(m, 0); break; }
    case 0x4522: r[0] = 11; for (unsigned i = 0; i < s->places; i++) if (s->e[i][0] && s->who[i] == m->cur) { r[0] = 0; memcpy(r + 1, s->e[i] + 2, 33); } sq(m, r, 42); sst(m, r[0]); break;
    case 0x050f: if (h[2] == 0xff) { s->all_deletes++; abort(); } assert(h[2] < s->places); s->e[h[2]][0] = 0; s->deletes++; if (s->rogue == 2) s->e[0][0] = 0; sst(m, 0); break;
    case 0x0507: s->stops++; sst(m, 0); break;
    default: fprintf(stderr, "unknown command %02x %02x\n", h[0], h[1]); abort();
    }
}
static bool sim_out(void *c, const uint8_t *d, size_t n) {
    sim *m = c; int f = fate(m);
    if (f == 4) { if (m->want) { sim_done(m, d); m->want = false; m->qn = 0; } else { memcpy(m->cmd, d, 12); if (d[0] == 5 && d[1] == 0x0f) { sim_done(m, NULL); m->qn = 0; } } return false; }
    if (f >= 0) return false;
    m->s->sent++;
    if (m->want) { assert(n == 32); m->want = false; sim_done(m, d); return true; }
    assert(n == 12); memcpy(m->cmd, d, 12);
    if (d[0] == 0x85) m->want = true; else sim_done(m, NULL);
    return true;
}
static long sim_in(void *c, uint8_t *d, size_t cap, unsigned w) {
    sim *m = c; (void)w; int f = fate(m);
    if (f == 2) { m->s->packets--; return 0; }
    if (f == 1 && m->qn) m->ql[0] = m->ql[0] > 1 ? m->ql[0] - 1 : 0;
    else if (f >= 0) return -1;
    if (!m->qn) return -1;
    unsigned n = m->ql[0]; assert(n <= cap); memcpy(d, m->q[0], n);
    m->qn--; for (unsigned i = 0; i < m->qn; i++) { memcpy(m->q[i], m->q[i + 1], m->ql[i + 1]); m->ql[i] = m->ql[i + 1]; }
    return n;
}
static void sim_recover(void *c) { sim *m = c; m->qn = 0; m->want = false; }
static uint64_t sim_now(void *c) { sim *m = c; return m->s->t += 2; }
static void sim_nap(void *c, unsigned ms) { sim *m = c; m->s->t += ms; }
static bool sim_stop(void *c) { sim *m = c; return m->s->stop_at && m->s->t >= m->s->stop_at; }
static fp_io sim_io(sim *m) { return (fp_io){ m, sim_info, sim_out, sim_in, sim_recover, sim_now, sim_nap, sim_stop }; }
static void sim_foreign(sim_state *s, unsigned n) { for (unsigned i = 0; i < n; i++) { s->e[i][0] = 1; s->e[i][1] = 1; s->e[i][2] = (uint8_t)(0xf5 + i); for (unsigned k = 0; k < 32; k++) s->e[i][3 + k] = (uint8_t)(k * 37 + i * 101 + 11); s->who[i] = (char)('w' + i % 3); } }
