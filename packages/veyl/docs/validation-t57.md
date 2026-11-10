# T57: cooperative foreground tasks and typed results

Executed headlessly on Windows x64, 2026-11-10. This ports selected foreground
task/poll/result/cancellation behavior with explicit C3 state machines. Background
execution, cross-thread handoff, idle scheduling and full executor/context facade
parity remain incomplete.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially without Windows,
DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes generated ABI/data
checks, five tooling tests, private native fake adapters, checked and unchecked
optimized C3 checks, and eighteen intended compile-time rejections. Final native
application/check binaries are rebuilt with compiler checks enabled.

The counter compiles with task-based metrics initialization: it suspends on a
timer, reads current counter state through a weak entity, updates metrics through
a checked context and stores a typed result. Its task lease is explicitly
released before entity stores/app shutdown. No real window/input/clipboard or GPU
presentation is exercised. New live wakeup/rendering review and broad timing,
performance, IME, accessibility and platform qualification remain unrun.

## Executed cases

`tests/unit/tasks.c3` executes:

- Initial pending result reads preserving caller output, one poll per queued
  effect, expired poll contexts, and app closure rejecting live task leases.
- Assignment alias versus independent lease clone, last nondetached release
  cancelling unpolled work, checked stale leases/wakers after slot reuse, retained
  typed output and one explicit result take across task handles.
- Repeated external/in-poll wakes coalescing into one later batch, with no inline
  repoll or terminal wake.
- Timer suspension before/exactly at a deadline, timer callback waking the next
  task batch, completion retiring its timer, and cancellation removing waiting
  timer ownership.
- Parent state explicitly owning a child task, dependency registration, child
  completion waking the parent, typed result propagation and child cancellation
  becoming the parent's retained failure without aborting the app flush.
- Adopted resource state explicitly transferred into a retained result; result
  read scopes rejecting take; independent explicit clone, transfer and exact
  disposal; expired copied result contexts.
- Resource state replacement/clone/take, exact input/output alias rejection and
  duplicate completion preserving a new caller-owned source.
- Fault after staged completion and cancellation while polling disposing input/
  staged output once; cancellation remains observable during the poll.
- Detached completion disposing unclaimed output, and a result pin surviving
  release of the external owner from inside the explicit clone operation.
- Faulting result clone cleaning scope/lease pins while preserving ready state.
- Result scope retaining data after its external task owner releases; missing or
  inconsistent Pending/Ready output becoming INVALID_POLL failures.
- All 64 records and 256 leases occupied, result reads requiring a temporary
  lease pin, rejected spawn preserving owned source, and recovery after release.
- All 64 dependency registrations occupied, duplicate coalescing, self-wait
  rejection and bulk cancellation clearing dependency-generated queue markers.
- Finished target wakers refusing dependency allocation; this regression failed
  before the fix and passes in both final build modes.
- Poll/record generation exhaustion, runtime thread mismatch, wrong typed result
  rejection and copied waker rejection after app closure frees its registry.

Five new compile-fail fixtures reject copying disposable future state at spawn/
read, copying disposable output at complete/read, and copying ready-result
construction. The thirteen existing ownership/raw-handle fixtures retain their
intended diagnostics.

## Ownership and scheduling

The app lazily allocates 64 erased task records, 256 explicit owner leases and
64 weak dependency registrations. FIFO task effects extend the journal to 320
entries. Ordinary task assignment aliases a lease. Explicit clone retains the
same task; last nondetached release cancels pending work. Detach permits continued
work with no owners and discards unclaimed results at completion.

The poll function receives a checked type/task/poll-generation context and returns
Pending or Ready. Input state is copied only for ordinary values or explicitly
adopted for declared resources. Completion likewise copies/adopts typed output.
Ready requires one staged output; Pending requires none. State/output are retained
until the poll returns if cancellation occurs during execution. Task errors are
stored for owners, while the app can continue processing its batch.

Result borrows hold a separate task lease and checked app scope, preventing take
or final destruction during access. Scope exit retires copied contexts even on
ordinary errors. Type-specific clone operations remain explicit. Output can be
taken once or retained until final release. Resource wrappers must support their
empty/dispose convention; arbitrary nested ownership and borrowed slices are not
inferred or recursively protected.

Copied wakers are weak app/task identities with no ownership retain. Wakeups are
main-thread operations and coalesce. Timer wakes and dependency completion enter
later FIFO batches; returning Pending alone does not arrange another poll.
Bulk cancellation stops unfinished tasks, removes their timers/dependencies and
preserves completed owned results. External leases and resource/store lifetimes
must be resolved before app closure; explicit cancellation can release captured
dependencies first.

This is cooperative foreground execution with C3 function callbacks, not Rust
async syntax, implicit Drop, Arc, cross-thread safety or a memory-safety guarantee.
App memory remains address-stable and alive for copied tokens. Panic cleanup,
background/native-thread execution and broader scheduler qualification are not
claimed. [Source mapping](port-map.md#t57-foreground-tasks-and-results) records the
pinned selected behavior and deliberate C3 differences.
