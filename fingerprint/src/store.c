// SPDX-License-Identifier: MIT
#include "store.h"
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

const char *st_dir = FP_HOME "/state";

static bool path(char out[1024], const char *name, const char *tail) {
    int n = snprintf(out, 1024, "%s/%s%s", st_dir, name, tail);
    return n > 0 && n < 1024 && !strchr(name, '/');
}
long st_read(const char *name, void *buf, size_t cap) {
    char p[1024];
    struct stat s;
    if (!path(p, name, "")) return -2;
    int fd = open(p, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) return errno == ENOENT ? -1 : -2;
    long n = -2;
    if (!fstat(fd, &s) && S_ISREG(s.st_mode) && s.st_uid == geteuid() && !(s.st_mode & 022) && s.st_size >= 0 && (uint64_t)s.st_size <= cap) {
        n = 0;
        while (n < s.st_size) {
            ssize_t k = read(fd, (char *)buf + n, (size_t)(s.st_size - n));
            if (k <= 0) { n = -2; break; }
            n += k;
        }
    }
    close(fd);
    return n;
}
bool st_write(const char *name, const void *buf, size_t n) {
    char p[1024], t[1024];
    if (!path(p, name, "") || !path(t, name, ".new")) return false;
    unlink(t);
    int fd = open(t, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) return false;
    bool ok = true;
    for (size_t at = 0; at < n; ) {
        ssize_t k = write(fd, (const char *)buf + at, n - at);
        if (k <= 0) { ok = false; break; }
        at += (size_t)k;
    }
    ok = !fsync(fd) && ok;
    ok = !close(fd) && ok;
    if (ok && rename(t, p)) ok = false;
    if (!ok) unlink(t);
    return ok;
}
bool st_delete(const char *name) { char p[1024]; return path(p, name, "") && (!unlink(p) || errno == ENOENT); }

static bool label_ok(const char *s) {
    if (strlen(s) != FP_LABEL || memcmp(s, "MDN1", 4)) return false;
    return strspn(s + 4, "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567") == FP_LABEL - 4;
}
bool st_label(char out[FP_LABEL + 1]) {
    uint8_t r[FP_LABEL - 4];
    if (!random_bytes(r, sizeof r)) return false;
    memcpy(out, "MDN1", 4);
    for (unsigned i = 0; i < sizeof r; i++) out[4 + i] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"[r[i] & 31];
    out[FP_LABEL] = 0;
    return true;
}
bool st_load(st_prints *all) {
    char b[4097];
    memset(all, 0, sizeof *all);
    long n = st_read("prints", b, sizeof b - 1);
    if (n == -1) return true;
    if (n < 0 || memchr(b, 0, (size_t)n)) return false;
    b[n] = 0;
    char *save = NULL;
    for (char *l = strtok_r(b, "\n", &save); l; l = strtok_r(NULL, "\n", &save)) {
        st_print p = { 0 };
        unsigned uid; int at = 0;
        if (all->n == ST_MAX || sscanf(l, "%c %u %28s %n", &p.state, &uid, p.label, &at) != 3 || !at ||
            (p.state != 'P' && p.state != 'A') || !label_ok(p.label)) { memset(all, 0, sizeof *all); return false; }
        p.uid = uid;
        snprintf(p.name, sizeof p.name, "%s", l + at);
        all->p[all->n++] = p;
    }
    return true;
}
bool st_save(const st_prints *all) {
    char b[4096];
    size_t n = 0;
    for (unsigned i = 0; i < all->n && i < ST_MAX; i++) {
        char name[ST_NAME + 1];
        snprintf(name, sizeof name, "%s", all->p[i].name);
        for (char *c = name; *c; c++) if ((unsigned char)*c < 0x20 || *c == 0x7f) *c = '_';
        n += (size_t)snprintf(b + n, sizeof b - n, "%c %u %s %s\n", all->p[i].state, (unsigned)all->p[i].uid, all->p[i].label, name);
    }
    return st_write("prints", b, n);
}
static void clean(char *c) { for (; *c; c++) if ((unsigned char)*c < 0x20 || *c == 0x7f) *c = '_'; }
bool st_load_guests(st_guests *all) {
    char b[4097];
    memset(all, 0, sizeof *all);
    long n = st_read("accepted", b, sizeof b - 1);
    if (n == -1) return true;
    if (n < 0 || memchr(b, 0, (size_t)n)) return false;
    b[n] = 0;
    char *save = NULL;
    for (char *l = strtok_r(b, "\n", &save); l; l = strtok_r(NULL, "\n", &save)) {
        st_guest g = { 0 };
        char hex[2 * FP_ID + 1]; unsigned uid; int at = 0;
        bool ok = all->n < ST_MAX && sscanf(l, "%u %66[0-9a-f] %n", &uid, hex, &at) == 2 && at && strlen(hex) == 2 * FP_ID;
        for (unsigned i = 0; ok && i < FP_ID; i++) { unsigned v; ok = sscanf(hex + 2 * i, "%2x", &v) == 1; g.id[i] = (uint8_t)v; }
        if (!ok || !fp_foreign(g.id)) { memset(all, 0, sizeof *all); return false; }
        g.uid = uid;
        snprintf(g.name, sizeof g.name, "%s", l + at);
        all->g[all->n++] = g;
    }
    return true;
}
bool st_save_guests(const st_guests *all) {
    char b[4096];
    size_t n = 0;
    for (unsigned i = 0; i < all->n && i < ST_MAX; i++) {
        char name[ST_NAME + 1];
        snprintf(name, sizeof name, "%s", all->g[i].name); clean(name);
        n += (size_t)snprintf(b + n, sizeof b - n, "%u ", (unsigned)all->g[i].uid);
        for (unsigned k = 0; k < FP_ID; k++) n += (size_t)snprintf(b + n, sizeof b - n, "%02x", all->g[i].id[k]);
        n += (size_t)snprintf(b + n, sizeof b - n, " %s\n", name);
    }
    return all->n ? st_write("accepted", b, n) : st_delete("accepted");
}
int st_lock(void) {
    char p[1024];
    if (!path(p, "lock", "")) return -1;
    int fd = open(p, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd >= 0 && flock(fd, LOCK_EX | LOCK_NB)) { close(fd); fd = -1; }
    return fd;
}

// File "wrong-<kind>": number and time. A damaged file counts as full, never as empty.
static bool counter(const char *kind, unsigned *n, uint64_t *t) {
    char name[32], b[65];
    snprintf(name, sizeof name, "wrong-%s", kind);
    long k = st_read(name, b, sizeof b - 1);
    *n = 0; *t = 0;
    if (k == -1) return true;
    if (k < 0) return false;
    b[k] = 0;
    unsigned long long x;
    if (sscanf(b, "%u %llu", n, &x) != 2) return false;
    *t = x;
    return true;
}
bool st_may_try(const char *kind, uint64_t now, unsigned pause) {
    unsigned n; uint64_t t;
    if (!counter(kind, &n, &t)) return false;
    if (n < 5) return true;
    if (!pause || now < t || now - t < pause) return pause && now < t && t - now > pause; // a clock that jumped back must not block for ever
    st_good(kind);
    return true;
}
void st_wrong(const char *kind, uint64_t now, unsigned add) {
    unsigned n; uint64_t t;
    char name[32], b[64];
    if (!add) return;
    if (!counter(kind, &n, &t)) n = 5;
    n = n > 1000 ? n : n + add;
    snprintf(name, sizeof name, "wrong-%s", kind);
    int k = snprintf(b, sizeof b, "%u %llu\n", n, (unsigned long long)now);
    st_write(name, b, (size_t)k);
}
void st_good(const char *kind) { char name[32]; snprintf(name, sizeof name, "wrong-%s", kind); st_delete(name); }

void st_event(const char *text) {
    char p[1024], line[256], when[32];
    struct stat s;
    struct tm tm;
    time_t t = time(NULL);
    if (!path(p, "events", "")) return;
    int fd = open(p, O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK, 0600);
    if (fd < 0) return;
    if (!fstat(fd, &s) && s.st_size > 32768) (void)!ftruncate(fd, 0);
    localtime_r(&t, &tm);
    strftime(when, sizeof when, "%Y-%m-%d %H:%M:%S", &tm);
    int n = snprintf(line, sizeof line, "%s %s\n", when, text);
    if (n > 0) (void)!write(fd, line, (size_t)n < sizeof line ? (size_t)n : sizeof line - 1);
    close(fd);
}
