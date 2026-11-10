# T93: retained window identities and dependency invalidation

Executed on Windows x64 headlessly, 2026-11-10. Shared window records own retained
AnyView roots and independent actual CPU Tree scenes, with typed root scopes,
explicit replacement/removal and per-window entity/global dependency capture.
This is the shared lifecycle layer; native multi-window pump/renderer integration
is still pending. The existing demo retains its single-renderer loop.

Pinned reference: Zed `f0d896f2c18a543335eb155f729d36b624695591`,
`crates/gpui/src/window.rs`, blob `28752574dc8450390fb072f3abf3bbdfe1ebc7bb`,
10682 lines. Selected contracts include nonowning typed/erased handles and current
root type validation, window refresh/removal and dirty invalidator state. The C3
registry/capture design is original. Apache-2.0 attribution remains retained.

## Executed coverage

`tests/unit/windows.c3` executes:

- Independent retained root types/trees, actual native Taffy layout and committed
  CPU paint at distinct window bounds; clean frames skip rebuilding.
- Typed root read/update contexts, copied metadata, independent entity/root
  leases, type mismatch rejection, expired scopes and callback-fault cleanup.
- Root replacement preserving window identity, disposing the final old model
  once, blocking reentrant removal and rejecting the old typed handle.
- Explicit/remove-on-scope-exit/bulk removal, stale copied handles after reuse,
  real 64-window admission and source-preserving overflow, copied enumeration,
  exhausted generations/serials and App/registry teardown guards.
- Moved/foreign registry and wrong App/thread checks before lifecycle access.
- Full-identity entity/global read capture, deduplication, selective redraw on
  secondary/root model and global changes, omitted dependency retirement and
  nonowning final-model-release invalidation.
- Failed renderer and caught capture overflow preserving prior scene/dependencies
  and leaving dirty state, with capture authority retired for the next frame.
- Notify during drawing remaining dirty after successful commit; a later stable
  render clears it. Missing global fallback becomes dirty after installation and
  returns to fallback after globals are cleared.

The missing-global regression initially failed: capture occurred only after a
successful lookup. Recording the attempted read before lookup fixes later
installation invalidation. The architecture import check also exposed its old
substring assumption: it rejected portable `ui::windows`. It now checks forbidden
native module roots per import item. Existing OS/raw import exclusions remain.
Both changes are recorded in SPEC.md with the selected invariants.

Portable optimized checked/unchecked CPU suites pass. Windows
`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
fake native adapters, real DirectWrite/WIC CPU checks, optimized checked/unchecked
suites and the existing 42 intended compile-time rejections. Final Windows
application/check executables are rebuilt checked.

No native windows, injected input, clipboard interoperability or GPU presentation
ran. Keyboard snapshot access remains read-only. This evidence does not prove
native multi-window routing, monitor DPI, retained per-view cache ranges, complete
Window facade or accessibility/IME/performance/release qualification. macOS/Linux
execution remains unrun. Explicit ownership and runtime checks do not imply C3
memory safety, Arc behavior, compiler-enforced moves or implicit cleanup.
