# T51: app globals and owned service lifecycle

Executed headlessly on Windows x64, 2026-11-10. This increment implements a
bounded typed globals/service container, not concrete native desktop services or
complete GPUI app/context compatibility. T5 remains open.

## Executed checks

`tools/check-portable.ps1` and its `-Unchecked` variant pass sequentially, without
native platform, DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes:
generated declarations/data, five tooling tests, private native fake adapters,
checked and unchecked optimized C3 suites, and five compile-fail fixtures. The
final native application and check binaries are rebuilt with compiler checks.
The counter application compiles with its Theme stored in an app global.

No real window, physical input, clipboard operation or GPU presentation is used.
Broad IME, accessibility, performance and platform qualification remain deferred.

Focused cases in `tests/unit/globals.c3` execute:

- Per-app/type isolation, missing values, optional reads preserving output,
  ensure without overwrite, read/update exclusion and nested readers.
- Wrong typed tokens, stale scopes after normal/fault exit and reinstallation,
  ordinary thread/closed-app rejection, and committed writes surviving fault exit.
- Deferred type coalescing, latest-value/removal reads, callback changes waiting
  for another flush, callback faults, self cancellation and weak target retirement.
- Observer cancellation/reuse during delivery: a new generation cannot join the
  already snapshotted batch and receives the next change.
- Owned service adoption clearing its source, explicit independent clone,
  borrowed replacement failure preserving both owners, replacement disposal,
  transfer without disposal and reverse-publication clear/shutdown.
- Cleanup reading a surviving dependency while global mutation, recursive close
  and flush reject. A service owning an entity requires explicit global teardown
  before its store and app close; failed app-close admission preserves it.
- Full 64-type storage and independent 64-type notification queue admission,
  64 nested read scopes, revision/publication-order exhaustion and failure rollback.
- Malformed queue-count rejection before either entity/global batch is drained.

The new `global_resource_set.c3` and `global_resource_read.c3` fixtures must fail
with the intended ownership diagnostics. Existing resource-copy, disposable
entity-state and raw typed-handle fixtures continue to fail as intended.

## Ownership and lifecycle contract

One installed payload exists per C3 type per app. Values declaring `dispose`
cannot use generic copying read/set/remove operations. `adopt` transfers an
explicit source only after admission, `take` transfers out, `erase` disposes, and
a checked read scope can call an explicit `clone` through `clone_owned`.
Assignment never retains. Scoped access expires on normal and fault exits;
optimized unchecked builds retain the app's ordinary lifetime checks.

The `dispose` convention is synchronous, non-fallible explicit cleanup. Clear
and close detach each service before invoking cleanup, in reverse order of last
installation/replacement. Context value updates do not change that order. A
replacement is installed before the old payload is disposed. Cleanup can read
surviving globals but cannot mutate globals, flush or recursively close the app.
Explicit `clear_globals()` is available before closing services' dependent stores
or resources. App shutdown preserves the existing external-lifetime prechecks.

The `Type.dispose` convention does not inspect nested fields, retain borrowed
slices, prove deep ownership or provide a memory-safety guarantee. Resource
wrappers must declare their cleanup and use explicit typed operations. Checked
contexts and app storage require the app itself to remain address-stable and
alive. Main-thread ownership remains the model.

## Selected semantics and remaining work

At this T51 checkpoint, global change notifications are coalesced by type. Flush snapshots both queues
and observer generations, delivers entity batches before global batches, and
defers callback-generated work to the next flush. Registration is immediate:
an observer installed before a flush can see an already queued type change;
registration during that flush cannot join its batch. This C3 policy differs
from upstream's deferred subscription activation.

T52 subsequently replaces grouped entity-before-global processing with a shared
FIFO effect journal. See [T52 validation](validation-t52.md) for current ordering
and its executed regression evidence; the T51 checks above describe this
checkpoint's original run.

Removal also queues a change. Explicit clear defaults to notification; upstream's
test clear helper does not notify. `clear_globals(false)` skips new notifications
and preserves previously queued type changes; shutdown subsequently discards the
remaining queues. These choices are documented behavior, not full executor/API
parity. See [source references](port-map.md#t51-app-globals-and-services).

Concrete platform services, typed emitted events, async contexts/executors,
entity-to-window dependency invalidation and the remaining Kit components are
still open. This increment establishes their app-scoped storage/lifecycle seam.
