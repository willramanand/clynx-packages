# T62: dedicated worker sessions

Executed headlessly on Windows x64, 2026-11-10. Explicit Dedicated handles now
own long-lived native worker sessions. CPU callbacks and resumable futures can
target one session's FIFO thread while retaining the existing task/result,
timer, weak-wake and main-thread cleanup contracts. Managed thread-bound local
resources, realtime/audio policy and broader scheduler/context APIs remain open.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially using real standard-
library threads and the test completion-signal backend. They do not link project
Win32 window, DirectWrite or wgpu backends or establish macOS/Linux support.
`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private fake native-adapter tests, optimized checked/unchecked C3 suites
and 25 intended compile-time rejections. The two new fixtures reject implicit
disposable input copying through session CPU/future spawn. Final native binaries
are rebuilt with checks enabled. No interactive window/input/GPU review runs.

`tests/unit/dedicated.c3` executes:

- A real native session thread differs from the app thread. Repeated callbacks
  retain thread identity and observable thread-local counter state; two live
  sessions use separate native threads/TLS. Temporary pool allocation works on
  the dedicated thread and is retired at thread exit.
- Explicit clone creates another owner lease, take transfers without retaining,
  and an ordinary copied handle becomes stale when its lease is consumed.
  Wrong-thread, wrong-app, old lease and old-engine authority reject.
- App close and explicit background shutdown reject live session owners before
  tearing anything down. Dedicated-only work starts no shared-pool drainers.
- Explicit cancellation joins the session while retaining observable CLOSED
  status for live handles. Already delivered typed task results remain readable.
  Closed-session admission preserves owned caller state.
- With its sole worker gated, a FIFO burst produces results 1..5 from actual TLS
  increments. A stale queue generation rejects before pop/count mutation, and
  the shared pool cannot claim a dedicated marker. A malformed session queue
  rejects staged resource admission without consuming its source/effects.
- All 64 owner leases and all eight native session slots are bounded/reusable.
  Slot/lease generation exhaustion rejects before thread creation/publication.
  Reopening the background engine cannot revive an old session handle.
- Self, external producer and timer wakes all poll on the same session thread.
  Prior poll scopes expire even on that same thread; late weak wakes reject
  after result delivery/session closure.
- One cooperatively running owned callback and 63 queued owned jobs occupy the
  full job capacity. Another admission preserves caller ownership. Session
  cancel requests running cancellation, skips every queued user callback, joins
  the worker and disposes all 64 inputs exactly once on the app thread. The
  rejected input remains caller-owned and is explicitly disposed separately.
- Last handle release also cancels/joins a running callback before reclaiming
  the session; its task retains observable cancellation.
- A completed owned input can hold the final independent session lease. Its
  main-thread disposer closes/joins the idle worker while the garbage job still
  pins session storage; the final job reference then reclaims the record. The
  task result survives and no session lease/record remains.

All existing background pool, priority, timer, ownership and shutdown regressions
continue to run. The counter compiles unchanged through its low-priority timed
metrics API; dedicated consumers execute in the focused check runner. No broad
stress/performance, IME, accessibility, audio or other-platform qualification is
claimed.

## Lifetime and threading

Each engine holds at most eight session records and 64 explicit session owner
leases. A session starts its own standard-library Thread, separate from the
two shared pool workers, and waits on a FIFO condition-variable queue. Markers
carry the existing checked job slot/generation. At most 64 jobs are admitted
across shared and dedicated execution together. Initial/self/external/timed
scheduling routes through the immutable job session pointer.

Session owners are main-thread values. Assignment aliases a lease; clone creates
an independent one; take/release consume caller values explicitly. A task does
not implicitly keep its session open. Last session release or explicit cancel
marks matching jobs/timers cancelled, wakes the worker and joins it. Queued/
claimed/running job allocations remain live until their worker entry retires.
Session storage remains pinned by owner leases and uncollected job references,
including during reentrant release from owned-input disposal. Ready results
already published into ordinary tasks need no session storage.

Retained job input and unclaimed output dispose on the app thread. Explicit
worker clone/replacement/take operations retain their existing CPU-data rules.
No automatic worker initialization/disposal of arbitrary thread-bound user
resources is provided; session-local managed resource APIs remain separate work.
Only the standard-library temporary allocation environment is initialized and
destroyed with the worker thread. Running callbacks still require cooperative
return; there is no forced interruption or finite close-time guarantee.

App/background close checks live session leases before unlinking the engine.
Release/cancel session roots and release/cancel tasks in their explicit ownership
order; App.cancel_tasks can retire captures owning session leases. App storage
must outlive all session handles, including aliases. BackgroundWaker values keep
their separate pointer-free post-shutdown rejection contract. No Send, Arc,
implicit destructor, enforced move, general thread-safety, panic-unwind or memory-
safety guarantee is claimed.
