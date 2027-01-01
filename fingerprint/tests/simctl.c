// simctl FILE new FOREIGN | touch LETTERS | fail AT KIND | rogue N | show
#include "sim.h"
int main(int c, char **v) { sim_state s = { .places = 10, .fail_at = -1 }; FILE *f = fopen(v[1], "r+b"); if (f) { if (fread(&s, sizeof s, 1, f) != 1) return 1; } else f = fopen(v[1], "w+b");
    if (!strcmp(v[2], "new")) { s = (sim_state){ .places = 10, .fail_at = -1 }; sim_foreign(&s, (unsigned)atoi(v[3])); }
    if (!strcmp(v[2], "touch")) { s.fn = 0; snprintf(s.fingers, sizeof s.fingers, "%s", v[3]); }
    if (!strcmp(v[2], "fail") && c > 4) { s.fail_at = atoi(v[3]); s.fail_kind = atoi(v[4]); s.gone = false; }
    if (!strcmp(v[2], "rogue")) s.rogue = atoi(v[3]);
    if (!strcmp(v[2], "show")) { unsigned u = 0, o = 0; for (int i = 0; i < 10; i++) { u += s.e[i][0] != 0; o += s.e[i][0] && !memcmp(s.e[i] + 3, "MDN1", 4); } printf("used=%u ours=%u saves=%u deletes=%u\n", u, o, s.saves, s.deletes); }
    rewind(f); fwrite(&s, sizeof s, 1, f); fclose(f); return 0; }
