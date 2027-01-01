// Stand-ins for the macOS parts of medion-fp: the reader keeps its state in a file, so that several runs see the same chip
#include "sim.h"
#include "session.h"
#include "usb_mac.h"
#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>
static sim M; static sim_state *S;
fp_rc usb_open(usb_reader *u, fp_io *io, uint32_t *where, atomic_bool *stop) {
    const char *f = getenv("SIM"); (void)u; (void)stop;
    if (!f || getenv("SIM_ABSENT")) return FP_ABSENT;
    if (*where && *where != 0x03120000) return FP_ABSENT;
    int fd = open(f, O_RDWR); S = mmap(NULL, sizeof *S, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0); close(fd);
    if (S == MAP_FAILED) abort();
    S->packets = 0; M = (sim){ .s = S }; *io = sim_io(&M); *where = 0x03120000; return FP_OK;
}
void usb_close(usb_reader *u) { (void)u; if (S) munmap(S, sizeof *S); S = NULL; }
se_state se_console(uid_t uid, int asid, pid_t p) { (void)uid; (void)asid; (void)p; const char *s = getenv("SIM_SCREEN"); return s ? (se_state)atoi(s) : SE_DESKTOP; }
int se_my_asid(void) { return 100; }
int run_daemon(atomic_bool *s) { (void)s; return 0; }
