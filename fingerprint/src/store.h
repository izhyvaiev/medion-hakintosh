// SPDX-License-Identifier: MIT
// Files of the root part: which prints are ours, the key, the switches, the counters of wrong fingers.
#pragma once
#include "rtfp.h"
#include <sys/types.h>

#ifndef FP_HOME
#define FP_HOME "/Library/MedionFingerprint"
#endif
enum { ST_MAX = 10, ST_NAME = 40 };
typedef struct { char state; uid_t uid; char label[FP_LABEL + 1]; char name[ST_NAME + 1]; } st_print; // state: P = being stored, A = in use
typedef struct { st_print p[ST_MAX]; unsigned n; } st_prints;

extern const char *st_dir;                                  // FP_HOME "/state", tests use another folder
long st_read(const char *name, void *buf, size_t cap);      // -1 = missing, -2 = not trustworthy or too big
bool st_write(const char *name, const void *buf, size_t n); // new file, then rename
bool st_delete(const char *name);
bool st_load(st_prints *all);                               // false = damaged file (missing = empty)
bool st_save(const st_prints *all);
// Prints of Windows the user allowed, file "accepted". A list of its own: nothing in it is ever deleted from the reader
typedef struct { uid_t uid; uint8_t id[FP_ID]; char name[ST_NAME + 1]; } st_guest;
typedef struct { st_guest g[ST_MAX]; unsigned n; } st_guests;
bool st_load_guests(st_guests *all);
bool st_save_guests(const st_guests *all);
bool st_label(char label[FP_LABEL + 1]);                    // "MDN1" + 24 random characters
int st_lock(void);                                          // for changes, -1 = somebody else is busy
// Wrong fingers. kind "sudo" or "unlock". allowed: false = too many, password only
bool st_may_try(const char *kind, uint64_t now_s, unsigned pause_s);
void st_wrong(const char *kind, uint64_t now_s, unsigned n);
void st_good(const char *kind);
void st_event(const char *text);                            // short history without secrets

// Password box: encrypted with a key only root can read. The box itself lies in the user's keychain.
enum { SEAL_PW = 255, SEAL_BOX = 4 + 4 + 16 + 272 + 32, SEAL_KEY = 32 };
bool seal_close(const uint8_t key[SEAL_KEY], uid_t uid, const uint8_t *pw, size_t n, uint8_t box[SEAL_BOX]);
bool seal_open(const uint8_t key[SEAL_KEY], uid_t uid, const uint8_t *box, size_t n, uint8_t pw[SEAL_PW + 1], size_t *len);
void wipe(void *p, size_t n);
bool random_bytes(void *p, size_t n);
