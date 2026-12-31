#include "X1ELid.h"
#include <cstdio>
#include <cstdlib>
using namespace x1e_lid;
#define CHECK(c) do { if (!(c)) { printf("FAILED line %d: %s\n", __LINE__, #c); exit(1); } } while (0)
static Event run(State &s, bool raw, int n) { Event e = kNone; for (int i = 0; i < n; i++) { Event x = step(s, raw); if (x != kNone) { CHECK(e == kNone); e = x; } } return e; }
int main()
{
    State s; CHECK(!tell(s, false));
    CHECK(run(s, false, 1000) == kNone && s.open && !tell(s, false));          // stuck closed from the start: never dark
    CHECK(run(s, true, 1) == kNone && s.seenOpen && tell(s, false)); s.told = 1; CHECK(!tell(s, false));
    CHECK(run(s, false, 2) == kNone && run(s, true, 1) == kNone && run(s, false, 2) == kNone && s.open);   // short flicker
    CHECK(run(s, true, 1) == kNone && run(s, false, 3) == kClosed && !s.open);
    CHECK(tell(s, false) && !tell(s, true)); s.told = 0;
    CHECK(run(s, false, 100) == kNone && !tell(s, false));
    CHECK(run(s, true, 2) == kNone && !s.open && run(s, false, 1) == kNone && run(s, true, 3) == kOpened && s.open);
    CHECK(tell(s, true) && tell(s, false)); s.told = 1;
    CHECK(run(s, false, 3) == kClosed && run(s, true, 3) == kOpened && !tell(s, false));   // closed and opened before it was told
    puts("test-lid: all passed");
}
