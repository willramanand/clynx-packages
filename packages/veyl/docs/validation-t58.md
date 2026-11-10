# T58: background CPU jobs and app-thread delivery

Executed headlessly on Windows x64, 2026-11-10. Real CPU worker callbacks now
deliver typed results through foreground tasks. This is an initial background
executor increment. Background future polling/rescheduling, priorities, dedicated
sessions and full scheduler/context parity remain incomplete.

## Executed evidence

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. These checks use
real standard-library OS threads, synthetic per-thread runtime identities and a
mutex/condition-variable signal backend. They do not link the project's Win32
window, DirectWrite or wgpu backends. They are not evidence for macOS or Linux.

`tools/check.ps1 -Headless` passes generated-source/ABI/data checks, five tooling
tests, private fake native-adapter tests, checked/unchecked optimized C3 suites
and 21 intended compile-time rejections. The three new rejections cover copying
declared disposable background input at spawn/read and copying disposable output
at completion. Final application/check binaries are rebuilt with checks enabled.

The same background suite runs with the Windows manual-reset event adapter.
The native fake-wait regression additionally checks one completion handle,
indefinite/finite intervals, input-available flags, dirty bypass and wait failure.
It preserves all previous no-handle cases. No live window or input injection is
needed. Integration with the real window message loop is compiled, not exercised.

`tests/unit/background.c3` verifies:

- A real worker has a different thread identity; app access and worker-context
  access from the wrong thread reject. Previous callback/engine contexts cannot
  access retired input, including after engine shutdown/restart.
- Gated work stays pending without manufacturing an app busy loop. Completion
  wakes a bounded real signal wait, remains signaled before delivery, makes the
  app report work, and is reset by the completion pump.
- Typed output reaches a foreground task; duplicate completion rejects. A weak
  task dependency wakes a foreground consumer, and ready results survive engine
  shutdown while their task owners remain.
- Explicit input/result adoption clears caller sources. Retained input and
  unclaimed output dispose exactly once on the app thread, including failures
  after staged output and missing-result failures.
- Cancelling a running job preserves its input/output storage until it finishes.
  Reusing its old task slot cannot redirect a late completion or wake its new
  occupant.
- Two real workers and 62 queued jobs occupy all 64 records. Another admission
  preserves the caller's source. Shutdown cancels queued work before its callback
  runs, cooperatively stops running work, joins both workers and disposes all
  transferred input on the app thread.
- Close rejects live task owners before changing the engine. Explicit shutdown
  retains observable cancelled task status. App close joins detached work once
  external task leases are gone.
- Injected pool shutdown rejects a staged submission without consuming input,
  publishing a job/task/effect, or disposing the rejected source. The caller can
  subsequently dispose that source once.
- A full 64-job completion wave runs through both workers while the app pumps
  results and collects job storage. All 64 owned inputs/results dispose once,
  without cancellation being used to empty the queue.

The counter compiles with a CPU metrics job and a resource-owning foreground
consumer waiting through task dependency registration. Its desktop poll includes
the app's private completion signal. Cancellation of the consumer releases its
worker-task lease. This increment's consumer, graphics and live wakeup review
remain unrun while the user owns the computer.

## Lifetime and synchronization

The app lazily owns a stable engine with two standard-library pool workers and
64 job records. Worker input and output are separate allocations from foreground
task output. Cancellation only marks a live job and detaches its task receiver;
it cannot free storage a worker still uses. Completing workers publish under the
engine mutex and set the signal before unlocking. The app scans/acknowledges
completion and resets that signal under the same mutex. Foreground task wakeups
and all registry updates run on the owning app thread.

Worker contexts validate against the currently executing thread-local job before
dereferencing any saved job/engine pointer. Job, engine and app generations
separate reuse. Pool submission occurs while holding the engine mutex; a worker
cannot observe a half-published job. Caller input is consumed only after the pool
accepts the callback and its foreground task is published.

Shutdown first requests cancellation and retires task receivers, then processes
queued pool entries and joins all workers before closing the event or freeing
the engine. Running callbacks must return or observe cooperative cancellation;
there is no forced termination or finite shutdown guarantee for arbitrary code.
Use explicit shutdown before tearing down any services required by retained job
cleanup. A failed external-lifetime precheck leaves app shutdown unstarted.

Only explicitly transferred CPU data belongs in worker callbacks. C3 does not
prove Send, inspect nested pointers, retain on assignment or enforce moves. Job
storage synchronization does not make arbitrary captured data thread safe, and
workers cannot use app/entity APIs. Explicitly taken input/result ownership still
requires the caller's explicit cleanup. Panic unwinding is not promised.

No broad performance, stress, IME, accessibility or platform qualification is
claimed. Native interactive/GPU validation and macOS/Linux execution remain open.
