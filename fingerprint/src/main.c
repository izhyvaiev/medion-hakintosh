// SPDX-License-Identifier: MIT
// medion-fp: everything that touches the reader runs in this program, as root.
#include "session.h"
#include "store.h"
#include "usb_mac.h"
#include <fcntl.h>
#include <pwd.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

enum { MATCHED = 42 };  // exit status of `match`. Not 0, so that no other program can be mistaken for a match
static atomic_bool stop;
static int tty = -1;
static void on_signal(int s) { (void)s; atomic_store(&stop, true); }
#define SAY(...) do { if (tty >= 0) dprintf(tty, __VA_ARGS__); } while (0)

static int bad(const char *what, fp_rc rc) { fprintf(stderr, "%s: %s\n", what, fp_text(rc)); return 10 + (int)rc; }

static uint32_t address(void) {
    char b[17] = { 0 };
    return st_read("address", b, 16) > 0 ? (uint32_t)strtoul(b, NULL, 16) : 0;
}
typedef struct { usb_reader u; fp_io io; fp_reader r; uint32_t at; } conn;
static fp_rc start(conn *c, bool search) {
    c->at = address();
    if (!c->at && !search) return FP_ABSENT;
    fp_rc rc = usb_open(&c->u, &c->io, &c->at, &stop);
    if (rc == FP_OK && (rc = fp_start(&c->r, &c->io)) != FP_OK) { fprintf(stderr, "USB code %x, status %u\n", (unsigned)c->u.error, c->r.last_status); usb_close(&c->u); }
    return rc;
}
static void end(conn *c) { usb_close(&c->u); }

static int owner(const st_prints *all, const fp_table *t, unsigned place) {
    for (unsigned i = 0; i < all->n; i++) if (fp_find(t, all->p[i].label) == (int)place) return (int)i;
    return -1;
}
// Remembers the table, so that a print lost between two visits is noticed.
static void remember(const fp_table *t) { st_write("table", t, sizeof *t); }

static int info(void) {
    conn c; st_prints all; st_guests g; fp_table old;
    if (!st_load(&all) || !st_load_guests(&g)) { fprintf(stderr, "The list of our prints is damaged.\n"); return 3; }
    fp_rc rc = start(&c, true);
    if (rc) return bad("Reader", rc);
    fp_table *t = &c.r.t;
    unsigned used = fp_count(t), ours = 0, in = 0;
    for (unsigned i = 0; i < t->places; i++) {
        int o = owner(&all, t, i);
        int q = -1;
        for (unsigned k = 0; k < g.n; k++) if (fp_find_id(t, g.g[k].id) == (int)i) q = (int)k;
        if (o >= 0) ours++;
        else if (q >= 0) { in++; printf("  place %2u: from Windows, accepted: %s\n", i + 1, g.g[q].name); continue; }
        printf("  place %2u: %s%s%s\n", i + 1, !fp_used(t, i) ? "free" : o < 0 ? "used, not by us (Windows or another system)" : "ours: ",
               o < 0 ? "" : all.p[o].name, o >= 0 && all.p[o].state == 'P' ? " (unfinished)" : "");
    }
    printf("places=%u used=%u free=%u ours=%u others=%u recorded=%u accepted=%u address=%08x\n", t->places, used, t->places - used, ours, used - ours, all.n, in, c.at);
    if (in < g.n) printf("%u accepted finger(s) are no longer in the reader (removed in Windows?)\n", g.n - in);
    if (st_read("table", &old, sizeof old) == (long)sizeof old && old.places == t->places) {
        fp_diff d = fp_compare(&old, t, -1);
        printf("since the last look: %u gone, %u new, %u changed, %u with other unimportant bytes\n", d.lost, d.appeared, d.altered, d.noted);
    }
    remember(t);
    end(&c);
    return 0;
}

static int init(void) {
    uint8_t key[SEAL_KEY];
    char b[16];
    conn c;
    uint32_t at = 0;
    long k = st_read("key", key, sizeof key);
    if (k == -1) { if (!random_bytes(key, sizeof key) || !st_write("key", key, sizeof key)) return 1; }
    else if (k != sizeof key) return 1;
    wipe(key, sizeof key);
    fp_rc rc = usb_open(&c.u, &c.io, &at, &stop);
    if (rc) return bad("Reader", rc);
    usb_close(&c.u);
    int n = snprintf(b, sizeof b, "%08x", at);
    if (!st_write("address", b, (size_t)n)) return 1;
    printf("reader at %s\n", b);
    return 0;
}

static void enroll_say(void *x, fp_event e, unsigned good) {
    (void)x;
    if (e == FP_TOUCH && good < FP_SAMPLES) printf("\a  %u of %u: put the finger on the reader, then lift it\n", good + 1, FP_SAMPLES);
    else if (e == FP_AGAIN) printf("  not clear enough, once more\n");
    else if (e == FP_WRONG) printf("  not recognised, once more\n");
    else if (e == FP_SAVING) printf("  saving\n");
    fflush(stdout);
}
static void touch_say(void *x, fp_event e, unsigned good) {
    (void)x; (void)good;
    puts(e == FP_TOUCH ? "\a  put the finger on the reader, then lift it" : e == FP_WRONG ? "  not recognised, once more" : "  not clear enough, once more");
    fflush(stdout);
}
static bool drop(st_prints *all, const char *label) {
    for (unsigned i = 0; i < all->n; i++) if (!strcmp(all->p[i].label, label)) { memmove(&all->p[i], &all->p[i + 1], (all->n - i - 1) * sizeof all->p[0]); all->n--; return st_save(all); }
    return true;
}
// Takes back a print of this run. Opens the reader anew, the old connection may be out of step.
static fp_rc undo(st_prints *all, const char *label) {
    conn c;
    atomic_store(&stop, false);
    fp_rc rc = start(&c, false);
    if (rc) return rc;
    rc = fp_remove(&c.r, label);
    if (c.r.t.places && (rc == FP_OK || rc == FP_MISSING)) remember(&c.r.t);
    end(&c);
    if (rc == FP_MISSING) rc = FP_OK;
    if (rc == FP_OK && !drop(all, label)) rc = FP_CHANGED;
    return rc;
}

static int enroll(uid_t uid, const char *name) {
    st_prints all; conn c; fp_table before; int place;
    int lock = st_lock();
    if (lock < 0) return bad("Enrolment", FP_BUSY);
    if (!st_load(&all)) { fprintf(stderr, "The list of our prints is damaged.\n"); return 3; }
    for (unsigned i = all.n; i--; )             // left over from an interrupted run
        if (all.p[i].state == 'P') { char old[FP_LABEL + 1]; memcpy(old, all.p[i].label, sizeof old); fp_rc u = undo(&all, old); if (u) return bad("Cleaning up", u); }
    if (all.n == ST_MAX) { fprintf(stderr, "The list of our prints is full.\n"); return 3; }
    fp_rc rc = start(&c, false);
    if (rc) return bad("Reader", rc);
    before = c.r.t;
    st_print *p = &all.p[all.n];
    *p = (st_print){ .state = 'P', .uid = uid };
    snprintf(p->name, sizeof p->name, "%s", name);
    // Write down the label first: even after a crash the print can be recognised as ours and removed.
    if (!st_label(p->label) || (all.n++, !st_save(&all))) { end(&c); fprintf(stderr, "Cannot write the list of our prints.\n"); return 3; }
    char label[FP_LABEL + 1]; memcpy(label, p->label, sizeof label);
    rc = fp_enroll(&c.r, label, 180000, enroll_say, NULL, &place);
    fp_rc seen = rc == FP_OK ? fp_reload(&c.r) : rc;
    bool listed = seen == FP_OK && fp_find(&c.r.t, label) == place;
    end(&c);
    if (!listed) {
        fp_rc u = undo(&all, label);
        if (u) fprintf(stderr, "The unfinished print could not be removed yet (%s). It is noted, `fingerprint.sh uninstall` removes it.\n", fp_text(u));
        return bad("Enrolment", rc ? rc : seen ? seen : FP_MISSING);
    }
    fp_diff d = fp_compare(&before, &c.r.t, place);
    printf("Other prints: %s (%u gone, %u changed, %u new, %u unimportant bytes)\n", d.lost || d.altered ? "DIFFERENT" : "unchanged", d.lost, d.altered, d.appeared, d.noted);
    remember(&c.r.t);
    printf("\nStored in place %d. Now the test: touch the reader once more with the SAME finger.\n\a", place + 1);
    fflush(stdout);
    // A new connection, and the chip has to find the finger by itself. Only then is the print used.
    conn t; unsigned which, wrong = 0;
    rc = start(&t, false);
    if (!rc) { rc = fp_identify(&t.r, (const char (*)[FP_LABEL])label, 1, NULL, 0, 40000, 3, touch_say, NULL, &which, &wrong); end(&t); }
    if (rc) {
        fp_rc u = undo(&all, label);
        fprintf(stderr, "The test failed, the new print was %s.\n", u ? "NOT removed yet, it is noted" : "removed again");
        return bad("Test", rc);
    }
    all.p[all.n - 1].state = 'A';
    if (!st_save(&all)) { undo(&all, label); return 3; }
    printf("Recognised. The print \"%s\" is ready.\n", name);
    st_event("print stored");
    return d.lost || d.altered ? 4 : 0;
}

// Allows one finger that Windows stored. Two touches, each with a new connection, must name the same place. Changes nothing in the reader.
static int accept_guest(uid_t uid, const char *name) {
    st_guests g; st_prints all; conn c; uint8_t id[2][FP_ID];
    int lock = st_lock();
    if (lock < 0) return bad("Accepting", FP_BUSY);
    if (!st_load(&all) || !st_load_guests(&g)) { fprintf(stderr, "The list of prints is damaged.\n"); return 3; }
    for (int i = 0; i < 2; i++) {
        int place;
        fp_rc rc = start(&c, false);
        if (rc) return bad("Reader", rc);
        if (i) { puts("  once more, the SAME finger"); c.io.nap(c.io.ctx, 1000); }    // time to lift it
        rc = fp_which(&c.r, 40000, 3, touch_say, NULL, &place);
        if (rc == FP_OK && owner(&all, &c.r.t, (unsigned)place) >= 0) rc = FP_DUPLICATE;
        if (rc == FP_OK) memcpy(id[i], c.r.t.e[place] + 2, FP_ID);
        end(&c);
        if (rc == FP_DUPLICATE) { printf("This is the finger you stored in macOS. It works already.\n"); return 15; }
        if (rc == FP_MISSING) fprintf(stderr, "The chip knows this finger but names it in a way this program does not expect. %s\n", c.r.note);
        if (rc) return bad("Accepting", rc);
        if (!fp_foreign(id[i]) || fp_find_id(&c.r.t, id[i]) != place) { fprintf(stderr, "This print has no name of its own, it cannot be accepted safely.\n"); return 10 + FP_REFUSED; }
    }
    if (memcmp(id[0], id[1], FP_ID)) { fprintf(stderr, "These were two different fingers, nothing was changed.\n"); return 10 + FP_NOMATCH; }
    unsigned k = 0;
    while (k < g.n && (g.g[k].uid != uid || memcmp(g.g[k].id, id[0], FP_ID))) k++;
    if (k == ST_MAX) { fprintf(stderr, "The list is full.\n"); return 3; }
    if (k == g.n) g.n++;
    g.g[k].uid = uid; memcpy(g.g[k].id, id[0], FP_ID);
    snprintf(g.g[k].name, sizeof g.g[k].name, "%s", name);
    if (!st_save_guests(&g)) return 3;
    printf("Accepted. \"%s\" from Windows now works in macOS too.\n", name);
    st_event("a finger of Windows was accepted");
    return 0;
}

// For one user. Only finished prints count.
fp_rc fp_match_user(uid_t uid, unsigned wait_ms, unsigned tries, atomic_bool *cancel, fp_progress say, unsigned *wrong) {
    st_prints all; st_guests g; char labels[ST_MAX][FP_LABEL]; uint8_t ids[ST_MAX][FP_ID]; unsigned n = 0, m = 0, which;
    usb_reader u; fp_io io; fp_reader r;
    *wrong = 0;
    uint32_t at = address();
    if (!st_load(&all) || !st_load_guests(&g)) return FP_REFUSED;
    for (unsigned i = 0; i < all.n; i++) if (all.p[i].state == 'A' && all.p[i].uid == uid) memcpy(labels[n++], all.p[i].label, FP_LABEL);
    for (unsigned i = 0; i < g.n; i++) if (g.g[i].uid == uid) memcpy(ids[m++], g.g[i].id, FP_ID);
    if (!n && !m) return FP_MISSING;
    if (!at) return FP_ABSENT;
    fp_rc rc = usb_open(&u, &io, &at, cancel);
    if (rc) return rc;
    rc = fp_start(&r, &io);
    if (!rc) rc = fp_identify(&r, (const char (*)[FP_LABEL])labels, n, (const uint8_t (*)[FP_ID])ids, m, wait_ms, tries, say, NULL, &which, wrong);
    usb_close(&u);
    return rc;
}

static void sudo_say(void *x, fp_event e, unsigned good) {
    (void)x; (void)good;
    SAY("%s\n", e == FP_TOUCH ? "Touch the fingerprint reader, or press Ctrl-C to type the password." : e == FP_WRONG ? "Not recognised, once more." : "Not clear enough, once more.");
}
// Called by the sudo module. Every result but a match means: ask for the password.
static int match(const char *user) {
    struct passwd *pw = getpwnam(user);
    unsigned wrong = 0;
    char none;
    int asid = se_my_asid();
    if (!pw || asid <= 0) return 1;
    uid_t uid = pw->pw_uid;
    if (st_read("off-sudo", &none, 1) != -1) return 2;
    // Only for the person in front of the laptop: same session as the unlocked desktop. Not over ssh, not from a service.
    if (se_console(uid, asid, 0) != SE_DESKTOP) return 3;
    if (!st_may_try("sudo", (uint64_t)time(NULL), 300)) { if ((tty = open("/dev/tty", O_WRONLY | O_NOCTTY | O_CLOEXEC)) >= 0) SAY("Too many wrong fingers, touch is paused for 5 minutes.\n"); return 4; }
    if ((tty = open("/dev/tty", O_WRONLY | O_NOCTTY | O_CLOEXEC)) < 0) return 5;
    fp_rc rc = fp_match_user(uid, 10000, 3, &stop, sudo_say, &wrong);
    st_wrong("sudo", (uint64_t)time(NULL), wrong);
    if (rc == FP_OK && !atomic_load(&stop) && se_console(uid, asid, 0) == SE_DESKTOP) { st_good("sudo"); st_event("sudo: matched"); return MATCHED; }
    if (rc == FP_NOMATCH) st_event("sudo: wrong finger");
    if (rc != FP_MISSING && rc != FP_ABSENT && rc != FP_CANCELLED) SAY("Fingerprint: %s. Please use the password.\n", fp_text(rc));
    return 10 + (int)rc;
}
static int try_finger(uid_t uid) {
    unsigned wrong;
    tty = STDOUT_FILENO;
    fp_rc rc = fp_match_user(uid, 20000, 1, &stop, NULL, &wrong);
    printf("result: %s\n", rc ? fp_text(rc) : "recognised");
    return rc == FP_OK ? MATCHED : 10 + (int)rc;
}

static int remove_all(void) {
    st_prints all; conn c; int left = 0;
    int lock = st_lock();
    if (lock < 0) return bad("Removal", FP_BUSY);
    if (!st_load(&all)) { fprintf(stderr, "The list of our prints is damaged, nothing was removed.\n"); return 3; }
    if (!all.n) { printf("No prints of ours.\n"); return 0; }
    fp_rc rc = start(&c, false);
    if (rc) return bad("Reader", rc);
    for (unsigned i = all.n; i--; ) {
        char label[FP_LABEL + 1]; memcpy(label, all.p[i].label, sizeof label);
        rc = fp_remove(&c.r, label);
        printf("  \"%s\": %s\n", all.p[i].name, rc == FP_OK ? "removed" : rc == FP_MISSING ? "was already gone" : fp_text(rc));
        if (rc == FP_CHANGED) { left = 1; remember(&c.r.t); break; }     // stop at once, do not make it worse
        if ((rc == FP_OK || rc == FP_MISSING) && drop(&all, label)) continue;
        left = 1;
        if (c.r.broken) break;
    }
    if (!c.r.broken) remember(&c.r.t);
    end(&c);
    if (!left) st_event("our prints removed");
    return left ? 4 : 0;
}

int run_daemon(atomic_bool *stop);
int main(int argc, char **argv) {
    const char *cmd = argc > 1 ? argv[1] : "";
    if (geteuid() || setgid(0) || setuid(0)) { fprintf(stderr, "Only for root. Use fingerprint.sh.\n"); return 64; }
    umask(077);
    struct sigaction sa = { .sa_handler = on_signal };
    sigaction(SIGINT, &sa, NULL); sigaction(SIGTERM, &sa, NULL); sigaction(SIGHUP, &sa, NULL);
    signal(SIGPIPE, SIG_IGN);
    if (!strcmp(cmd, "match") && argc == 3) return match(argv[2]);
    if (!strcmp(cmd, "info") && argc == 2) return info();
    if (!strcmp(cmd, "init") && argc == 2) return init();
    if (!strcmp(cmd, "enroll") && argc == 4) { int uid = atoi(argv[2]); return uid < 501 ? 64 : enroll((uid_t)uid, argv[3]); }
    if (!strcmp(cmd, "accept") && argc == 4) { int uid = atoi(argv[2]); return uid < 501 ? 64 : accept_guest((uid_t)uid, argv[3]); }
    if (!strcmp(cmd, "accept-none") && argc == 2) { int l = st_lock(); return l >= 0 && st_delete("accepted") ? 0 : 1; }
    if (!strcmp(cmd, "try") && argc == 3) return try_finger((uid_t)atoi(argv[2]));
    if (!strcmp(cmd, "remove-ours") && argc == 2) return remove_all();
    if (!strcmp(cmd, "daemon") && argc == 2) return run_daemon(&stop);
    fprintf(stderr, "Use fingerprint.sh.\n");
    return 64;
}
