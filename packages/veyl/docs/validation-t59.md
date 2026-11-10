# T59: resumable background futures and weak cross-thread wakes

Executed headlessly on Windows x64, 2026-11-10. Background futures now return
Pending/Ready from manually written C3 poll callbacks. Pending releases the
worker until a weak wake schedules another poll. This does not complete upstream
scheduler parity: background timers, priorities, dedicated/realtime sessions,
broader context APIs and scheduling inspection remain open.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real
standard-library threads and a mutex/condition-variable signal test backend.
These checks do not link project Win32 window, DirectWrite or wgpu backends and
do not establish macOS/Linux support.

`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private native fake-adapter tests, checked/unchecked optimized C3 suites
and 23 intended compile-time rejections. Two new negative fixtures reject
copying disposable future state at spawn and replacing disposable worker state
through generic set. Final native binaries are rebuilt with checks enabled.

`tests/unit/background_futures.c3` executes:

- Three self-woken polls complete without an app flush. Repeated self-wakes
  coalesce, and an active-callback counter checks that polls never overlap.
- Actual prior poll contexts reject. A previous poll generation on the same
  current worker also rejects, independently of thread migration. Incorrect
  state types reject before payload access.
- A dormant future creates neither terminal signals nor an app busy loop.
  External wake resumes it directly on the pool. Two producer threads issue
  200 accepted wakes during a gated poll; these produce one later poll.
- Empty/out-of-range wakers reject. Former job-slot wakers cannot redirect to a
  replacement. Finished jobs reject further wakes.
- Failed external scheduling returns the pool fault while retaining a retryable
  dormant future. Retrying succeeds. Failed self-rescheduling becomes an
  observable foreground task failure and wakes the app.
- Missing Ready output, Pending with staged output, invalid poll enum values
  and exhausted poll generations produce retained failures.
- Explicit disposable state adoption, alias rejection, clone and replacement
  preserve ownership. A failing clone releases its guard so subsequent take/
  adoption works. Clone/old-state cleanup cannot reentrantly take/replace state
  or publish a result. This regression failed before the V90 guard fix.
- Dormant cancellation immediately disposes retained state on the app thread.
  Running cancellation preserves state until its gated poll returns, permits
  cooperative cancellation inspection and retains cancelled task status.
- All 64 engine-directory entries are occupied by real engines with lazy pools.
  Another admission preserves its source and publishes no engine/task/effect;
  the unadmitted source remains caller-owned. All extra engines close normally.
- A producer issues wakes while shutdown cancels queued/running/suspended work,
  then issues 1,000 more wake attempts after both engine and app allocation are
  freed. Every post-retirement wake rejects. Reusing the directory slot cannot
  revive an old engine. Detached dormant work closes without an external lease.
- Every engine directory registration is retired after shutdown.

Existing T58 ownership, CPU execution, completion-signal, 64-job wave and joined
shutdown checks continue to run in both modes. The counter compiles with a
self-woken background metrics future whose foreground consumer waits through a
task dependency. Its live window/input/GPU behavior has not been reviewed.

## Lifetime and scheduling boundaries

Job metadata tracks queued/running/wake-requested state under the engine mutex.
Only one poll of each job is queued or running; a wake during a callback records
one later poll. Callback input is worker-owned across polls and may move between
pool threads. TLS plus poll generation validates every scoped input/result
operation. Pending requires no output; Ready requires one transferred result.
The app still performs foreground task/result publication and retained cleanup.

Weak wakers contain directory/job indices and generations, with no app or engine
pointer. A bounded process-lifetime directory uses one initialized mutex and
64 engine entries. It allocates nothing per waker and keeps no engine alive.
Wake locks directory then engine; shutdown removes directory authority in that
same lock order before joining workers or freeing memory. Completed job removal
uses the engine lock before freeing its allocation. Directory/job generation
checks prevent reuse from changing weak authority.

The directory mutex/storage intentionally live for the process lifetime so late
copied weak values have stable lookup storage. App shutdown retires all engine
entries, joins worker threads, and frees their pools, payloads and signals. There
is no reference-counted App/Arc ownership claim. Waker copying retains nothing.

Explicit Context.clone_owned/adopt_input execute on the worker. Replacement
disposes prior CPU state there; those operations require worker-valid resource
behavior. Engine-retained state and unclaimed results still dispose on the app
thread. Clone/replacement cleanup excludes reentrant state/result mutation and
resets its guard on ordinary/fault exit. Explicit take transfers responsibility
to the caller. C3 supplies no Send proof, deep ownership inspection, implicit
destructors, enforced moves or panic-unwinding guarantee.

Shutdown cannot preempt arbitrary running callbacks. They must return or observe
cancellation. No broad stress/performance, native message-loop wakeup, IME,
accessibility, GPU or other-platform qualification is claimed.
