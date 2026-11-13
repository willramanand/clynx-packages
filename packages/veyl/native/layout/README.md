# Private Taffy kernel

This Rust library is a supporting layout dependency for the production C3
`ui::layout` engine. The Windows target selects `src/layout/taffy`, which packs
private ABI calls into this library. Public APIs use C3 values, slices, explicit
leases and checked layout identities; no Rust/Taffy NodeId or native pointer is
an application handle. The old element-frame layout remains active until the
remaining style/DPI/text/list integration is completed.

Taffy 0.15.0 and its compiled supporting crates/features match the pinned GPUI
checkout. `pin.json` records upstream/package identities and `Cargo.lock` locks
the complete resolution. See [dependency notices](../../third_party/layout-dependencies.md).

First dependency setup is explicit:

```powershell
./tools/bootstrap-layout.ps1
```

An already-installed x64 MSVC Rust toolchain, Windows SDK/build tools and the
project's pinned C3 compiler are required. No global installation occurs. Normal
Windows builds are offline and verify the four compiled crate archive hashes.
The helper reuses `.local/cargo-probe` as the project-local Cargo cache; output
is under `build/layout-native/release`. It copies `gpui_c3_layout.dll` alongside
the application/check executables. Application startup never fetches packages.
Static linking/release packaging and native macOS/Linux execution remain open.

The tree is call-owned. Packets/results are validated and geometry is copied out
only after the full solve succeeds. The callback context is borrowed synchronously
and never retained. A Rust unwind is caught at the ABI boundary; process abort,
allocation failure and arbitrary invalid pointers are not recoverable through it.

T87 adds a rich private packet for the layout fields consumed by pinned GPUI's
adapter: sizing/constraints/basis/aspect, wrap/alignment, signed margins/insets,
per-edge metrics, overflow gutters and grid templates/placement. C3 resolves rem/
pixel authored metrics in device space, then converts callbacks to logical units
and measured sizes back to device space with ceiling. Available space is finite
signed; known and result sizes stay nonnegative. Taffy's own rounding remains
disabled because C3 applies GPUI's absolute-edge rules after raw origin
accumulation. Full element-frame/text/list and real DPI/render integration remain.

The retained experimental frontends run against this same kernel with
`tools/check-taffy.ps1`. They are excluded from production source selection.
The old evaluation ABI is retained for those frontends. The production rich ABI
has separate exports and packet metadata; both use one solver. Neither is a
supported public ABI. See [T86 validation](../../docs/validation-history.md#validation-t86),
[T87 validation](../../docs/validation-history.md#validation-t87) and
[layout styles](../../docs/layout-style.md).
