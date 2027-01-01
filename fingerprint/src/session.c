// SPDX-License-Identifier: MIT
// Reads the screen session from the kernel's registry. The idea and the keys are from nwjq/Acer-SFA14-Hackintosh (MIT).
#include "session.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <bsm/audit.h>
#include <bsm/audit_session.h>
#include <sys/stat.h>

static bool flag(CFDictionaryRef d, CFStringRef k) {
    CFTypeRef v = CFDictionaryGetValue(d, k);
    int n = 0;
    if (v && CFGetTypeID(v) == CFBooleanGetTypeID()) return CFBooleanGetValue(v);
    return v && CFGetTypeID(v) == CFNumberGetTypeID() && CFNumberGetValue(v, kCFNumberIntType, &n) && n;
}
static bool is(CFDictionaryRef d, CFStringRef k, long long want) {
    CFTypeRef v = CFDictionaryGetValue(d, k);
    long long n = -1;
    return v && CFGetTypeID(v) == CFNumberGetTypeID() && CFNumberGetValue(v, kCFNumberLongLongType, &n) && n == want;
}
se_state se_console(uid_t uid, int asid, pid_t secure) {
    struct stat c;
    se_state st = SE_OTHER;
    if (uid < 501 || asid < 0 || secure < 0 || stat("/dev/console", &c) || c.st_uid != uid) return st;
    io_registry_entry_t root = IORegistryGetRootEntry(kIOMainPortDefault);
    if (!root) return st;
    CFTypeRef all = IORegistryEntryCreateCFProperty(root, CFSTR("IOConsoleUsers"), NULL, 0);
    IOObjectRelease(root);
    if (!all) return st;
    if (CFGetTypeID(all) == CFArrayGetTypeID())
        for (CFIndex i = 0; i < CFArrayGetCount(all); i++) {
            CFDictionaryRef d = CFArrayGetValueAtIndex(all, i);
            if (CFGetTypeID(d) != CFDictionaryGetTypeID() || !flag(d, CFSTR("kCGSSessionOnConsoleKey")) || !flag(d, CFSTR("kCGSessionLoginDoneKey")) ||
                !is(d, CFSTR("kCGSSessionUserIDKey"), uid) || (asid && !is(d, CFSTR("kCGSSessionAuditIDKey"), asid)) ||
                (secure && !is(d, CFSTR("kCGSSessionSecureInputPID"), secure))) continue;
            st = flag(d, CFSTR("CGSSessionScreenIsLocked")) ? SE_LOCKED : SE_DESKTOP;
            break;
        }
    CFRelease(all);
    return st;
}
int se_my_asid(void) { auditinfo_addr_t a = { 0 }; return getaudit_addr(&a, sizeof a) ? -1 : (int)a.ai_asid; }
