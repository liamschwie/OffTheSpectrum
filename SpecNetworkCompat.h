//
// SpecNetworkCompat.h
// Neutralizes the client-side VPN / jailbreak / runtime-tamper self-checks in
// the Spectrum TV app (com.timewarnercable.simulcast 9.78, build 307725513).
//
// The checks live in the Swift framework AppleSecurityUtilities.DevicesSecurity.
// The app's main executable imports four aggregate getters; the individual
// Bool getters and struct field reads are also covered for future-proofing.
//
// ABI (verified by disassembly of the framework, arm64):
//   isConnectedToVPN        -> x0: Bool
//   proxyCheck              -> x0: Bool (isProxyDetected), x1: [String:String] report
//   jailbrokenData          -> x0: Bool, x1: [SecurityViolation] violations,
//                             x2: Bool byte0 (isUnauthorizedApps), Bool byte1 (isFileSystemAccess)
//   runtimeCompromiseCheck  -> x0: Bool (isCompromised), x1: [String:String] report
//
// Toggles: edit, then rebuild with ./build.sh
//

#ifndef SPEC_NETWORK_COMPAT_H
#define SPEC_NETWORK_COMPAT_H

// 1 = force "no VPN detected" (isConnectedToVPN, proxyCheck.isProxyDetected)
#define SPEC_DISABLE_VPN_CHECKS 1

// 1 = strip tap/tun/ppp/utun/ipsec from CFNetworkCopySystemProxySettings' __SCOPED__
//     dict so the framework's own scan and report content also look clean
#define SPEC_FILTER_PROXY_SETTINGS 1

// 1 = force "not jailbroken" in jailbrokenData (bools zeroed, violations array preserved)
#define SPEC_DISABLE_JAILBREAK_CHECKS 1

// 1 = force "not compromised" (runtimeCompromiseCheck, Frida/debugger/thread/hook probes)
#define SPEC_DISABLE_RUNTIME_CHECKS 1

// Mangled Swift symbols (fishhook compares without the implicit leading '_',
// so these intentionally start with '$s', not '_$s').
#define SPEC_SYM_ISCONNECTEDTOVPN "$s22AppleSecurityUtilities07DevicesB0V16isConnectedToVPNSbvgZ"
#define SPEC_SYM_PROXYCHECK "$s22AppleSecurityUtilities07DevicesB0V10proxyCheckAC05ProxyF6ResultVvgZ"
#define SPEC_SYM_ISPROXYDETECTED "$s22AppleSecurityUtilities07DevicesB0V16ProxyCheckResultV02isE8DetectedSbvg"
#define SPEC_SYM_JAILBROKENDATA "$s22AppleSecurityUtilities07DevicesB0V14jailbrokenDataSb11isJailbroke_SayAC0B9ViolationOG10violationsSb0G16UnauthorizedAppsSb0G16FileSystemAccesstvgZ"
#define SPEC_SYM_RUNTIMECHECK "$s22AppleSecurityUtilities07DevicesB0V22runtimeCompromiseCheckAC07RuntimeG6ResultVvgZ"
#define SPEC_SYM_ISCOMPROMISED "$s22AppleSecurityUtilities07DevicesB0V18RuntimeCheckResultV13isCompromisedSbvg"
#define SPEC_SYM_ISFRIDAPORT "$s22AppleSecurityUtilities07DevicesB0V15isFridaPortOpenSbvgZ"
#define SPEC_SYM_ISDEBUGGER "$s22AppleSecurityUtilities07DevicesB0V18isDebuggerAttachedSbvgZ"
#define SPEC_SYM_HASSUSPTHREADS "$s22AppleSecurityUtilities07DevicesB0V20hasSuspiciousThreadsSbvgZ"
#define SPEC_SYM_ISHOOKING "$s22AppleSecurityUtilities07DevicesB0V25isFunctionHookingDetectedSbvgZ"
#define SPEC_SYM_ISSUSPLIB "$s22AppleSecurityUtilities07DevicesB0V27isSuspiciousLibraryLoadedSbvgZ"

#include <stdint.h>

// Mirror of the Swift direct-result shape {Bool, [String:String]}.
// 16 bytes -> AAPCS64 returns it in x0/x1, matching swiftcc.
struct SpecCheckResult {
    uint64_t detected;   // x0: low byte is the Bool
    uint64_t container;  // x1: report dictionary (kept from the original call)
};

struct SpecCheckResult spec_fake_proxyCheck(void);
struct SpecCheckResult spec_fake_runtimeCheck(void);
uint64_t spec_fake_boolFalse(void);

// Implemented in SpecFakeJailbreak.s (Swift tuple ABI: x0/x1/x2).
void spec_fake_jailbrokenData(void);

// Filled in by fishhook; read by SpecFakeJailbreak.s.
extern void *spec_orig_jailbrokenData;
// libswiftCore's empty-array singleton (dlsym); read by SpecFakeJailbreak.s.
extern void *spec_emptyArrayStorage;

#endif // SPEC_NETWORK_COMPAT_H
