//
// SpecNetworkCompat.m
// Neutralizes the Spectrum TV app's client-side security self-checks
// (com.timewarnercable.simulcast 9.78 / build 307725513).
//
// How it works
// ------------
// The checks live in the Swift framework AppleSecurityUtilities (struct
// DevicesSecurity). The main executable imports four aggregate getters:
//
//   DevicesSecurity.isConnectedToVPN -> Bool
//   DevicesSecurity.proxyCheck       -> ProxyCheckResult
//   DevicesSecurity.jailbrokenData   -> (isJailbroke: Bool, violations: [SecurityViolation],
//                                        isUnauthorizedApps: Bool, isFileSystemAccess: Bool)
//   DevicesSecurity.runtimeCompromiseCheck -> RuntimeCheckResult
//
// This dylib rebinds those symbols (plus the individual Bool getters and
// CFNetworkCopySystemProxySettings) in every image inside the app bundle,
// using fishhook. Fakes call the original implementation where a Swift
// container (dictionary / array) must stay bit-valid, then clear the
// detection bits. No Substrate/Substitute dependency: it works in a plain
// sideloaded (non-jailbroken) install once the dylib is injected and the
// bundle is re-signed.
//
// Scope: client-side self-checks only. Server-side IP/market decisions
// (inUS, inMarket, behindOwnModem, ILP-1041/ILP-1071/ILC-1012) are untouched.
//

#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <stdint.h>
#import <stddef.h>
#import <string.h>
#import <ctype.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <os/lock.h>
#import "fishhook.h"
#import "SpecNetworkCompat.h"

#define SPEC_LOG(fmt, ...) NSLog(@"[OffTheSpectrum] " fmt, ##__VA_ARGS__)

// Declared manually to avoid header ambiguity.
extern CFDictionaryRef CFNetworkCopySystemProxySettings(void);

// ---------------------------------------------------------------------------
// Originals captured by fishhook
// ---------------------------------------------------------------------------

static struct SpecCheckResult (*spec_orig_proxyCheck)(void);
static struct SpecCheckResult (*spec_orig_runtimeCheck)(void);
static CFDictionaryRef (*spec_orig_copySystemProxySettings)(void);
void *spec_orig_jailbrokenData = NULL;  // consumed by SpecFakeJailbreak.s

// Swift runtime singletons (libswiftCore), resolved via dlsym at load.
// Both are type-agnostic, immortal objects with a count of 0, so they are
// bit-valid substitutes for empty Swift Array / Dictionary values of any
// element type. Reading them (count, isEmpty, subscript, iteration) is safe.
void *spec_emptyArrayStorage = NULL;          // _swiftEmptyArrayStorage
static void *spec_emptyDictionarySingleton;   // _swiftEmptyDictionarySingleton

static void *spec_emptyDict(void) {
    if (!spec_emptyDictionarySingleton) {
        // Lazy re-resolve in case libswiftCore wasn't mapped yet at ctor time.
        spec_emptyDictionarySingleton = dlsym(RTLD_DEFAULT, "_swiftEmptyDictionarySingleton");
    }
    return spec_emptyDictionarySingleton;
}

// Diagnostic-only slots for the plain Bool hooks (fakes never call through).
static void *spec_diag_isConnectedToVPN;
static void *spec_diag_isProxyDetected;
static void *spec_diag_isCompromised;
static void *spec_diag_isFridaPortOpen;
static void *spec_diag_isDebuggerAttached;
static void *spec_diag_hasSuspiciousThreads;
static void *spec_diag_isFunctionHookingDetected;
static void *spec_diag_isSuspiciousLibraryLoaded;

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

__attribute__((noinline))
uint64_t spec_fake_boolFalse(void) {
    return 0;  // x0 = 0 -> Swift Bool false
}

__attribute__((noinline))
struct SpecCheckResult spec_fake_proxyCheck(void) {
    // Fast path: fabricate {isProxyDetected: false, report: [:]} without ever
    // running the scan, so no detection data leaks into the app's analytics.
    void *emptyDict = spec_emptyDict();
    if (emptyDict) {
        struct SpecCheckResult clean = { 0, (uint64_t)(uintptr_t)emptyDict };
        return clean;
    }
    if (!spec_orig_proxyCheck) {
        struct SpecCheckResult zero = { 0, 0 };
        return zero;  // unreachable: hook only installed once orig is captured
    }
    // Fallback: keep the report dictionary (x1) bit-valid, drop the flag.
    struct SpecCheckResult r = spec_orig_proxyCheck();
    r.detected = 0;
    return r;
}

__attribute__((noinline))
struct SpecCheckResult spec_fake_runtimeCheck(void) {
    void *emptyDict = spec_emptyDict();
    if (emptyDict) {
        struct SpecCheckResult clean = { 0, (uint64_t)(uintptr_t)emptyDict };
        return clean;
    }
    if (!spec_orig_runtimeCheck) {
        struct SpecCheckResult zero = { 0, 0 };
        return zero;
    }
    struct SpecCheckResult r = spec_orig_runtimeCheck();
    r.detected = 0;
    return r;
}

// ---------------------------------------------------------------------------
// CFNetworkCopySystemProxySettings filter
//
// DevicesSecurity.isConnectedToVPN / proxyCheck call this API and flag
// interface names under "__SCOPED__" that start with tap/tun/ppp/utun/ipsec.
// We return a copy with those entries removed so the scan (and the report
// dictionary it builds) look clean end-to-end.
// ---------------------------------------------------------------------------

static const char *kSpecVPNPrefixes[] = { "tap", "tun", "ppp", "utun", "ipsec", NULL };

static BOOL spec_ifaceIsVPN(CFStringRef iface) {
    if (!iface || CFGetTypeID(iface) != CFStringGetTypeID()) return NO;
    char buf[64];
    if (!CFStringGetCString(iface, buf, sizeof(buf), kCFStringEncodingUTF8)) return NO;
    for (const char **p = kSpecVPNPrefixes; *p != NULL; p++) {
        size_t len = strlen(*p);
        if (strlen(buf) < len) continue;
        BOOL match = YES;
        for (size_t i = 0; i < len; i++) {
            if (tolower((unsigned char)buf[i]) != (*p)[i]) { match = NO; break; }
        }
        if (match) return YES;
    }
    return NO;
}

#ifdef SPEC_TEST_EXPORTS
#define SPEC_FILTER_LINKAGE __attribute__((visibility("default")))
#else
#define SPEC_FILTER_LINKAGE static
#endif

SPEC_FILTER_LINKAGE __attribute__((noinline))
CFMutableDictionaryRef spec_filteredProxySettings(CFDictionaryRef orig) {
    CFMutableDictionaryRef out = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, orig);
    if (!out) return NULL;

    CFTypeRef scopedValue = CFDictionaryGetValue(out, CFSTR("__SCOPED__"));
    if (scopedValue && CFGetTypeID(scopedValue) == CFDictionaryGetTypeID()) {
        CFDictionaryRef scoped = (CFDictionaryRef)scopedValue;
        CFIndex cnt = CFDictionaryGetCount(scoped);
        if (cnt > 0) {
            const void **keys = (const void **)malloc((size_t)cnt * sizeof(void *));
            if (keys) {
                CFDictionaryGetKeysAndValues(scoped, keys, NULL);
                CFMutableDictionaryRef scopedMutable = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, scoped);
                if (scopedMutable) {
                    CFIndex removed = 0;
                    for (CFIndex i = 0; i < cnt; i++) {
                        if (spec_ifaceIsVPN((CFStringRef)keys[i])) {
                            CFDictionaryRemoveValue(scopedMutable, keys[i]);
                            removed++;
                        }
                    }
                    CFDictionarySetValue(out, CFSTR("__SCOPED__"), scopedMutable);
                    CFRelease(scopedMutable);
                    if (removed > 0) {
                        SPEC_LOG(@"stripped %ld VPN-looking interface(s) from proxy settings", (long)removed);
                    }
                }
                free(keys);
            }
        }
    }
    return out;  // caller owns
}

__attribute__((noinline))
static CFDictionaryRef spec_fake_copySystemProxySettings(void) {
    CFDictionaryRef orig = spec_orig_copySystemProxySettings ? spec_orig_copySystemProxySettings() : NULL;
    if (!orig) return NULL;
    CFMutableDictionaryRef out = spec_filteredProxySettings(orig);
    CFRelease(orig);
    return out;
}

// ---------------------------------------------------------------------------
// Hook table
// ---------------------------------------------------------------------------

struct SpecHookEntry {
    const char *symbol;
    void *replacement;
    void **slot;      // diagnostic snapshot + (for passthrough fakes) the original
    const char *label;
};

static struct SpecHookEntry spec_hooks[] = {
#if SPEC_DISABLE_VPN_CHECKS
    { SPEC_SYM_ISCONNECTEDTOVPN, (void *)spec_fake_boolFalse, &spec_diag_isConnectedToVPN, "isConnectedToVPN" },
    { SPEC_SYM_PROXYCHECK, (void *)spec_fake_proxyCheck, (void **)&spec_orig_proxyCheck, "proxyCheck" },
    { SPEC_SYM_ISPROXYDETECTED, (void *)spec_fake_boolFalse, &spec_diag_isProxyDetected, "ProxyCheckResult.isProxyDetected" },
#endif
#if SPEC_FILTER_PROXY_SETTINGS
    { "CFNetworkCopySystemProxySettings", (void *)spec_fake_copySystemProxySettings, (void **)&spec_orig_copySystemProxySettings, "CFNetworkCopySystemProxySettings" },
#endif
#if SPEC_DISABLE_JAILBREAK_CHECKS
    { SPEC_SYM_JAILBROKENDATA, (void *)spec_fake_jailbrokenData, &spec_orig_jailbrokenData, "jailbrokenData" },
#endif
#if SPEC_DISABLE_RUNTIME_CHECKS
    { SPEC_SYM_RUNTIMECHECK, (void *)spec_fake_runtimeCheck, (void **)&spec_orig_runtimeCheck, "runtimeCompromiseCheck" },
    { SPEC_SYM_ISCOMPROMISED, (void *)spec_fake_boolFalse, &spec_diag_isCompromised, "RuntimeCheckResult.isCompromised" },
    { SPEC_SYM_ISFRIDAPORT, (void *)spec_fake_boolFalse, &spec_diag_isFridaPortOpen, "isFridaPortOpen" },
    { SPEC_SYM_ISDEBUGGER, (void *)spec_fake_boolFalse, &spec_diag_isDebuggerAttached, "isDebuggerAttached" },
    { SPEC_SYM_HASSUSPTHREADS, (void *)spec_fake_boolFalse, &spec_diag_hasSuspiciousThreads, "hasSuspiciousThreads" },
    { SPEC_SYM_ISHOOKING, (void *)spec_fake_boolFalse, &spec_diag_isFunctionHookingDetected, "isFunctionHookingDetected" },
    { SPEC_SYM_ISSUSPLIB, (void *)spec_fake_boolFalse, &spec_diag_isSuspiciousLibraryLoaded, "isSuspiciousLibraryLoaded" },
#endif
};

#define SPEC_HOOK_COUNT (sizeof(spec_hooks) / sizeof(spec_hooks[0]))

// ---------------------------------------------------------------------------
// Image processing
//
// Never rebind the same image twice: the second pass would capture our own
// fake as the "original" and passthrough fakes would recurse infinitely.
// ---------------------------------------------------------------------------

#define SPEC_MAX_TRACKED 256
static const void *spec_tracked[SPEC_MAX_TRACKED];
static uint32_t spec_trackedCount = 0;
static os_unfair_lock spec_trackLock = OS_UNFAIR_LOCK_INIT;

static BOOL spec_isTracked(const void *header) {
    for (uint32_t i = 0; i < spec_trackedCount; i++) {
        if (spec_tracked[i] == header) return YES;
    }
    return NO;
}

static void spec_rebindImage(const struct mach_header *header, intptr_t slide) {
    if (!header) return;
    if (header->filetype != MH_EXECUTE &&
        header->filetype != MH_DYLIB &&
        header->filetype != MH_BUNDLE) return;

    Dl_info info;
    if (dladdr(header, &info) == 0 || info.dli_fname == NULL) return;
    const char *path = info.dli_fname;

#ifndef SPEC_TEST_FORCE_ALL_IMAGES
    // Only images inside the app bundle (main executable, bundled frameworks,
    // plugin bundles). System frameworks stay untouched.
    if (strstr(path, ".app/") == NULL) return;
#endif

    Dl_info self;
    if (dladdr((void *)&spec_rebindImage, &self) != 0 && self.dli_fname != NULL &&
        strcmp(path, self.dli_fname) == 0) {
        return;  // never rebind ourselves
    }

    os_unfair_lock_lock(&spec_trackLock);
    if (spec_isTracked(header)) {
        os_unfair_lock_unlock(&spec_trackLock);
        return;
    }
    if (spec_trackedCount >= SPEC_MAX_TRACKED) {
        os_unfair_lock_unlock(&spec_trackLock);
        return;
    }
    spec_tracked[spec_trackedCount++] = header;
    os_unfair_lock_unlock(&spec_trackLock);

    struct rebinding rbs[SPEC_HOOK_COUNT];
    BOOL before[SPEC_HOOK_COUNT];
    size_t n = 0;
    for (size_t i = 0; i < SPEC_HOOK_COUNT; i++) {
        rbs[n].name = spec_hooks[i].symbol;
        rbs[n].replacement = spec_hooks[i].replacement;
        rbs[n].replaced = spec_hooks[i].slot;
        before[n] = (spec_hooks[i].slot != NULL && *spec_hooks[i].slot != NULL);
        n++;
    }

    rebind_symbols_image((void *)header, slide, rbs, n);

    // Log the symbols this image actually bound (first time only).
    NSMutableString *bound = [NSMutableString string];
    for (size_t i = 0; i < n; i++) {
        if (!before[i] && rbs[i].replaced != NULL && *rbs[i].replaced != NULL) {
            if (bound.length > 0) [bound appendString:@", "];
            [bound appendString:[NSString stringWithUTF8String:spec_hooks[i].label]];
        }
    }
    if (bound.length > 0) {
        SPEC_LOG(@"%@: hooked %@", [[NSString stringWithUTF8String:path] lastPathComponent], bound);
    }
}

static void spec_imageAdded(const struct mach_header *header, intptr_t slide) {
    spec_rebindImage(header, slide);
}

__attribute__((constructor))
static void spec_init(void) {
    // Resolving now; the fakes lazily retry if this comes up NULL.
    spec_emptyArrayStorage = dlsym(RTLD_DEFAULT, "_swiftEmptyArrayStorage");
    spec_emptyDictionarySingleton = dlsym(RTLD_DEFAULT, "_swiftEmptyDictionarySingleton");
    SPEC_LOG(@"OffTheSpectrum loaded (vpn=%d proxy-filter=%d jailbreak=%d runtime=%d swift-singletons=%@)",
             SPEC_DISABLE_VPN_CHECKS, SPEC_FILTER_PROXY_SETTINGS,
             SPEC_DISABLE_JAILBREAK_CHECKS, SPEC_DISABLE_RUNTIME_CHECKS,
             (spec_emptyArrayStorage && spec_emptyDictionarySingleton) ? @"yes" : @"no");
    // Fires immediately for every already-loaded image, then again for
    // anything dlopen'd later (the tracking list makes it idempotent).
    _dyld_register_func_for_add_image(spec_imageAdded);
    SPEC_LOG(@"rebinding pass complete");
}
