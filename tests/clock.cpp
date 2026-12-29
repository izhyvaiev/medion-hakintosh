#include "X1ERtc.h"
#include <cassert>
#include <cstdio>
struct Io { uint32_t n = 200, slot = 77, val = 66733845, err = 0; bool never = false, torn = false; int cmds = 0; uint32_t last = 0, lastReg = 0;
  uint32_t core(uint32_t i) { if (i == 1) return n; uint32_t k = i - 0x800; assert(k < 1024); return k == slot ? 0x061u << 8 : 0x1EBu << 8; }
  uint32_t obsv(uint32_t i) { assert(i < x1e_rtc::kObsvBytes / 4); assert(i / 8 == slot); if (i % 8 == 2) return never ? 0 : 1u | err; assert(i % 8 == 6); return torn && cmds == 1 ? val - 256 : val + (cmds > 3); }
  void command(uint32_t i, uint32_t v) { assert(i == slot * 8); assert(v == ((1u << 27) | (0x48u << 4) | 3u)); cmds++; } };
int main() { uint32_t c = 0; { Io io; assert(x1e_rtc::counter(io, c) && c == 66733845 && io.cmds == 2); } { Io io; io.torn = true; assert(x1e_rtc::counter(io, c) && c - 66733845 <= 1); }
  { Io io; io.err = 4; assert(!x1e_rtc::counter(io, c)); } { Io io; io.never = true; assert(!x1e_rtc::counter(io, c)); } { Io io; io.slot = 300; assert(!x1e_rtc::counter(io, c)); } { Io io; io.val = 0; assert(!x1e_rtc::counter(io, c)); }
  assert(x1e_rtc::unixTime(1700000000u, 98496893u) == 1798496893); assert(!x1e_rtc::unixTime(0, 1798496893u)); assert(!x1e_rtc::unixTime(1700000000u, 5)); assert(!x1e_rtc::unixTime(4000000000u, 5)); puts("clock chip: all OK"); }
