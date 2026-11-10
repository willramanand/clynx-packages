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

The current packet style supports pixel/auto dimensions, flex direction/growth/
shrink, uniform padding, two gaps, equal-column grid, block/hidden display and
intrinsic or dynamically measured leaves. It intentionally disables Taffy's own
rounding. Production C3 accumulates absolute bounds; GPUI device-space authored
metric/edge snapping and the remaining style surface are still required.

The retained experimental frontends run against this same kernel with
`tools/check-taffy.ps1`. They are excluded from production source selection.
The private export names retain the evaluation prefix for now; this does not
make them a supported public ABI. See [T86 validation](../../docs/validation-t86.md).
