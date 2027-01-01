// SPDX-License-Identifier: MIT
// When may the lock screen helper listen to the reader? Pure logic, tested on the host.
#pragma once
#include <stdbool.h>
#include <stdint.h>

typedef struct { bool sleeping, lit, locked, field_ready, allowed, user_active; } po_now;
typedef struct { bool was_lit, was_locked, done; double ready_at, listen_until; unsigned wrong, errors; } po_state;
typedef enum { PO_REST, PO_WAIT, PO_LISTEN } po_step;   // rest = nothing to do until macOS tells us something, wait = look again soon
enum { PO_WINDOW = 60, PO_WRONG = 5 };

static inline po_step po_tick(po_state *s, const po_now *n, double t) {
    if (!n->locked) { *s = (po_state){ 0 }; return PO_REST; }
    if (n->sleeping || !n->lit) { s->was_lit = false; return PO_REST; }
    if (!s->was_locked) s->ready_at = t + 1.2;          // the touch that locked the screen must not unlock it
    else if (!s->was_lit && s->ready_at < t + 0.3) s->ready_at = t + 0.3;
    if (!s->was_locked || !s->was_lit) { s->listen_until = t + PO_WINDOW; s->errors = 0; }
    s->was_locked = s->was_lit = true;
    if (s->done || s->wrong >= PO_WRONG || !n->allowed) return PO_REST;
    if (n->user_active) { if (s->listen_until < t + PO_WINDOW) s->listen_until = t + PO_WINDOW; }
    if (t >= s->listen_until) return PO_WAIT;           // lit for long without anybody there: let the USB hub rest
    return t >= s->ready_at && n->field_ready ? PO_LISTEN : PO_WAIT;
}
typedef enum { PO_MATCH, PO_TIMEOUT, PO_NOMATCH, PO_ABSENT, PO_ERROR, PO_STOP } po_result;
static inline void po_finish(po_state *s, po_result r, double t) {
    switch (r) {
    case PO_MATCH:   s->done = true; break;             // one attempt per lock, then the password
    case PO_TIMEOUT: s->errors = 0; s->ready_at = t + 0.1; break;
    case PO_NOMATCH: s->errors = 0; s->wrong++; s->ready_at = t + 0.7; break;
    case PO_ABSENT:  s->ready_at = t + 1; break;        // after waking the reader needs about 4 s to come back
    case PO_ERROR:   s->ready_at = t + 2; if (++s->errors >= 8) s->done = true; break;
    case PO_STOP:    s->done = true; break;
    }
}

// UTF-8 to UTF-16 without copies that cannot be wiped. 0 = not allowed (damaged, control characters, too long)
static inline unsigned po_utf16(const uint8_t *s, unsigned n, uint16_t *out, unsigned cap) {
    unsigned k = 0;
    for (unsigned i = 0; i < n; ) {
        uint32_t c = s[i++]; int more = c < 0x80 ? 0 : c >= 0xc2 && c < 0xe0 ? 1 : (c & 0xf0) == 0xe0 ? 2 : c >= 0xf0 && c < 0xf5 ? 3 : -1;
        if (more < 0 || i + (unsigned)more > n) return 0;
        uint32_t low = more == 1 ? 0x80 : more == 2 ? 0x800 : more == 3 ? 0x10000 : 0;
        if (more) c &= 0x3f >> more;
        for (int j = 0; j < more; j++) { if ((s[i] & 0xc0) != 0x80) return 0; c = c << 6 | (s[i++] & 0x3f); }
        if (c < low || c > 0x10ffff || (c >= 0xd800 && c < 0xe000) || c < 0x20 || (c >= 0x7f && c < 0xa0)) return 0;
        if (k + (c > 0xffff ? 2 : 1) > cap) return 0;
        if (c > 0xffff) { c -= 0x10000; out[k++] = (uint16_t)(0xd800 | c >> 10); out[k++] = (uint16_t)(0xdc00 | (c & 0x3ff)); }
        else out[k++] = (uint16_t)c;
    }
    return k;
}
