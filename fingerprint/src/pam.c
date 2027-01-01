// SPDX-License-Identifier: MIT
// sudo by touch. Runs inside sudo, so it does almost nothing itself: it starts our root program and waits for a limited time.
// It can only say "yes, matched" or "ignore me": the password question always follows if there was no match.
#include <crt_externs.h>
#include <errno.h>
#include <signal.h>
#include <spawn.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#define PAM_SM_AUTH
#include <security/pam_appl.h>
#include <security/pam_modules.h>
#ifndef FP_TOOL
#define FP_TOOL "/Library/MedionFingerprint/medion-fp"
#endif
#ifndef FP_LIMIT
#define FP_LIMIT 20000
#endif
#define EXPORT __attribute__((visibility("default")))
enum { MATCHED = 42 };
static int asked;           // once per sudo, not again after every wrong password

static long long ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000LL + t.tv_nsec / 1000000; }

// sudo -n, -S, -A: a script is waiting, nobody will touch anything.
static int unattended(int argc, char **argv) {
    for (int i = 1; i < argc && argv[i]; i++) {
        const char *a = argv[i];
        if (a[0] != '-' || !a[1]) return strchr(a, '=') && a[0] != '/' ? unattended(argc - i, argv + i) : 0;
        if (a[1] == '-') {
            if (!a[2]) return 0;
            if (!strcmp(a, "--non-interactive") || !strcmp(a, "--stdin") || !strcmp(a, "--askpass")) return 1;
            continue;
        }
        for (const char *c = a + 1; *c; c++) {
            if (*c == 'n' || *c == 'S' || *c == 'A') return 1;
            if (strchr("CDghpRrTtUu", *c)) { if (!c[1]) i++; break; }   // takes a value
        }
    }
    return 0;
}

EXPORT int pam_sm_authenticate(pam_handle_t *pamh, int flags, int argc, const char **argv) {
    const char *user = NULL;
    const void *host = NULL;
    (void)flags;
    for (int i = 0; i < argc; i++) if (!strcmp(argv[i], "check")) return PAM_IGNORE;
    if (asked || geteuid() || unattended(*_NSGetArgc(), *_NSGetArgv())) return PAM_IGNORE;
    if (pam_get_item(pamh, PAM_RHOST, &host) == PAM_SUCCESS && host && *(const char *)host) return PAM_IGNORE;
    if (pam_get_user(pamh, &user, NULL) != PAM_SUCCESS || !user || !*user || user[0] == '-') return PAM_IGNORE;
    asked = 1;

    char *const args[] = { (char *)FP_TOOL, (char *)"match", (char *)user, NULL }, *const env[] = { (char *)"PATH=/usr/bin:/bin:/usr/sbin:/sbin", (char *)"LC_ALL=C", NULL };
    posix_spawn_file_actions_t f;
    posix_spawnattr_t a;
    sigset_t none, def;
    struct sigaction ign, old;
    pid_t pid = -1;
    int st = 0, got = 0, match = 0;
    if (posix_spawn_file_actions_init(&f)) return PAM_IGNORE;
    if (posix_spawnattr_init(&a)) { posix_spawn_file_actions_destroy(&f); return PAM_IGNORE; }
    sigemptyset(&none); sigemptyset(&def);
    sigaddset(&def, SIGINT); sigaddset(&def, SIGTERM); sigaddset(&def, SIGHUP); sigaddset(&def, SIGQUIT); sigaddset(&def, SIGCHLD);
    int bad = 0;
    for (int fd = 0; fd < 3; fd++) bad |= posix_spawn_file_actions_addopen(&f, fd, "/dev/null", fd ? 1 : 0, 0);   // O_WRONLY, O_RDONLY
    bad |= posix_spawnattr_setsigmask(&a, &none) | posix_spawnattr_setsigdefault(&a, &def);
    bad |= posix_spawnattr_setflags(&a, POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT);
    memset(&ign, 0, sizeof ign);
    ign.sa_handler = SIG_IGN;
    int held = !sigaction(SIGINT, &ign, &old);      // Ctrl-C ends the waiting, not sudo
    if (!bad && !posix_spawn(&pid, FP_TOOL, &f, &a, args, env) && pid > 0) {
        long long t0 = ms();
        for (int told = 0;;) {
            pid_t r = waitpid(pid, &st, WNOHANG);
            if (r == pid) { got = 1; break; }
            if (r < 0 && errno != EINTR) break;     // nobody knows the result: no match
            long long t = ms() - t0;
            if (!told && t > FP_LIMIT) { kill(pid, SIGTERM); told = 1; }
            else if (told == 1 && t > FP_LIMIT + 3000) { kill(pid, SIGKILL); told = 2; }
            else if (told == 2 && t > FP_LIMIT + 5000) break;
            struct timespec z = { 0, 20000000 };
            nanosleep(&z, NULL);
        }
        match = got && ms() - t0 <= FP_LIMIT && WIFEXITED(st) && WEXITSTATUS(st) == MATCHED;
    }
    if (held) sigaction(SIGINT, &old, NULL);
    posix_spawnattr_destroy(&a);
    posix_spawn_file_actions_destroy(&f);
    return match ? PAM_SUCCESS : PAM_IGNORE;
}
EXPORT int pam_sm_setcred(pam_handle_t *pamh, int flags, int argc, const char **argv) { (void)pamh; (void)flags; (void)argc; (void)argv; return PAM_SUCCESS; }
