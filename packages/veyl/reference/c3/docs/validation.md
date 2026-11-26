# First vertical slice — 2026-11-09

Historical T1–T3 checkpoint. The current renderer migration and checks are in
[T4 validation](validation-history.md#validation-t4); the bridge limitations below describe the
initial checkpoint.

Executed on Windows x64 with local C3 0.8.5_1
(`d1b1e4451716a34e9c5eb46b78999ff92e71c3a1`) and wgpu-native v29.0.1.1.
Release archive SHA256 identities are in `dependencies.json`.

`./tools/check.ps1` passes:

- Native C bootstrap compiled with MSVC `/W4 /WX`.
- Optimized C3 build with compiler safety checks enabled.
- Independent clone lifetime; copied-lease retirement/double-release rejection;
  explicit transfer; weak upgrade/expiry; object and lease slot reuse;
  fault-exit and scoped cleanup; wrong-registry and copied-registry rejection;
  lease exhaustion and failed-adoption rollback; rectangular hit bounds.
- A negative compilation fixture rejects copying a disposable payload through
  the generic state read API, with the intended constraint diagnostic.
- Actual native surface/device/pipeline creation and three presented GPU frames,
  zero reported GPU errors, exit 0.
- Ownership/scene checks repeated with compiler safety checks disabled. Their
  checks use normal branches, so they are not removed with assertions.
- Final executable rebuilt with safety checks enabled.

Computer-use review of the native window observed readable bitmap labels,
increment 0→1, reset 1→0, maximized rendering with resized layout/surface, and
Escape removing the window. No remaining gpui-c3 process was found afterward.
An initial hidden launch was stopped before review; it is not normal-close evidence.

The smoke loop has a ten-second monotonic deadline if three frames cannot be
presented. GPU initialization/polling inside a driver can still block; this is
not a watchdog or hostile-driver containment claim.

This is bootstrap evidence only. The native renderer still uses a private C
descriptor bridge. No raw-binding completeness, GPUI/Kit compatibility, Unicode
shaping, editing, IME, keyboard focus, accessibility, DPI quality, macOS/Linux
support, memory-safety guarantee or performance target is established. The
registry must remain alive/address-stable/on its owning UI thread. These are
preconditions, not compiler-enforced lifetime rules.
