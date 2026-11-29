.text
.align 2

// Fake for DevicesSecurity.jailbrokenData (Swift static var getter).
// Swift direct-result ABI, verified against the framework binary:
//   x0 = isJailbroke (Bool)
//   x1 = violations ([SecurityViolation], +1 retained, owned by caller)
//   x2 = isUnauthorizedApps (byte 0) | isFileSystemAccess (byte 1)
//
// Fast path: substitute libswiftCore's immortal empty-array singleton
// (a bit-valid, count-0 [SecurityViolation] of any element type) and never
// run the real scan, so neither the flags nor the violations list can leak
// detection data into the app's analytics.
//
// Fallback: call the original getter (keeping the array bit-valid, since
// zeroed container bits would crash the caller) and clear the detection
// bits. The caller keeps ownership of x1 either way.
.globl _spec_fake_jailbrokenData
_spec_fake_jailbrokenData:
    stp    x29, x30, [sp, #-16]!
    adrp   x16, _spec_emptyArrayStorage@PAGE
    ldr    x16, [x16, _spec_emptyArrayStorage@PAGEOFF]
    cbz    x16, 1f
    mov    x0, #0
    mov    x1, x16
    mov    x2, #0
    b      3f
1:
    adrp   x16, _spec_orig_jailbrokenData@PAGE
    ldr    x16, [x16, _spec_orig_jailbrokenData@PAGEOFF]
    cbz    x16, 2f
    blr    x16
    mov    x0, #0
    mov    x2, #0
    b      3f
2:
    // Unreachable: the hook is only installed where fishhook found the
    // symbol and captured the original. Zeroed registers for safety.
    mov    x0, #0
    mov    x1, #0
    mov    x2, #0
3:
    ldp    x29, x30, [sp], #16
    ret
