// SPDX-License-Identifier: MIT
#include "rtfp.h"
#include <stdio.h>
#include <string.h>

enum { NONE = 0x05, READ = 0x45, WRITE = 0x85 };
enum { C_START = 0x05, C_POLL = 0x06, C_STOP = 0x07, C_SAMPLE = 0x08, C_COUNT = 0x0d, C_TABLE = 0x0e, C_DELETE = 0x0f,
       C_KNOWN = 0x10, C_SYSTEM = 0x13, C_STORE = 0x20, C_SAVE = 0x21, C_SEARCH = 0x22 };
enum { SEARCH = 2, STORE = 4, KIND = 0xff, S_NOMATCH = 11, QUICK = 2500, SLOW = 6000 };

const char *fp_text(fp_rc rc) {
    static const char *const t[] = { "ok", "USB error", "unexpected answer", "nobody touched the reader", "finger not recognised",
        "this finger is already stored in the reader", "no free place", "print not in the reader", "cancelled",
        "reader not found", "reader is in use", "another print in the table changed", "refused" };
    return (unsigned)rc < sizeof t / sizeof *t ? t[rc] : "?";
}

// The only list of commands that can reach the reader. Anything else, above all "delete all" (05 0f ff)
// and every firmware command, is refused here, whatever the code above this function does.
static bool allowed(const uint8_t h[12], unsigned places) {
    unsigned n = h[10] | h[11] << 8, p = h[2];
    for (int i = 3; i < 10; i++) if (h[i]) return false;
    switch (h[0] << 8 | h[1]) {
    case NONE << 8 | C_START:   return !p && !n;
    case NONE << 8 | C_STOP:    return (p == SEARCH || p == STORE) && !n;
    case NONE << 8 | C_SYSTEM:  return p == 1 && !n;
    case NONE << 8 | C_STORE:
    case NONE << 8 | C_DELETE:  return places && places <= FP_MAX_PLACES && p < places && !n;
    case READ << 8 | C_POLL:    return !p && n == 5;
    case READ << 8 | C_SAMPLE:  return (p == SEARCH || p == STORE) && n == 9;
    case READ << 8 | C_COUNT:   return !p && n == 2;
    case READ << 8 | C_TABLE:   return !p && places && places <= FP_MAX_PLACES && n == places * FP_ENTRY;
    case READ << 8 | C_KNOWN:   return !p && n == 34;
    case READ << 8 | C_SEARCH:  return !p && n == 42;
    case WRITE << 8 | C_SAVE:   return p == KIND && n == 32;
    default: return false;
    }
}

static bool stopped(fp_reader *r) { return r->io->stop && r->io->stop(r->io->ctx); }
static uint64_t now(fp_reader *r) { return r->io->now_ms(r->io->ctx); }

// One packet with at least n bytes. Empty packets are skipped, but not forever.
static fp_rc packet(fp_reader *r, uint8_t *to, size_t n, unsigned wait) {
    uint8_t buf[FP_PACKET];
    for (int i = 0; i < 3; i++) {
        long got = r->io->in(r->io->ctx, buf, sizeof buf, wait);
        if (got < 0 || (size_t)got > sizeof buf) return FP_USB;
        if (!got) continue;
        if ((size_t)got < n) return FP_PROTOCOL;
        memcpy(to, buf, n);
        return FP_OK;
    }
    return FP_PROTOCOL;
}

// After the first error in a session nothing but "stop waiting" is sent any more: the answers could be out of step.
static fp_rc command(fp_reader *r, uint8_t type, uint8_t num, uint8_t par, void *data, size_t n, unsigned wait) {
    uint8_t h[12] = { type, num, par }, st = 0;
    fp_rc rc = FP_USB;
    h[10] = n & 0xff; h[11] = n >> 8 & 0xff;
    if (r->broken || n > 0xffff || !allowed(h, r->t.places)) return r->broken ? FP_USB : FP_REFUSED;
    if (r->io->out(r->io->ctx, h, sizeof h)) {
        rc = FP_OK;
        if (type == READ) rc = packet(r, data, n, wait);
        else if (type == WRITE && !r->io->out(r->io->ctx, data, n)) rc = FP_USB;
        if (rc == FP_OK) rc = packet(r, &st, 1, wait);
    }
    if (rc != FP_OK) { r->broken = true; return rc; }
    r->last_status = st;
    return st && num != C_SAMPLE && num != C_KNOWN && num != C_SEARCH ? FP_PROTOCOL : FP_OK;
}

// Leave the waiting state. Also tried after an error, then without believing the answer.
static void quit(fp_reader *r, uint8_t purpose) {
    if (r->broken) { r->io->recover(r->io->ctx); r->broken = false; (void)command(r, NONE, C_STOP, purpose, NULL, 0, 500); r->broken = true; }
    else if (command(r, NONE, C_STOP, purpose, NULL, 0, QUICK) != FP_OK) r->broken = true;
}

fp_rc fp_reload(fp_reader *r) {
    uint8_t t[FP_MAX_PLACES * FP_ENTRY];
    fp_rc rc = command(r, READ, C_TABLE, 0, t, r->t.places * FP_ENTRY, QUICK);
    if (rc == FP_OK) memcpy(r->t.e, t, r->t.places * FP_ENTRY);
    return rc;
}

static fp_rc wake(fp_reader *r) {
    uint8_t info[8], c[2];
    fp_rc rc;
    memset(&r->t, 0, sizeof r->t);
    if (!r->io->info(r->io->ctx, info)) return FP_USB;
    if ((rc = command(r, NONE, C_SYSTEM, 1, NULL, 0, QUICK))) return rc;
    if ((rc = command(r, READ, C_COUNT, 0, c, 2, QUICK))) return rc;
    if (!c[1] || c[1] > FP_MAX_PLACES) return FP_PROTOCOL;
    r->t.places = c[1];
    return fp_reload(r);
}

fp_rc fp_start(fp_reader *r, const fp_io *io) {
    *r = (fp_reader){ .io = io };
    fp_rc rc = wake(r);
    if (rc != FP_OK && !stopped(r)) {   // left-over packets of an interrupted session: clear and try once more
        io->recover(io->ctx); r->broken = false; rc = wake(r);
    }
    if (rc != FP_OK) { r->broken = true; memset(&r->t, 0, sizeof r->t); }
    return rc;
}

bool fp_used(const fp_table *t, unsigned i) { return i < t->places && t->e[i][0]; }
unsigned fp_count(const fp_table *t) { unsigned n = 0; for (unsigned i = 0; i < t->places; i++) n += fp_used(t, i); return n; }
int fp_find(const fp_table *t, const char *label) {
    int at = -1;
    for (unsigned i = 0; i < t->places; i++)
        if (fp_used(t, i) && t->e[i][2] == KIND && !memcmp(t->e[i] + 3, label, FP_LABEL)) { if (at >= 0) return -2; at = (int)i; }
    return at;
}
int fp_find_id(const fp_table *t, const uint8_t *id) {
    int at = -1;
    for (unsigned i = 0; i < t->places; i++) if (fp_used(t, i) && !memcmp(t->e[i] + 2, id, FP_ID)) { if (at >= 0) return -2; at = (int)i; }
    return at;
}
// The place the chip speaks of in its answer: same kind, same first 28 bytes, and only one such place.
static int named(const fp_table *t, const uint8_t *a) {
    int at = -1;
    for (unsigned i = 0; i < t->places; i++) if (fp_used(t, i) && !memcmp(t->e[i] + 2, a + 1, 1 + FP_LABEL)) { if (at >= 0) return -1; at = (int)i; }
    return at;
}
fp_diff fp_compare(const fp_table *a, const fp_table *b, int except) {
    fp_diff d = { 0 };
    for (unsigned i = 0; i < FP_MAX_PLACES; i++) {
        if ((int)i == except) continue;
        bool x = fp_used(a, i), y = fp_used(b, i);
        if (x && !y) d.lost++;
        else if (!x && y) d.appeared++;
        else if (x && memcmp(a->e[i] + 2, b->e[i] + 2, FP_ENTRY - 2)) d.altered++;
        else if (memcmp(a->e[i], b->e[i], FP_ENTRY)) d.noted++;
    }
    return d;
}

// Waits for one finger. FP_OK: *quality holds the chip's verdict on the sample.
static fp_rc sample(fp_reader *r, uint8_t purpose, uint64_t until, uint8_t *quality) {
    uint8_t b[9];
    fp_rc rc = command(r, NONE, C_START, 0, NULL, 0, QUICK);
    while (rc == FP_OK) {
        if (stopped(r)) return FP_CANCELLED;
        if (now(r) >= until) return FP_TIMEOUT;
        if ((rc = command(r, READ, C_POLL, 0, b, 5, QUICK)) != FP_OK) break;
        if (!b[0]) {
            if ((rc = command(r, READ, C_SAMPLE, purpose, b, 9, SLOW)) == FP_OK) *quality = b[0];
            break;
        }
        r->io->nap(r->io->ctx, 40);
    }
    return rc;
}

static bool usable(const char *label) { for (int i = 0; i < FP_LABEL; i++) if (label[i] < 0x21 || label[i] > 0x7e) return false; return true; }

fp_rc fp_enroll(fp_reader *r, const char *label, unsigned wait_ms, fp_progress say, void *ctx, int *place) {
    *place = -1;
    if (!usable(label)) return FP_REFUSED;
    fp_rc rc = fp_reload(r);            // decide on what the chip says now, not on an older copy
    if (rc != FP_OK) return rc;
    if (fp_find(&r->t, label) != -1) return FP_REFUSED;
    unsigned p = 0;
    while (p < r->t.places && fp_used(&r->t, p)) p++;
    if (p == r->t.places) return FP_FULL;
    if (stopped(r)) return FP_CANCELLED;
    if ((rc = command(r, NONE, C_STORE, (uint8_t)p, NULL, 0, QUICK)) != FP_OK) { quit(r, STORE); return rc; }
    uint64_t until = now(r) + wait_ms;
    for (unsigned good = 0; good < FP_SAMPLES; ) {
        uint8_t q = 0;
        if (say) say(ctx, FP_TOUCH, good);
        if ((rc = sample(r, STORE, until, &q)) != FP_OK) goto out;
        if (!q) { good++; continue; }
        if (q >= S_NOMATCH || good == FP_SAMPLES - 1) { rc = FP_PROTOCOL; goto out; }
        if (say) say(ctx, FP_AGAIN, good);
    }
    uint8_t known[34], save[32] = { 0 };
    if ((rc = command(r, READ, C_KNOWN, 0, known, sizeof known, SLOW)) != FP_OK) goto out;
    if (known[0] != S_NOMATCH) { rc = known[0] ? FP_PROTOCOL : FP_DUPLICATE; goto out; }
    if (stopped(r)) { rc = FP_CANCELLED; goto out; }
    if (say) say(ctx, FP_SAVING, FP_SAMPLES);
    memcpy(save, label, FP_LABEL);
    *place = (int)p;                    // from here on the print may exist, even if the answer gets lost
    rc = command(r, WRITE, C_SAVE, KIND, save, sizeof save, SLOW);
    if (rc == FP_OK) return rc;         // finished, no cancel after a successful save
out:
    quit(r, STORE);
    return rc;
}

// Waits for touches. mine() gets the place the chip names (-1 = none of the table) and says whether that is good.
typedef struct { const char (*labels)[FP_LABEL]; const uint8_t (*ids)[FP_ID]; unsigned n, m, hit; int place; bool any; } wanted;
static bool mine(const fp_table *t, wanted *w, int place) {
    w->place = place;
    if (place < 0) return false;
    if (w->any) return true;
    for (unsigned i = 0; i < w->n; i++) if (fp_find(t, w->labels[i]) == place) { w->hit = i; return true; }
    for (unsigned i = 0; i < w->m; i++) if (fp_foreign(w->ids[i]) && fp_find_id(t, w->ids[i]) == place) { w->hit = w->n + i; return true; }
    return false;
}
static fp_rc look(fp_reader *r, wanted *w, unsigned wait_ms, unsigned tries, fp_progress say, void *ctx, unsigned *wrong) {
    uint64_t until = now(r) + wait_ms;
    if (say) say(ctx, FP_TOUCH, 0);
    for (;;) {
        uint8_t q = 0, a[42];
        fp_rc rc = sample(r, SEARCH, until, &q);
        if (rc == FP_OK && !q) rc = command(r, READ, C_SEARCH, 0, a, sizeof a, SLOW);
        else if (rc != FP_OK || q > S_NOMATCH) { quit(r, SEARCH); return rc != FP_OK ? rc : FP_PROTOCOL; }
        else { quit(r, SEARCH); a[0] = q; }
        if (rc != FP_OK) { quit(r, SEARCH); return rc; }
        if (!a[0]) {
            if (mine(&r->t, w, named(&r->t, a))) {
                if (stopped(r)) return FP_CANCELLED;
                if (now(r) >= until + SLOW) return FP_TIMEOUT;  // e.g. the laptop slept in between
                return FP_OK;
            }
            if (w->any) {                   // recognised, but how is it named? Only positions and lengths, no identity
                unsigned best = 0, at = 0, pl = 0;
                for (unsigned p = 0; p < r->t.places; p++) for (unsigned o = 1; fp_used(&r->t, p) && o < sizeof a; o++) {
                    unsigned k = 0; while (o + k < sizeof a && k < 32 && a[o + k] == r->t.e[p][3 + k]) k++;
                    if (k > best) { best = k; at = o; pl = p + 1; }
                }
                snprintf(r->note, sizeof r->note, "answer: kind %02x, longest fit %u bytes at %u with place %u", a[1], best, at, pl);
                return FP_MISSING;
            }
            a[0] = S_NOMATCH;           // a print nobody allowed
        }
        if (a[0] > S_NOMATCH) { quit(r, SEARCH); return FP_PROTOCOL; }
        if (a[0] == S_NOMATCH && ++*wrong >= tries) return FP_NOMATCH;
        if (r->broken) return FP_USB;
        if (say) say(ctx, a[0] == S_NOMATCH ? FP_WRONG : FP_AGAIN, 0);
        r->io->nap(r->io->ctx, 700);    // time to lift the finger, one touch must not use up all tries
    }
}
fp_rc fp_identify(fp_reader *r, const char (*labels)[FP_LABEL], unsigned n, const uint8_t (*ids)[FP_ID], unsigned m, unsigned wait_ms, unsigned tries,
                  fp_progress say, void *ctx, unsigned *which, unsigned *wrong) {
    wanted w = { .labels = labels, .ids = ids, .n = n, .m = m };
    *which = ~0u; *wrong = 0;
    unsigned there = 0;
    for (unsigned i = 0; i < n; i++) { if (!usable(labels[i])) return FP_REFUSED; there += fp_find(&r->t, labels[i]) >= 0; }
    for (unsigned i = 0; i < m; i++) there += fp_foreign(ids[i]) && fp_find_id(&r->t, ids[i]) >= 0;
    if (!there) return FP_MISSING;
    fp_rc rc = look(r, &w, wait_ms, tries, say, ctx, wrong);
    if (rc == FP_OK) *which = w.hit;
    return rc;
}
fp_rc fp_which(fp_reader *r, unsigned wait_ms, unsigned tries, fp_progress say, void *ctx, int *place) {
    wanted w = { .any = true }; unsigned wrong = 0;
    fp_rc rc = look(r, &w, wait_ms, tries, say, ctx, &wrong);
    *place = rc == FP_OK ? w.place : -1;
    return rc;
}

fp_rc fp_remove(fp_reader *r, const char *label) {
    fp_rc rc = usable(label) ? fp_reload(r) : FP_REFUSED;
    if (rc != FP_OK) return rc;
    int p = fp_find(&r->t, label);
    if (p < 0) return p == -1 ? FP_MISSING : FP_REFUSED;
    fp_table before = r->t;
    if ((rc = command(r, NONE, C_DELETE, (uint8_t)p, NULL, 0, SLOW)) != FP_OK || (rc = fp_reload(r)) != FP_OK) return rc;
    fp_diff d = fp_compare(&before, &r->t, p);
    if (d.lost || d.altered || d.appeared) return FP_CHANGED;
    return fp_find(&r->t, label) == -1 ? FP_OK : FP_PROTOCOL;
}
