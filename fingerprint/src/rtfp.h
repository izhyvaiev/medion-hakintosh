// SPDX-License-Identifier: MIT
// Realtek match-on-chip reader 3274:9003, protocol only. See PROTOCOL.md for the facts and their sources.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum { FP_ENTRY = 35, FP_LABEL = 28, FP_ID = 33, FP_MAX_PLACES = 32, FP_SAMPLES = 9, FP_PACKET = 2048 };
typedef enum {
    FP_OK = 0, FP_USB, FP_PROTOCOL, FP_TIMEOUT, FP_NOMATCH, FP_DUPLICATE, FP_FULL, FP_MISSING,
    FP_CANCELLED, FP_ABSENT, FP_BUSY, FP_CHANGED, FP_REFUSED
} fp_rc;
const char *fp_text(fp_rc rc);

// The way to the reader. Everything that comes back is treated as untrusted.
typedef struct {
    void *ctx;
    bool (*info)(void *ctx, uint8_t out[8]);
    bool (*out)(void *ctx, const uint8_t *data, size_t n);
    long (*in)(void *ctx, uint8_t *data, size_t cap, unsigned wait_ms); // bytes received, negative = error
    void (*recover)(void *ctx);                                        // clear both pipes after an error
    uint64_t (*now_ms)(void *ctx);
    void (*nap)(void *ctx, unsigned ms);
    bool (*stop)(void *ctx);                                           // the user or the caller gave up
} fp_io;

typedef struct { uint8_t e[FP_MAX_PLACES][FP_ENTRY]; unsigned places; } fp_table;
typedef struct { const fp_io *io; fp_table t; bool broken; uint8_t last_status; char note[96]; } fp_reader;
typedef struct { unsigned lost, altered, appeared, noted; } fp_diff;

typedef enum { FP_TOUCH, FP_AGAIN, FP_WRONG, FP_SAVING } fp_event;
typedef void (*fp_progress)(void *ctx, fp_event what, unsigned good);

fp_rc fp_start(fp_reader *r, const fp_io *io);          // wake up, read the table. Changes nothing
fp_rc fp_reload(fp_reader *r);
bool fp_used(const fp_table *t, unsigned place);
int fp_find(const fp_table *t, const char label[FP_LABEL]); // place, -1 = not there, -2 = more than once
// A print of another system: finger kind and 32 bytes, as in the table. Windows writes 32 random bytes per finger
int fp_find_id(const fp_table *t, const uint8_t id[FP_ID]); // all bytes, same results
// Not one of ours, and random enough to mean one print only: 28 random bytes practically never have fewer than 12 different ones
static inline bool fp_foreign(const uint8_t id[FP_ID]) {
    bool seen[256] = { false }; unsigned kinds = 0;
    for (int i = 1; i <= FP_LABEL; i++) if (!seen[id[i]]) { seen[id[i]] = true; kinds++; }
    return id[0] != 0xff && kinds >= 12;
}
unsigned fp_count(const fp_table *t);
// Compares everything except one place (-1 = all). lost/altered/appeared concern prints, noted = unimportant bytes
fp_diff fp_compare(const fp_table *before, const fp_table *after, int except);

// Stores one finger in a free place. *place = where. The caller checks the table afterwards
fp_rc fp_enroll(fp_reader *r, const char label[FP_LABEL], unsigned wait_ms, fp_progress say, void *ctx, int *place);
// Up to `tries` wrong fingers within wait_ms. *which = index in labels, then in ids. *wrong = number of wrong fingers
fp_rc fp_identify(fp_reader *r, const char (*labels)[FP_LABEL], unsigned n, const uint8_t (*ids)[FP_ID], unsigned m, unsigned wait_ms, unsigned tries,
                  fp_progress say, void *ctx, unsigned *which, unsigned *wrong);
// Which place holds this finger, whoever stored it? FP_MISSING: the chip names a print that is not in the table, see r->note
fp_rc fp_which(fp_reader *r, unsigned wait_ms, unsigned tries, fp_progress say, void *ctx, int *place);
// Deletes exactly the place that carries this label, and checks that nothing else changed
fp_rc fp_remove(fp_reader *r, const char label[FP_LABEL]);
