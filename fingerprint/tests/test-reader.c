#include "sim.h"
#include "policy.h"
#include "store.h"
#include <sys/stat.h>
#include <unistd.h>
static const char *L = "MDN1ABCDEFGHIJKLMNOPQRSTUVWX", *L2 = "MDN1ZZZZZZZZZZZZZZZZZZZZZZZZ";
static unsigned checks;
#define OK(x) do { checks++; if (!(x)) { fprintf(stderr, "FAILED %s:%d %s\n", __FILE__, __LINE__, #x); exit(1); } } while (0)
static sim_state S; static sim M; static fp_io IO; static fp_reader R;
static void reset(unsigned foreign) { S = (sim_state){ .places = 10, .fail_at = -1 }; sim_foreign(&S, foreign); M = (sim){ .s = &S }; IO = sim_io(&M); }
static void connect(void) { M = (sim){ .s = &S }; OK(fp_start(&R, &IO) == FP_OK); }
static void touch(const char *f) { S.fn = 0; snprintf(S.fingers, sizeof S.fingers, "%s", f); }
static fp_rc ident(unsigned tries, unsigned *wrong) { unsigned w; char l[2][FP_LABEL]; memcpy(l[0], L2, 28); memcpy(l[1], L, 28); fp_rc r = fp_identify(&R, (const char (*)[FP_LABEL])l, 2, NULL, 0, 7000, tries, NULL, NULL, &w, wrong); if (!r) OK(w == 1); else OK(w == ~0u); return r; }

static void normal(void) {
    int p; unsigned w;
    reset(3); connect(); OK(fp_count(&R.t) == 3); touch("aaa?aaa.aaa");
    OK(fp_enroll(&R, L, 60000, NULL, NULL, &p) == FP_OK && p == 3 && S.saves == 1 && S.stops == 0);
    fp_table b = R.t; OK(!fp_reload(&R)); fp_diff d = fp_compare(&b, &R.t, 3); OK(!d.lost && !d.altered && !d.appeared);
    connect(); touch("..a"); OK(ident(1, &w) == FP_OK && !w);
    connect(); touch("b"); OK(ident(1, &w) == FP_NOMATCH && w == 1);
    connect(); touch("w"); OK(ident(1, &w) == FP_NOMATCH);                        // a finger from Windows
    { uint8_t g[2][FP_ID]; unsigned x; int pl; memcpy(g[0], S.e[1] + 2, FP_ID); memcpy(g[1], S.e[0] + 2, FP_ID); g[1][32] ^= 1;   // g[1] differs in the last byte: not in the table
      #define GUEST(f, m, t) (connect(), touch(f), fp_identify(&R, (const char (*)[FP_LABEL])L, 1, (const uint8_t (*)[FP_ID])g, m, 7000, t, NULL, NULL, &x, &w))
      OK(GUEST("x", 1, 1) == FP_OK && x == 1 && !w); OK(GUEST("a", 1, 1) == FP_OK && x == 0); OK(GUEST("w", 2, 1) == FP_NOMATCH && w == 1); OK(GUEST("y", 2, 1) == FP_NOMATCH); OK(GUEST("x", 0, 1) == FP_NOMATCH);
      connect(); touch("?x"); OK(fp_which(&R, 7000, 3, NULL, NULL, &pl) == FP_OK && pl == 1); connect(); touch("a"); OK(fp_which(&R, 7000, 3, NULL, NULL, &pl) == FP_OK && pl == 3); connect(); touch("bbb"); OK(fp_which(&R, 7000, 3, NULL, NULL, &pl) == FP_NOMATCH && pl == -1);
      S.e[1][0] = 0; OK(GUEST("x", 1, 1) == FP_NOMATCH); connect(); OK(fp_identify(&R, NULL, 0, (const uint8_t (*)[FP_ID])g, 1, 7000, 1, NULL, NULL, &x, &w) == FP_MISSING); S.e[1][0] = 1;
      S.e[5][0] = 1; memcpy(S.e[5] + 2, g[0], FP_ID); OK(GUEST("x", 1, 1) == FP_NOMATCH); S.e[5][0] = 0;                                // the same name twice: not trusted
      memset(g[0] + 1, 7, 32); OK(!fp_foreign(g[0])); memcpy(g[0], S.e[1] + 2, FP_ID); OK(fp_foreign(g[0])); g[0][0] = 0xff; OK(!fp_foreign(g[0])); OK(!S.deletes && S.saves == 1); }
    connect(); touch("b?ba"); OK(ident(3, &w) == FP_OK && w == 2);
    connect(); touch(""); unsigned st = S.stops; OK(ident(1, &w) == FP_TIMEOUT && S.stops == st + 1);
    connect(); touch("aaaaaaaaa"); OK(fp_enroll(&R, L2, 60000, NULL, NULL, &p) == FP_DUPLICATE && S.saves == 1);
    connect(); OK(fp_enroll(&R, L, 60000, NULL, NULL, &p) == FP_REFUSED);
    connect(); OK(fp_enroll(&R, "short", 1, NULL, NULL, &p) == FP_REFUSED);
    connect(); touch("ccc"); OK(fp_enroll(&R, L2, 5000, NULL, NULL, &p) == FP_TIMEOUT && p == -1 && S.saves == 1);
    connect(); touch("ccc"); S.stop_at = S.t + 400; OK(fp_enroll(&R, L2, 50000, NULL, NULL, &p) == FP_CANCELLED); S.stop_at = 0;
    connect(); OK(fp_remove(&R, L2) == FP_MISSING && !S.deletes);
    connect(); OK(fp_remove(&R, L) == FP_OK && S.deletes == 1 && fp_count(&R.t) == 3);
    connect(); OK(ident(1, &w) == FP_MISSING);
    reset(10); connect(); OK(fp_enroll(&R, L, 9000, NULL, NULL, &p) == FP_FULL && !S.saves);
    reset(2); S.rogue = 1; connect(); b = R.t; touch("aaaaaaaaa"); OK(!fp_enroll(&R, L, 9000, NULL, NULL, &p) && !fp_reload(&R)); d = fp_compare(&b, &R.t, p); OK(d.lost == 1);
    S.rogue = 2; S.e[0][0] = 1; connect(); OK(fp_remove(&R, L) == FP_CHANGED);
    reset(2); for (int i = 4; i < 6; i++) { S.e[i][0] = 1; S.e[i][2] = 0xff; memcpy(S.e[i] + 3, L, 28); } connect(); OK(fp_remove(&R, L) == FP_REFUSED && !S.deletes);
    for (unsigned n = 0; n < 256; n++) { reset(0); S.places = n; M = (sim){ .s = &S }; if (n > 58) continue; OK((fp_start(&R, &IO) == FP_OK) == (n >= 1 && n <= 32)); }
}
// Every single packet fails once in every way, for enrolment, search and removal. Foreign prints must survive, no crash.
static void faults(void) {
    for (int kind = 0; kind < 5; kind++) for (int at = 0; at < 110; at++) for (int job = 0; job < 3; job++) {
        int p; unsigned w; reset(3); uint8_t before[3][35]; memcpy(before, S.e, sizeof before);
        if (job) { S.e[3][0] = 1; S.e[3][2] = 0xff; memcpy(S.e[3] + 3, L, 28); S.who[3] = 'a'; }
        S.fail_at = at; S.fail_kind = kind; M = (sim){ .s = &S };
        fp_rc r = fp_start(&R, &IO); bool hit;
        if (r == FP_OK) {
            touch(job == 0 ? "aaaaaaaaa" : "b.a");
            r = job == 0 ? fp_enroll(&R, L, 20000, NULL, NULL, &p) : job == 1 ? ident(3, &w) : fp_remove(&R, L);
            hit = S.packets > at; OK(r != FP_OK || !hit || job == 0 || kind >= 0);
            if (r == FP_OK && job == 0) OK(S.saves == 1 && S.e[3][0]);
            if (r == FP_OK && job == 2) OK(S.deletes == 1);
        }
        OK(!memcmp(before, S.e, sizeof before)); OK(!S.all_deletes);
        // afterwards, with a healthy connection, the state can be read and cleaned up by label
        S.fail_at = -1; S.gone = false; connect(); r = fp_remove(&R, L); OK(r == FP_OK || r == FP_MISSING); OK(fp_count(&R.t) == 3);
    }
}
static void files(void) {
    char d[] = "/tmp/fpXXXXXX", b[64]; st_prints a, c; OK(mkdtemp(d)); st_dir = d;
    OK(st_load(&a) && !a.n); a.n = 2; for (int i = 0; i < 2; i++) { a.p[i] = (st_print){ .state = i ? 'A' : 'P', .uid = 501 }; OK(st_label(a.p[i].label)); } strcpy(a.p[1].name, "left\nA 0 thumb");
    OK(strcmp(a.p[0].label, a.p[1].label)); OK(st_save(&a) && st_load(&c) && c.n == 2 && c.p[1].uid == 501 && !strcmp(c.p[1].label, a.p[1].label) && !strcmp(c.p[1].name, "left_A 0 thumb"));
    OK(st_write("prints", "A 501 WRONG x\n", 14) && !st_load(&c) && !c.n); OK(st_write("prints", "A 501 MDN1", 10) && !st_load(&c)); OK(st_write("prints", "A\0", 2) && !st_load(&c));
    char p[99]; snprintf(p, 99, "%s/prints", d); OK(!chmod(p, 0666) && st_read("prints", b, 64) == -2); OK(!unlink(p) && !symlink("/etc/passwd", p) && st_read("prints", b, 64) == -2 && !st_load(&c));
    { st_guests a2 = { .n = 2 }, b2; sim_state q = { 0 }; sim_foreign(&q, 2); for (int i = 0; i < 2; i++) { memcpy(a2.g[i].id, q.e[i] + 2, FP_ID); a2.g[i].uid = 501 + (unsigned)i; strcpy(a2.g[i].name, i ? "x\n501 y" : "right thumb"); }
      OK(st_load_guests(&b2) && !b2.n); OK(st_save_guests(&a2) && st_load_guests(&b2) && b2.n == 2 && b2.g[1].uid == 502 && !memcmp(b2.g[1].id, a2.g[1].id, FP_ID) && !strcmp(b2.g[0].name, "right thumb") && !strcmp(b2.g[1].name, "x_501 y"));
      OK(st_write("accepted", "501 f5aa x\n", 11) && !st_load_guests(&b2) && !b2.n); char z[99] = "501 "; memset(z + 4, 'f', 66); strcpy(z + 70, " x\n"); OK(st_write("accepted", z, 73) && !st_load_guests(&b2)); a2.n = 0; OK(st_save_guests(&a2) && st_load_guests(&b2) && !b2.n); }
    OK(st_read("../x", b, 64) < 0 && !st_write("../x", b, 1));
    for (int i = 0; i < 4; i++) st_wrong("unlock", 1000, 1);
    OK(st_may_try("unlock", 1000, 0)); st_wrong("unlock", 1000, 1); OK(!st_may_try("unlock", 1u << 30, 0)); st_good("unlock"); OK(st_may_try("unlock", 1, 0));
    st_wrong("sudo", 1000, 5); OK(!st_may_try("sudo", 1299, 300) && !st_may_try("sudo", 900, 300)); OK(st_may_try("sudo", 1300, 300) && st_may_try("sudo", 1301, 300));
    OK(st_write("wrong-sudo", "junk", 4) && !st_may_try("sudo", 5, 300));
    int l = st_lock(); OK(l >= 0 && st_lock() < 0); close(l); OK((l = st_lock()) >= 0); close(l);
    for (int i = 0; i < 2000; i++) st_event("something happened"); snprintf(p, 99, "%s/events", d); struct stat s; OK(!stat(p, &s) && s.st_size < 33000);
    uint8_t k[32], k2[32], box[SEAL_BOX], pw[SEAL_PW + 1], in[256]; size_t n; random_bytes(k, 32); random_bytes(k2, 32); random_bytes(in, 256);
    for (unsigned len = 0; len <= 256; len++) { bool good = len && len < 256; OK(seal_close(k, 501, in, len, box) == good); if (!good) continue; OK(seal_open(k, 501, box, sizeof box, pw, &n) && n == len && !memcmp(pw, in, n)); }
    seal_close(k, 501, in, 20, box); OK(!seal_open(k2, 501, box, sizeof box, pw, &n) && !seal_open(k, 502, box, sizeof box, pw, &n) && !seal_open(k, 501, box, sizeof box - 1, pw, &n));
    for (unsigned i = 0; i < sizeof box; i++) { box[i] ^= 1; OK(!seal_open(k, 501, box, sizeof box, pw, &n) && !n); box[i] ^= 1; }
    snprintf(p, 99, "rm -rf %s", d); OK(!system(p));
}
static void policy(void) {
    po_state s = { 0 }; po_now n = { .lit = true, .locked = true, .field_ready = true, .allowed = true }; double t = 100;
    OK(po_tick(&s, &n, t) == PO_WAIT && po_tick(&s, &n, t + 1) == PO_WAIT && po_tick(&s, &n, t + 1.3) == PO_LISTEN);
    po_finish(&s, PO_ABSENT, t + 1.3); OK(po_tick(&s, &n, t + 2) == PO_WAIT && po_tick(&s, &n, t + 2.4) == PO_LISTEN);
    for (int i = 0; i < 4; i++) { po_finish(&s, PO_NOMATCH, t + 3 + i); OK(po_tick(&s, &n, t + 3.8 + i) == PO_LISTEN); } po_finish(&s, PO_NOMATCH, t + 9); OK(po_tick(&s, &n, t + 11) == PO_REST);
    n.lit = false; po_tick(&s, &n, t + 12); n.lit = true; OK(po_tick(&s, &n, t + 20) == PO_REST);            // dark and lit again: no new tries
    n.locked = false; OK(po_tick(&s, &n, t + 21) == PO_REST && !s.wrong); n.locked = true; t = 200; po_tick(&s, &n, t); OK(po_tick(&s, &n, t + 2) == PO_LISTEN);
    po_finish(&s, PO_MATCH, t + 2); OK(po_tick(&s, &n, t + 9) == PO_REST); s = (po_state){ 0 }; t = 300; po_tick(&s, &n, t);
    OK(po_tick(&s, &n, t + 59) == PO_LISTEN && po_tick(&s, &n, t + 61) == PO_WAIT); n.user_active = true; OK(po_tick(&s, &n, t + 62) == PO_LISTEN); n.user_active = false;
    n.sleeping = true; OK(po_tick(&s, &n, t + 500) == PO_REST); n.sleeping = false; po_tick(&s, &n, t + 9000); OK(po_tick(&s, &n, t + 9001) == PO_LISTEN);
    n.allowed = false; OK(po_tick(&s, &n, t + 9002) == PO_REST);
    uint16_t o[8]; OK(po_utf16((const uint8_t *)"a\xc3\xa9\xf0\x9f\x98\x80", 7, o, 8) == 4 && o[1] == 0xe9 && o[2] == 0xd83d && o[3] == 0xde00);
    OK(!po_utf16((const uint8_t *)"\xc0\x80", 2, o, 8) && !po_utf16((const uint8_t *)"a\n", 2, o, 8) && !po_utf16((const uint8_t *)"\xed\xa0\x80", 3, o, 8) && !po_utf16((const uint8_t *)"\xe2\x82", 2, o, 8) && !po_utf16((const uint8_t *)"123456789", 9, o, 8));
}
int main(void) { normal(); faults(); files(); policy(); printf("reader, files, policy: %u checks passed\n", checks); }
