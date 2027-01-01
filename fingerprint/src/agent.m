// SPDX-License-Identifier: MIT
// Lock screen helper, runs as the logged-in user. Way of working (which process owns the password field, keys to that process
// only, clearing the field first) learned from AcerUnlock in nwjq/Acer-SFA14-Hackintosh (MIT), which credits BLEUnlock.
//   --agent   started by launchd    --setup  ask for the password in the terminal and store it    --forget  delete it
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import <Security/Security.h>
#import <os/log.h>
#import <xpc/xpc.h>
#include <libproc.h>
#include <readpassphrase.h>
#include <sys/sysctl.h>
#include "names.h"
#include "policy.h"
#include "session.h"
#include "store.h"

static int asid;
static NSDictionary *item(void) {
    return @{ (__bridge id)kSecClass : (__bridge id)kSecClassGenericPassword, (__bridge id)kSecAttrService : @FP_AGENT, (__bridge id)kSecAttrAccount : NSUserName() };
}
// The box is useless without the key of the root service.
static NSData *loadBox(void) {
    NSMutableDictionary *q = item().mutableCopy;
    LAContext *quiet = [LAContext new];
    quiet.interactionNotAllowed = YES;
    q[(__bridge id)kSecReturnData] = @YES;
    q[(__bridge id)kSecUseAuthenticationContext] = quiet;
    CFTypeRef r = NULL;
    OSStatus s = SecItemCopyMatching((__bridge CFDictionaryRef)q, &r);
    id d = CFBridgingRelease(r);
    return s == errSecSuccess && [d isKindOfClass:NSData.class] && [d length] == SEAL_BOX ? d : nil;
}
static OSStatus saveBox(const void *b, size_t n) {
    SecItemDelete((__bridge CFDictionaryRef)item());
    NSMutableDictionary *q = item().mutableCopy;
    q[(__bridge id)kSecValueData] = [NSData dataWithBytes:b length:n];
    q[(__bridge id)kSecAttrLabel] = @"Medion fingerprint unlock (encrypted)";
    return SecItemAdd((__bridge CFDictionaryRef)q, NULL);
}
static xpc_connection_t service(dispatch_queue_t q) { return xpc_connection_create_mach_service(FP_SERVICE, q, XPC_CONNECTION_MACH_SERVICE_PRIVILEGED); }

static bool canType(void) { return AXIsProcessTrusted() && CGPreflightPostEventAccess(); }
static bool lit(void) {
    CGDirectDisplayID d[8];
    uint32_t n = 0;
    if (CGGetOnlineDisplayList(8, d, &n) != kCGErrorSuccess) return false;
    for (uint32_t i = 0; i < n; i++) if (CGDisplayIsActive(d[i]) && !CGDisplayIsAsleep(d[i])) return true;
    return false;
}
// The real loginwindow: right file on the system volume. Only this process ever receives keys.
static pid_t loginWindow(void) {
    for (NSRunningApplication *p in [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.loginwindow"]) {
        char path[PROC_PIDPATHINFO_MAXSIZE] = { 0 };
        if (!p.terminated && p.processIdentifier > 1 && p.active && proc_pidpath(p.processIdentifier, path, sizeof path) > 0 &&
            !strcmp(path, "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow")) return p.processIdentifier;
    }
    return 0;
}
static bool fieldReady(pid_t p) { return p > 0 && lit() && canType() && se_console(getuid(), asid, p) == SE_LOCKED; }

static bool press(pid_t p, CGKeyCode code, CGEventFlags flags, const UniChar *text, size_t n) {
    CGEventRef down = CGEventCreateKeyboardEvent(NULL, code, true), up = CGEventCreateKeyboardEvent(NULL, code, false);
    bool ok = down && up && fieldReady(p);      // checked again before every single key
    if (ok) {
        CGEventSetFlags(down, flags); CGEventSetFlags(up, flags);
        if (n) { CGEventKeyboardSetUnicodeString(down, n, text); CGEventKeyboardSetUnicodeString(up, n, text); }
        CGEventPostToPid(p, down); CGEventPostToPid(p, up);
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
    return ok;
}
static bool typePassword(const uint8_t *pw, size_t n) {
    UniChar w[SEAL_PW];
    pid_t p = loginWindow();
    unsigned len = po_utf16(pw, (unsigned)n, w, SEAL_PW);
    bool ok = len && press(p, 0, kCGEventFlagMaskCommand, NULL, 0) && press(p, 51, 0, NULL, 0);   // select all, delete
    for (unsigned at = 0; ok && at < len; ) {
        unsigned k = len - at < 20 ? len - at : 20;
        if (k > 1 && (w[at + k - 1] & 0xfc00) == 0xd800) k--;
        ok = press(p, 49, 0, w + at, k);
        at += k;
    }
    wipe(w, sizeof w);
    return ok && press(p, 36, 0, NULL, 0);      // Return
}

@interface Helper : NSObject <NSApplicationDelegate>
@end
@implementation Helper {
    po_state state;
    bool sleeping;
    double lookUntil;           // macOS tells us about locking a moment before the session says so
    xpc_connection_t scan;
    NSTimer *timer;
    dispatch_source_t ask;
}
static double now(void) { return (double)clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1e9; }

- (void)cancel { if (scan) { xpc_connection_cancel(scan); scan = nil; } }
- (void)rest { [self cancel]; timer.fireDate = NSDate.distantFuture; }
- (void)look { lookUntil = now() + 3; timer.fireDate = NSDate.date; }
- (void)tell:(const char *)op value:(int64_t)v {
    xpc_connection_t c = service(dispatch_get_main_queue());
    xpc_connection_set_event_handler(c, ^(xpc_object_t e) { (void)e; });
    xpc_connection_resume(c);
    xpc_object_t m = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(m, "op", op);
    xpc_dictionary_set_int64(m, "state", v);
    xpc_connection_send_message_with_reply(c, m, dispatch_get_main_queue(), ^(xpc_object_t r) { (void)r; xpc_connection_cancel(c); });
}
- (void)report { [self tell:"report" value:(canType() ? 1 : 0) | (loadBox() ? 2 : 0)]; }

- (void)tick {
    double t = now();
    bool wasLocked = state.was_locked;
    po_now n = { .sleeping = sleeping, .lit = lit(), .locked = se_console(getuid(), asid, 0) == SE_LOCKED };
    if (n.locked && n.lit && !sleeping) {
        n.allowed = canType();
        n.field_ready = n.allowed && fieldReady(loginWindow());
        n.user_active = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateHIDSystemState, kCGAnyInputEventType) < PO_WINDOW;
    }
    po_step s = po_tick(&state, &n, t);
    if (wasLocked && !n.locked) [self tell:"unlocked" value:0];     // five new tries, the service checks it itself
    if (s == PO_REST) { if (t >= lookUntil) [self rest]; else [self cancel]; return; }
    if (s == PO_LISTEN && !scan) [self listen];
}

- (void)listen {
    NSData *box = loadBox();
    if (!box) { po_finish(&state, PO_STOP, now()); return; }
    xpc_connection_t c = service(dispatch_get_main_queue());
    scan = c;
    __weak Helper *me = self;
    xpc_connection_set_event_handler(c, ^(xpc_object_t e) { (void)e; });       // errors also arrive in the reply below
    xpc_connection_resume(c);
    xpc_object_t m = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(m, "op", "unlock");
    xpc_dictionary_set_data(m, "box", box.bytes, box.length);
    xpc_connection_send_message_with_reply(c, m, dispatch_get_main_queue(), ^(xpc_object_t r) { [me finished:r from:c]; });
}
- (void)finished:(xpc_object_t)r from:(xpc_connection_t)c {
    if (scan != c) return;                      // cancelled in the meantime, the answer no longer counts
    [self cancel];
    po_result what = PO_ERROR;
    if (xpc_get_type(r) == XPC_TYPE_DICTIONARY) {
        int64_t v = xpc_dictionary_get_int64(r, "result");
        size_t n = 0;
        const void *pw = xpc_dictionary_get_data(r, "password", &n);
        if (v == FP_OK && pw && n && n <= SEAL_PW) {
            what = PO_MATCH;
            if (sleeping || !typePassword(pw, n)) os_log_error(OS_LOG_DEFAULT, "MedionUnlock: matched, but the password field was not ready");
        } else if (v == FP_TIMEOUT) what = PO_TIMEOUT;
        else if (v == FP_NOMATCH) what = PO_NOMATCH;
        else if (v == FP_ABSENT) what = PO_ABSENT;
        else if (v == FP_MISSING || v == R_OFF || v == R_PAUSED || v == R_BADBOX) what = PO_STOP;
    }
    po_finish(&state, what, now());
}

- (void)asleep:(NSNotification *)n { (void)n; sleeping = true; [self rest]; }
- (void)awake:(NSNotification *)n { (void)n; sleeping = false; state.was_lit = false; [self look]; }
- (void)changed:(NSNotification *)n {
    if ([n.name isEqual:@"com.apple.screenIsUnlocked"]) sleeping = false;     // in case macOS forgot to tell us about waking
    if (!sleeping) [self look];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    (void)n;
    NSNotificationCenter *w = NSWorkspace.sharedWorkspace.notificationCenter;
    for (NSString *k in @[ NSWorkspaceWillSleepNotification, NSWorkspaceScreensDidSleepNotification, NSWorkspaceSessionDidResignActiveNotification ])
        [w addObserver:self selector:@selector(asleep:) name:k object:nil];
    for (NSString *k in @[ NSWorkspaceDidWakeNotification, NSWorkspaceScreensDidWakeNotification, NSWorkspaceSessionDidBecomeActiveNotification ])
        [w addObserver:self selector:@selector(awake:) name:k object:nil];
    for (NSString *k in @[ @"com.apple.screenIsLocked", @"com.apple.screenIsUnlocked" ])
        [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:k object:nil
                                                suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    __weak Helper *me = self;
    timer = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:YES block:^(NSTimer *t) { (void)t; [me tick]; }];
    timer.tolerance = 0.06;
    signal(SIGUSR1, SIG_IGN);                   // sent by fingerprint.sh: ask macOS for the permission
    ask = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGUSR1, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(ask, ^{
        if (!AXIsProcessTrusted()) AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef) @{ (__bridge id)kAXTrustedCheckOptionPrompt : @YES });
        if (!CGPreflightPostEventAccess()) CGRequestPostEventAccess();
        [me report];
    });
    dispatch_resume(ask);
    if (se_console(getuid(), asid, 0) == SE_DESKTOP) [self tell:"unlocked" value:0];
    [self report];
    [self look];
}
@end

static int setup(void) {
    char a[SEAL_PW + 2], b[SEAL_PW + 2];
    uint16_t w[SEAL_PW];
    int rc = 1;
    if (!readpassphrase("Your macOS login password (not shown): ", a, sizeof a, RPP_ECHO_OFF | RPP_REQUIRE_TTY)) return 1;
    if (!readpassphrase("Once more: ", b, sizeof b, RPP_ECHO_OFF | RPP_REQUIRE_TTY)) { wipe(a, sizeof a); return 1; }
    size_t n = strlen(a);
    bool same = n == strlen(b) && !memcmp(a, b, n);
    wipe(b, sizeof b);
    if (!same || !n || n > SEAL_PW || !po_utf16((uint8_t *)a, (unsigned)n, w, SEAL_PW)) fprintf(stderr, same ? "This password cannot be used.\n" : "The two entries differ.\n");
    else {
        xpc_connection_t c = service(dispatch_get_global_queue(0, 0));
        xpc_connection_set_event_handler(c, ^(xpc_object_t e) { (void)e; });
        xpc_connection_resume(c);
        xpc_object_t m = xpc_dictionary_create(NULL, NULL, 0);
        xpc_dictionary_set_string(m, "op", "seal");
        xpc_dictionary_set_data(m, "password", a, n);
        xpc_object_t r = xpc_connection_send_message_with_reply_sync(c, m);
        int64_t v = xpc_get_type(r) == XPC_TYPE_DICTIONARY ? xpc_dictionary_get_int64(r, "result") : -1;
        size_t k = 0;
        const void *box = v == FP_OK ? xpc_dictionary_get_data(r, "box", &k) : NULL;
        if (v == R_BADPASSWORD) fprintf(stderr, "macOS says: wrong password.\n");
        else if (!box || k != SEAL_BOX) fprintf(stderr, "The root service did not answer as expected (%lld).\n", (long long)v);
        else {
            OSStatus s = saveBox(box, k);
            if (s == errSecSuccess && loadBox()) { printf("Stored, encrypted, in your login keychain.\n"); rc = 0; }
            else fprintf(stderr, "The keychain refused (%d).\n", (int)s);
        }
        xpc_connection_cancel(c);
    }
    wipe(a, sizeof a); wipe(w, sizeof w);
    return rc;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (getuid() < 501 || geteuid() != getuid()) return 64;
        asid = se_my_asid();
        NSString *mode = argc == 2 ? @(argv[1]) : @"";
        if ([mode isEqual:@"--setup"]) return setup();
        if ([mode isEqual:@"--forget"]) { OSStatus s = SecItemDelete((__bridge CFDictionaryRef)item()); return s == errSecSuccess || s == errSecItemNotFound ? 0 : 1; }
        if (![mode isEqual:@"--agent"] || asid <= 0) return 64;
        SecKeychainSetUserInteractionAllowed(false);    // never a keychain question on the lock screen
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Helper *h = [Helper new];
        app.delegate = h;
        [app run];
    }
    return 0;
}
