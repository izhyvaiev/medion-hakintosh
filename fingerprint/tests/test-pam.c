#include "security/pam_appl.h"
#include <crt_externs.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int fake_argc; char **fake_argv;
#include "../src/pam.c"
int pam_get_item(const pam_handle_t *h, int w, const void **v) { (void)w; *v = h->host; return 0; }
int pam_get_user(pam_handle_t *h, const char **u, const char *p) { (void)p; *u = h->user; return 0; }
static void tool(const char *body) { FILE *f = fopen(FP_TOOL, "w"); fprintf(f, "#!/bin/sh\n%s\n", body); fclose(f); system("chmod 755 " FP_TOOL); }
static int n, bad;
static void want(const char *what, int expect, const char *host, int ac, char **av, const char *opt) {
    pam_handle_t h = { "tester", host }; fake_argc = ac; fake_argv = av; asked = 0; const char *o[] = { opt };
    int r = pam_sm_authenticate(&h, 0, opt ? 1 : 0, o); n++; if (r != expect) { bad = 1; printf("FAILED %s: %d\n", what, r); } }
#define A(...) (char *[]){ "sudo", __VA_ARGS__, NULL }
int main(void) {
    char **plain = A("ls"); void (*before)(int) = signal(SIGINT, SIG_DFL); (void)before;
    tool("[ \"$1 $2\" = 'match tester' ] && [ -z \"$EVIL\" ] && exit 42; exit 1"); setenv("EVIL", "1", 1);
    want("match", PAM_SUCCESS, NULL, 2, plain, NULL); want("check option", PAM_IGNORE, NULL, 2, plain, "check"); want("remote", PAM_IGNORE, "1.2.3.4", 2, plain, NULL);
    want("-n", PAM_IGNORE, NULL, 3, A("-n", "ls"), NULL); want("-kn", PAM_IGNORE, NULL, 3, A("-kn", "ls"), NULL); want("-S", PAM_IGNORE, NULL, 3, A("-S", "ls"), NULL); want("--stdin", PAM_IGNORE, NULL, 3, A("--stdin", "ls"), NULL);
    want("-u name", PAM_SUCCESS, NULL, 4, A("-u", "-n", "ls"), NULL); want("-un", PAM_SUCCESS, NULL, 3, A("-un", "ls"), NULL); want("ls -n", PAM_SUCCESS, NULL, 3, A("ls", "-n"), NULL); want("X=1 -n", PAM_IGNORE, NULL, 4, A("X=1", "-n", "ls"), NULL); want("-- -n", PAM_SUCCESS, NULL, 4, A("--", "-n", "x"), NULL);
    pam_handle_t h = { "tester", NULL }; asked = 0; fake_argc = 2; fake_argv = plain; n++; if (pam_sm_authenticate(&h, 0, 0, NULL) != PAM_SUCCESS || pam_sm_authenticate(&h, 0, 0, NULL) != PAM_IGNORE) { bad = 1; puts("FAILED second time"); }
    for (int i = 0; i < 256; i += i == 41 ? 2 : 1) if (i < 50 || i > 250) { char b[32]; snprintf(b, 32, "exit %d", i); tool(b); want(b, PAM_IGNORE, NULL, 2, plain, NULL); }
    tool("kill -9 $$"); want("killed", PAM_IGNORE, NULL, 2, plain, NULL); tool("kill -11 $$"); want("crashed", PAM_IGNORE, NULL, 2, plain, NULL);
    tool("exec sleep 30"); want("hangs", PAM_IGNORE, NULL, 2, plain, NULL); tool("trap '' TERM; while :; do sleep 0.1; done"); want("ignores TERM", PAM_IGNORE, NULL, 2, plain, NULL);
    tool("sleep 1.5; exit 42"); want("too late", PAM_IGNORE, NULL, 2, plain, NULL); tool("kill -INT $PPID; sleep 0.2; exit 1"); want("Ctrl-C", PAM_IGNORE, NULL, 2, plain, NULL);
    unlink(FP_TOOL); want("tool missing", PAM_IGNORE, NULL, 2, plain, NULL); tool("exit 42"); signal(SIGCHLD, SIG_IGN); want("nobody knows", PAM_IGNORE, NULL, 2, plain, NULL);
    printf("sudo module: %d cases, %s\n", n, bad ? "FAILED" : "passed"); return bad; }
