# Taffy bridge evaluation

This is an isolated, executed layout dependency proof. Production builds do not
select these sources and still use the existing C3 layout engine. It is not a
second GPUI implementation or a completed layout port.

```powershell
./tools/check-taffy.ps1 -Bootstrap # first setup: fetch locked build dependencies
./tools/check-taffy.ps1            # subsequent builds/checks are offline
./tools/check-taffy.ps1 -Unchecked
```

Requires the existing local C3 compiler, an already-installed x64 MSVC Rust
toolchain and Windows SDK/build tools. No global installation occurs. Cargo's
cache is under `.local/cargo-probe`; the Rust DLL, import library and C3 executable
are under `build/taffy-probe/release`. The script restores its environment changes.
The proof currently builds on Windows x64 only. Its platform-independent packets
do not establish macOS/Linux execution or packaging support.

`pin.json` records the exact layout version, package checksum, enabled features
and compiled supporting crate versions from GPUI's pinned Cargo files.
`Cargo.lock` fixes the complete resolved graph. Cargo verifies downloads against
that lock; the check script also hashes the four compiled crate archives against
`pin.json`. Serde and its macro dependencies occur in Cargo's resolution and
bootstrap cache but are disabled and not compiled. Their resolved versions are
not claimed equal to the upstream lock. `rust-version` is the bridge's minimum
for `offset_of!`; execution used rustc 1.99.1, not a minimum-toolchain qualification.

The C3 frontend accepts typed display/direction values, optional-dimension values
and node/output slices. Each child references an earlier parent index; root is
index zero with `uint::max` as its parent. One call creates and frees a native
tree; no Taffy node IDs, persistent native pointers or Rust values escape.
Scratch packets live in an explicitly freed C3 heap allocation. Output is written
only when the whole computation succeeds. Caller slices must remain valid during
the call. These conventions are not a memory-safety guarantee.

The private C ABI uses fixed-layout integer/float packets. Both sides validate
counts, finite dimensions, enum ranges and topology. The tree is limited to 4096
nodes, depth 256 and 64 equal grid columns. A Rust unwind is caught before the
ABI boundary; process abort/allocation failure is not recoverable through it.

The intentionally small style subset supports flex direction/growth/shrink,
pixel or auto dimensions, gaps, uniform padding, equal fractional grid columns,
block/hidden display and constant intrinsic leaf dimensions. Bounds are
parent-relative and unrounded. T85 adds `probe::measured::layout{ContextType}`
with a borrowed typed context and fallible C3 callback using shared
`ui::layout` values. Definite/min/max-content constraints and known dimensions
reach the callback. Original C3 faults and invalid results reject the whole
output and suppress later callbacks; callback side effects on the caller context
are not rolled back. No callback or context pointer is retained after the call.
The complete GPUI style conversion, root auto fill, device-pixel
snapping, incremental IDs/cache, list reconciliation and production ownership/
rollback integration are still required. See [the audit](../../docs/api-audit.md).

Dependency decision: proceed with a private Taffy adapter for production layout
and preserve the public C3 contracts. Keep the existing layout path working while
the adapter gains style and measured-leaf parity; switch production only with
executed geometry/ownership evidence. The proof's DLL linkage is an evaluation
choice; final packaging and static-versus-shared linking remain open.

Taffy is MIT, copyright Visly Inc. and Taffy Authors. See
[license](../../third_party/taffy/LICENSE.txt) and
[dependency notices](../../third_party/layout-dependencies.md). The bridge is
original code; its Taffy measurement entry pattern follows the pinned GPUI
`crates/gpui/src/taffy.rs` documented in the audit.
