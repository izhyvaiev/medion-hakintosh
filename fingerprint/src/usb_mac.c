// SPDX-License-Identifier: MIT
// USB access through IOKit. Method (which interface, which pipes) as in nwjq/Acer-SFA14-Hackintosh, MIT.
#include "usb_mac.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

typedef IOUSBInterfaceInterface500 **intf;
enum { VID = 0x3274, PID = 0x9003, HUB_VID = 0x05e3, HUB_PID = 0x0610, HUB_PATH = 0x120000 }; // root port 1, hub port 2

static bool number(io_registry_entry_t e, CFStringRef key, uint32_t *v) {
    CFTypeRef p = IORegistryEntryCreateCFProperty(e, key, NULL, 0);
    SInt64 n = -1;
    bool ok = p && CFGetTypeID(p) == CFNumberGetTypeID() && CFNumberGetValue(p, kCFNumberSInt64Type, &n);
    if (p) CFRelease(p);
    *v = (uint32_t)n;
    return ok;
}

// The next USB device above the reader must be the internal hub.
static bool behind_hub(io_service_t s) {
    io_registry_entry_t e = s, up;
    bool yes = false;
    IOObjectRetain(e);
    for (int i = 0; i < 16; i++) {
        uint32_t v, p;
        if (number(e, CFSTR("idVendor"), &v) && number(e, CFSTR("idProduct"), &p) && !(v == VID && p == PID)) { yes = v == HUB_VID && p == HUB_PID; break; }
        if (IORegistryEntryGetParentEntry(e, kIOServicePlane, &up)) break;
        IOObjectRelease(e); e = up;
    }
    IOObjectRelease(e);
    return yes;
}

static io_service_t find(uint32_t *where) {
    io_iterator_t it;
    io_service_t s, found = 0;
    unsigned n = 0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostInterface"), &it)) return 0;
    while ((s = IOIteratorNext(it))) {
        uint32_t v, p, i, loc;
        if (number(s, CFSTR("idVendor"), &v) && v == VID && number(s, CFSTR("idProduct"), &p) && p == PID &&
            number(s, CFSTR("bInterfaceNumber"), &i) && !i && number(s, CFSTR("locationID"), &loc) &&
            (*where ? loc == *where : (loc & 0xffffff) == HUB_PATH) && behind_hub(s)) {
            if (!n++) { found = s; if (!*where) *where = loc; continue; }
        }
        IOObjectRelease(s);
    }
    IOObjectRelease(it);
    if (n > 1) { IOObjectRelease(found); found = 0; }     // two readers: something is wrong, use neither
    return found;
}

static bool u_info(void *c, uint8_t out[8]) {
    usb_reader *u = c; intf i = u->usb;
    memset(out, 0, 8);
    IOUSBDevRequestTO q = { .bmRequestType = 0xc0, .bRequest = 7, .wValue = 13, .wLength = 8, .pData = out,
                            .noDataTimeout = 1000, .completionTimeout = 1500 };
    u->error = (*i)->ControlRequestTO(i, 0, &q);
    return !u->error && q.wLenDone == 8;
}
static bool u_out(void *c, const uint8_t *d, size_t n) {
    usb_reader *u = c; intf i = u->usb;
    u->error = (*i)->WritePipeTO(i, u->tx, (void *)(uintptr_t)d, (UInt32)n, 1000, 1500);
    return !u->error;
}
static long u_in(void *c, uint8_t *d, size_t cap, unsigned wait) {
    usb_reader *u = c; intf i = u->usb;
    UInt32 n = (UInt32)cap;
    u->error = (*i)->ReadPipeTO(i, u->rx, d, &n, wait, wait + 500);
    return u->error ? -1 : (long)n;
}
static void u_recover(void *c) { usb_reader *u = c; intf i = u->usb; (*i)->ClearPipeStallBothEnds(i, u->rx); (*i)->ClearPipeStallBothEnds(i, u->tx); }
static uint64_t u_now(void *c) { (void)c; return clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1000000; } // runs on during sleep
static void u_nap(void *c, unsigned ms) {
    usb_reader *u = c;
    for (; ms && !(u->stop && atomic_load(u->stop)); ms -= ms < 40 ? ms : 40) usleep((ms < 40 ? ms : 40) * 1000);
}
static bool u_stop(void *c) { usb_reader *u = c; return u->stop && atomic_load(u->stop); }

fp_rc usb_open(usb_reader *u, fp_io *io, uint32_t *where, atomic_bool *stop) {
    *u = (usb_reader){ .stop = stop };
    io_service_t s = find(where);
    if (!s) return FP_ABSENT;
    IOCFPlugInInterface **plug = NULL;
    SInt32 score = 0;
    u->error = IOCreatePlugInInterfaceForService(s, kIOUSBInterfaceUserClientTypeID, kIOCFPlugInInterfaceID, &plug, &score);
    IOObjectRelease(s);
    if (u->error || !plug) return FP_USB;
    intf i = NULL;
    HRESULT hr = (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOUSBInterfaceInterfaceID500), (LPVOID *)&i);
    (*plug)->Release(plug);
    if (hr || !i) return FP_USB;
    u->error = (*i)->USBInterfaceOpen(i);
    if (u->error) { (*i)->Release(i); return u->error == kIOReturnExclusiveAccess ? FP_BUSY : FP_USB; }
    u->usb = (void *)i;
    UInt8 n = 0;
    if (!(*i)->GetNumEndpoints(i, &n))
        for (unsigned k = 1; k <= n; k++) {
            UInt8 dir, num, kind, every; UInt16 size;
            if ((*i)->GetPipeProperties(i, (UInt8)k, &dir, &num, &kind, &size, &every) || kind != kUSBBulk) continue;
            if (dir == kUSBIn && num == 2) u->rx = (uint8_t)k;
            if (dir == kUSBOut && num == 1) u->tx = (uint8_t)k;
        }
    if (!u->rx || !u->tx) { usb_close(u); return FP_USB; }
    *io = (fp_io){ u, u_info, u_out, u_in, u_recover, u_now, u_nap, u_stop };
    return FP_OK;
}

void usb_close(usb_reader *u) {
    intf i = u->usb;
    if (i) { (*i)->USBInterfaceClose(i); (*i)->Release(i); }
    u->usb = NULL;
}
