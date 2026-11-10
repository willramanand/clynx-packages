# T84: pinned API audit and layout dependency proof

Executed headlessly on Windows x64, 2026-11-10. This milestone follows the
accepted Windows-core-first approach: audit the pinned surface and reuse Taffy
before expanding the handwritten layout engine. It does not complete the port
or replace production layout.

## Dependency and ABI evidence

`tools/check-taffy.ps1 -Bootstrap` fetched explicit build dependencies into
`.local/cargo-probe` and compiled the isolated Rust library with rustc 1.99.1.
The initial restricted attempt could not resolve crates.io; the authorized
network bootstrap then succeeded. No global toolchain installation occurred.

Taffy 0.15.0, its seven enabled features, slotmap 1.0.7, smallvec 1.16.1 and
version_check 0.9.5 match the compiled supporting package versions from GPUI's
pinned Cargo files. The Taffy archive SHA256 is
`3c8480887e8803986d96a7173729565520d4bbb721ad6b7ad6941a22897207aa`.
Cargo's lock checks and explicit archive hash comparisons pass. Serde/macro
packages are in the resolved lock/bootstrap cache but disabled and not compiled;
their resolution is not claimed identical to upstream. Retained dependency
licenses are in `third_party`.

`tools/check-taffy.ps1` and `-Unchecked` subsequently pass offline with optimized
C3 code. The private ABI revision, packet sizes/alignments and key offsets agree.
The C3 frontend exposes values/slices; native IDs never escape. Tests cover:

- Independent expected rectangles for flex growth/gaps/padding and reversed flow.
- Two-column fractional grid tracks, gaps and row placement.
- Distinct intrinsic measured leaf sizes.
- Nested block/parent-relative bounds, noncontiguous subtree ordering and hidden
  subtrees removed from layout.
- Repeated fresh trees with exact 50.5-pixel flex shares and no automatic rounding.
- C3 rejection of self-parent trees, negative style values, undersized output,
  nonfinite viewport, invalid grid count and excessive depth, preserving output.
- Direct native rejection of undersized output, bad parent, nonfinite dimension,
  invalid display, null pointers, zero count and excessive count before access,
  preserving native output. Extra caller output capacity is untouched.

The native tree and temporary output are call-owned and freed before return;
C3 packet scratch is explicitly allocated/freed on normal and fault exits.
Rust unwinds are contained at the ABI boundary. Abort/allocation failure is not a
recoverable result. This is not a memory-safety or process-isolation claim.

## Audit and existing-build evidence

[API audit](api-audit.md) and its JSON ledger record eight pinned source blobs,
41 root reexport statements and 27 grouped selected contracts. Counts are ledger
scope, not exported API counts or completed-feature counts. Transitive wildcard
exports, full style and broader platform APIs remain unaudited. Existing C3
subsets, missing contracts and experiment-only behavior are distinguished.

`tools/check-portable.ps1` and `-Unchecked` pass sequentially using test adapters
and standard-library threading. `tools/check.ps1 -Headless` passes generated/data/
ABI checks, seven tooling tests, fake native adapters, actual DirectWrite/WIC CPU
checks, optimized checked/unchecked C3 suites and 33 intended compile-time
rejections. The final production application/check binaries are rebuilt with
compiler checks enabled. The production source selector excludes the experiment.

No windows, input injection, clipboard interoperability or GPU presentation were
used. Real IME/accessibility, broad correctness/performance, native macOS/Linux
and release qualification remain unrun.

## Result and remaining work

Proceed with a private production Taffy adapter. The proof has only a small
pixel/auto style subset and constant intrinsic leaf context. C3 measurement
callbacks with known/min/max-content constraints, full existing-style mapping,
root auto fill, GPUI device-pixel snapping, checked persistent layout IDs,
invalidation/cache, frame/list reconciliation and transactional publication remain.
Final static/shared linkage and packaging remain open. Production still runs the
existing C3 layout engine. The audit next prioritizes custom elements/views,
window dependencies, rich text/drawing, multi-window/native services and
accessibility. Kit expansion and other platform implementations remain part of
the full goal after Windows core breadth.
