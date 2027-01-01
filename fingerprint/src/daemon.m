// SPDX-License-Identifier: MIT
// Root service for the lock screen helper. It alone holds the key of the password box and asks the chip itself.
// The password leaves it only after a real match, for a locked screen, to our own helper.
#import <Foundation/Foundation.h>
#import <OpenDirectory/OpenDirectory.h>
#import <xpc/xpc.h>
#include <libproc.h>
#include <pwd.h>
#include <time.h>
#include <unistd.h>
#include "names.h"
#include "session.h"
#include "store.h"
#include <stdatomic.h>

fp_rc fp_match_user(uid_t uid, unsigned wait_ms, unsigned tries, atomic_bool *cancel, fp_progress say, unsigned *wrong);

@interface Caller : NSObject { @public atomic_bool cancel; uid_t uid; int asid; } @end
@implementation Caller @end

static dispatch_queue_t work;
static Caller *running;             // only touched under @synchronized(work)

static bool key(uint8_t k[SEAL_KEY]) { return st_read("key", k, SEAL_KEY) == SEAL_KEY; }

static bool password_ok(uid_t uid, const char *pw) {
    struct passwd *u = getpwuid(uid);
    if (!u) return false;
    CFStringRef name = CFStringCreateWithCString(NULL, u->pw_name, kCFStringEncodingUTF8), p = CFStringCreateWithCString(NULL, pw, kCFStringEncodingUTF8);
    ODNodeRef node = ODNodeCreateWithNodeType(NULL, kODSessionDefault, kODNodeTypeLocalNodes, NULL);
    ODRecordRef rec = node && name ? ODNodeCopyRecord(node, kODRecordTypeUsers, name, NULL, NULL) : NULL;
    bool ok = rec && p && ODRecordVerifyPassword(rec, p, NULL);
    if (rec) CFRelease(rec);
    if (node) CFRelease(node);
    if (name) CFRelease(name);
    if (p) CFRelease(p);
    return ok;
}

static int64_t unlock(Caller *c, xpc_object_t m, xpc_object_t reply) {
    uint8_t k[SEAL_KEY], pw[SEAL_PW + 1], box[SEAL_BOX];
    size_t n = 0, len = 0;
    unsigned wrong = 0;
    char none;
    const void *d = xpc_dictionary_get_data(m, "box", &n);
    if (st_read("off-unlock", &none, 1) != -1) return R_OFF;
    if (se_console(c->uid, c->asid, 0) != SE_LOCKED) return R_NOTLOCKED;
    if (!st_may_try("unlock", (uint64_t)time(NULL), 0)) return R_PAUSED;
    if (!d || n != sizeof box || !key(k)) return R_BADBOX;
    memcpy(box, d, n);
    // Is the box good at all? Otherwise the reader would be opened for nothing.
    bool good = seal_open(k, c->uid, box, n, pw, &len);
    wipe(pw, sizeof pw);
    if (!good) { wipe(k, sizeof k); return R_BADBOX; }
    fp_rc rc = fp_match_user(c->uid, 7000, 1, &c->cancel, NULL, &wrong);
    st_wrong("unlock", (uint64_t)time(NULL), wrong);
    if (rc == FP_NOMATCH) st_event("lock screen: wrong finger");
    if (rc == FP_OK) {
        // Everything once more: the screen must still be locked, the switch still on, the helper still waiting
        if (atomic_load(&c->cancel)) rc = FP_CANCELLED;
        else if (se_console(c->uid, c->asid, 0) != SE_LOCKED || st_read("off-unlock", &none, 1) != -1) rc = FP_REFUSED;
        else if (seal_open(k, c->uid, box, n, pw, &len)) { xpc_dictionary_set_data(reply, "password", pw, len); st_event("lock screen: matched"); }
        else rc = FP_REFUSED;
    }
    wipe(pw, sizeof pw); wipe(k, sizeof k);
    return rc;
}

static int64_t seal(Caller *c, xpc_object_t m, xpc_object_t reply) {
    uint8_t k[SEAL_KEY], box[SEAL_BOX];
    char pw[SEAL_PW + 1];
    size_t n = 0;
    const void *d = xpc_dictionary_get_data(m, "password", &n);
    if (se_console(c->uid, 0, 0) != SE_DESKTOP) return R_NOTLOCKED;
    if (!d || !n || n > SEAL_PW || memchr(d, 0, n)) return R_BADPASSWORD;
    memcpy(pw, d, n); pw[n] = 0;
    int64_t r = R_BADPASSWORD;
    if (password_ok(c->uid, pw)) {
        r = key(k) && seal_close(k, c->uid, (uint8_t *)pw, n, box) ? FP_OK : R_BADBOX;
        if (r == FP_OK) { xpc_dictionary_set_data(reply, "box", box, sizeof box); st_good("unlock"); }
    }
    wipe(pw, sizeof pw); wipe(k, sizeof k);
    return r;
}

static void answer(xpc_connection_t to, xpc_object_t m, int64_t (^make)(xpc_object_t reply)) {
    xpc_object_t r = xpc_dictionary_create_reply(m);
    if (!r) return;
    xpc_dictionary_set_int64(r, "result", make(r));
    xpc_connection_send_message(to, r);
}

static void message(Caller *c, xpc_connection_t from, xpc_object_t m) {
    const char *op = xpc_dictionary_get_string(m, "op");
    if (!op) return;
    if (!strcmp(op, "unlock")) {
        dispatch_async(work, ^{
            @synchronized(work) { running = c; }
            answer(from, m, ^(xpc_object_t r) { return atomic_load(&c->cancel) ? (int64_t)FP_CANCELLED : unlock(c, m, r); });
            @synchronized(work) { running = nil; }
        });
    } else if (!strcmp(op, "seal")) answer(from, m, ^(xpc_object_t r) { return seal(c, m, r); });
    else if (!strcmp(op, "unlocked")) answer(from, m, ^(xpc_object_t r) {
        (void)r;            // checked here, the helper's word is not enough to get five new tries
        if (se_console(c->uid, c->asid, 0) != SE_DESKTOP) return (int64_t)FP_REFUSED;
        st_good("unlock");
        return (int64_t)FP_OK; });
    else if (!strcmp(op, "report")) answer(from, m, ^(xpc_object_t r) {
        (void)r;
        char b[64];
        int64_t v = xpc_dictionary_get_int64(m, "state");
        int n = snprintf(b, sizeof b, "keys=%d box=%d\n", (int)(v & 1), (int)(v >> 1 & 1));
        return (int64_t)(st_write("helper", b, (size_t)n) ? FP_OK : FP_REFUSED); });
}

int run_daemon(atomic_bool *stop) {
    @autoreleasepool {
        char hash[42] = { 0 }, need[80];
        (void)stop;
        if (st_read("client", hash, 41) < 40) return 1;
        hash[40] = 0;
        if (strspn(hash, "0123456789abcdef") != 40) return 1;
        snprintf(need, sizeof need, "cdhash H\"%s\"", hash);
        work = dispatch_queue_create("reader", DISPATCH_QUEUE_SERIAL);
        signal(SIGTERM, SIG_IGN);
        dispatch_source_t term = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
        dispatch_source_set_event_handler(term, ^{   // put the reader to rest before leaving
            @synchronized(work) { if (running) atomic_store(&running->cancel, true); }
            dispatch_async(work, ^{ _exit(0); });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_global_queue(0, 0), ^{ _exit(0); });
        });
        dispatch_resume(term);
        xpc_connection_t listen = xpc_connection_create_mach_service(FP_SERVICE, dispatch_get_main_queue(), XPC_CONNECTION_MACH_SERVICE_LISTENER);
        NSString *rule = @(need);
        xpc_connection_set_event_handler(listen, ^(xpc_object_t o) {
            if (xpc_get_type(o) != XPC_TYPE_CONNECTION) { if (xpc_get_type(o) == XPC_TYPE_ERROR) _exit(1); return; }
            xpc_connection_t peer = (xpc_connection_t)o;
            char path[PROC_PIDPATHINFO_MAXSIZE] = { 0 };
            Caller *c = [Caller new];
            c->uid = xpc_connection_get_euid(peer); c->asid = (int)xpc_connection_get_asid(peer);
            // macOS checks the code signature of every message against the exact hash of our helper. The path is a second look.
            bool ok = c->uid >= 501 && c->asid > 0 && proc_pidpath(xpc_connection_get_pid(peer), path, sizeof path) > 0 && !strcmp(path, FP_APP) &&
                      !xpc_connection_set_peer_code_signing_requirement(peer, rule.UTF8String);
            xpc_connection_set_event_handler(peer, ^(xpc_object_t m) {
                if (ok && xpc_get_type(m) == XPC_TYPE_DICTIONARY) message(c, peer, m);
                else if (xpc_get_type(m) == XPC_TYPE_ERROR) atomic_store(&c->cancel, true);     // helper gone, screen dark, unlocked by hand
            });
            xpc_connection_resume(peer);
            if (!ok) xpc_connection_cancel(peer);
        });
        xpc_connection_resume(listen);
        dispatch_main();
    }
}
