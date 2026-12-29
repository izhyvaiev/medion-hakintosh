#include "X1EClickpad.h"
#include <cstdio>
#include <vector>
struct C { uint8_t tip, confident; int32_t x, y; }; static int bad = 0;
static void t(const char *what, std::vector<C> c, uint32_t want) {   // pad 0..1130 x 0..760
    X1EClickpad k; uint32_t got = 0, n = 0; auto d = [&](uint32_t m) { got = m; n++; };
    auto z = [&] { return x1eCornerClick(c.data(), (uint32_t)c.size(), 0, 1130, 0, 760) ? 2u : 1u; };
    k.frame(0, z(), true, d); k.frame(1, z(), true, d); bool ok = got == want && n == 1;
    c = { { 1, 1, 100, 100 } }; k.frame(1, z(), true, d); ok = ok && n == 1 && got == want;      // moving while pressed keeps the button
    k.frame(0, z(), true, d); ok = ok && got == 0 && n == 2; if (!ok) { bad++; printf("WRONG %s: %u\n", what, got); } }
int main() {
    t("middle", { { 1, 1, 565, 380 } }, 1); t("middle, two contacts", { { 1, 1, 565, 380 }, { 1, 1, 600, 390 } }, 1); t("top right", { { 1, 1, 1100, 50 } }, 1); t("right, above the area", { { 1, 1, 1100, 560 } }, 1);
    t("bottom left", { { 1, 1, 100, 740 } }, 1); t("bottom right", { { 1, 1, 1000, 740 } }, 2); t("bottom right, two contacts", { { 1, 1, 1000, 740 }, { 1, 1, 960, 700 } }, 2); t("bottom right, finger resting above", { { 1, 1, 1000, 740 }, { 1, 1, 500, 300 } }, 2);
    t("bottom, both sides", { { 1, 1, 1000, 740 }, { 1, 1, 200, 740 } }, 1); t("palm in the corner", { { 1, 0, 1000, 740 }, { 1, 1, 500, 300 } }, 1); t("lifted finger in the corner", { { 0, 1, 1000, 740 }, { 1, 1, 500, 300 } }, 1); t("no contact", {}, 1);
    struct P { uint8_t tip, confident; int32_t x, y; } p = { 1, 1, 9, 9 }; if (x1eCornerClick(&p, 1, 0, 0, 0, 0)) bad++;
    printf("firm click test: %d wrong\n", bad); return bad != 0; }
