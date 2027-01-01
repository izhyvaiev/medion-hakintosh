// SPDX-License-Identifier: MIT
// Loads the module through a separate test service. Nothing of sudo is touched. 0 = loads and behaves
#include <security/pam_appl.h>
#include <stdio.h>
static int talk(int n, const struct pam_message **m, struct pam_response **r, void *d) { (void)n; (void)m; (void)r; (void)d; return PAM_CONV_ERR; }
int main(int argc, char **argv) {
    pam_handle_t *h = NULL;
    struct pam_conv c = { talk, NULL };
    if (argc != 2) return 64;
    int rc = pam_start(argv[1], "root", &c, &h);
    if (rc != PAM_SUCCESS) { fprintf(stderr, "pam_start %d\n", rc); return 1; }
    rc = pam_authenticate(h, 0);            // our module says "ignore", the next line refuses: must NOT be a success
    pam_end(h, rc);
    fprintf(stderr, "pam_authenticate %d\n", rc);
    return rc == PAM_SUCCESS ? 2 : 0;
}
