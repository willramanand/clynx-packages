# T130 configured font provider evidence

V165 adds an explicitly owned, immutable per-TextSystem FontSet provider.
Unsourced names resolve provider-first with the installed-family tail. Explicit
file/set selectors bypass it. A checked membership operation distinguishes actual
absence from failed native HRESULTs. Same-set replacement preserves the epoch;
different-set replacement stages a clone before discarding font/resolution caches.

The native probe uses original regular/bold, sparse A/B, wide and metric fonts.
It checks provider-backed 12/18 pixel style selection, alternative explicit source
priority, copied resolved selectors and installed-family lookup after confirmed
absence. A private collection shim injects a failed FindFamilyName HRESULT with
exists zero. Resolution must propagate TEXT_FAILED without admitting a face or
resolution entry; explicit file lookup still succeeds while the shim is active.

An actual line cache holds original 24-pixel AB and a two-row wrapper. Replacing
the provider produces a new 36-pixel AB while old independent owners remain usable.
Lazy epoch refresh drops old cache pins. A provider-aware sparse fallback policy
keeps its original 30-pixel AB layout and immutable source snapshot. The last old
line release expires old collection/file weak identities. A copied replacement
selector passes an ordinary Frame layout/paint/commit path. Clear retains the
provider; explicit unset releases it. Native object tracking returns to baseline.

Synthetic ownership checks cover unset/getter semantics, checked present/absent
queries, source priority, independent getter ownership, same-set no-op, membership
failure without negative caching, replacement clone-capacity and epoch-exhaustion
rollback, immutable fallback snapshots, clear and final registry cleanup.

Verification completed: focused checked DirectWrite suite, complete manifest
runtime entry and portable suite in checked and optimized unchecked builds, and
all 28 tooling tests passed.
The runtime checks include 113 text/Windows and 951 wgpu ABI facts plus 288
descriptor defaults. Optimized runtime lifetime guards remain enabled.

No shader change, project window, presentation, input injection or clipboard
mutation. Existing offscreen GPU evidence remains T129; this provider change adds
native CPU/Frame evidence and does not claim another GPU run. Registered compiler
rejections remain 55; no new owner type or rejection fixture is introduced.

Mutable add-fonts, full name reporting, physical glyph/row/paint services and wider
Window integration remain. Broad platform/language/DPI/IME/accessibility/performance
qualification is deferred. TEXT-08 stays unearned: 52/100 overall and 52/90 Windows
(58% rounded), Kit excluded, 57 partial grouped contracts and API coverage unset.
