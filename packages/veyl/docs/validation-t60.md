# T60: independent background future timers

Executed headlessly on Windows x64, 2026-11-10. Background futures can now
register replaceable timer wakes without occupying pool workers or requiring
app flush to resume. Priorities, dedicated/realtime sessions and broader
scheduler/context APIs remain incomplete.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially using real
standard-library threads and the test completion-signal backend. They do not
link project Win32 window, DirectWrite or wgpu backends and do not prove
macOS/Linux support. `tools/check.ps1 -Headless` passes generated-source/data/ABI
checks, five tooling tests, private fake native-adapter tests, optimized
checked/unchecked C3 suites and the existing 23 intended compile-time rejections.
The final native application/check binaries are rebuilt with checks enabled.

`tests/unit/background_timers.c3` executes:

- A real monotonic 25 ms timer resumes its future without any app flush. The
  resumed background timestamp is at/after its deadline. This is no-early-wake
  evidence, not a scheduling precision or upper-latency guarantee.
- Injected clock admission at 100 ms, replacement, relative delays, cancellation
  and status inspection. Promotion at 199 ms leaves a 200 ms deadline dormant;
  advancement to exactly 200 ms resumes it once.
- A sleeping future creates no app busy loop, and both configured pool workers
  can enter separate gated CPU jobs while it waits. This regression failed with
  the standard library's lazy worker startup: consecutive submissions could
  both signal one idle worker before it woke. First admission now prewarms the
  configured width, while empty engine construction stays lazy.
- With both workers gated, three due futures enqueue by deadline, then
  registration order for ties. Inspection holds the pool lock; it makes no
  promise about subsequent parallel callback execution order.
- Zero-delay and past-deadline wakes; completion with a still-pending timer
  retires the timer before reclaiming its job.
- Explicit cancellation prevents an old deadline from waking a dormant job.
  Overflow and registration-order exhaustion preserve the previous deadline.
- Backward clock admission publishes no timer or dispatcher. A dispatcher clock
  failure signals a retained task failure instead of stranding the future.
- Due pool submission failure signals a retained task failure. A queued job
  retains its allocation and latent timer fault until its worker entry consumes
  that fault, skipping user repoll. A running job retains owned state until its
  callback returns, then delivers the error and disposes state on the app thread.
- Shutdown interrupts an actual far-future condition-variable wait and joins the
  dispatcher without waiting for its deadline, including a detached future.

The existing V90 regression also checks that clone/old-state cleanup cannot
reentrantly register or cancel sleep. All T58/T59 background ownership,
rescheduling, weak retirement and joined-shutdown checks continue to execute.
The counter compiles with a background metrics future suspended on a 1 ms timer
and a foreground dependency consumer. Live message-loop wakeup, input and GPU
review of that consumer remain unrun.

## Scheduling and lifetime

One lazily started timer thread per engine waits on a condition variable for the
nearest deadline. It shares the engine mutex with timer publication, replacement,
cancellation and worker completion. Every wait rechecks predicates/time; long
finite intervals clamp below the native indefinite sentinel. Due wakes coalesce
with queued/running polls using the existing job state machine. At most one
timer belongs to each of the engine's 64 job records.

Clock/delay/order admission precedes timer metadata mutation. The default
background clock uses standard-library monotonic milliseconds and is separate
from the injected foreground App.clock. Call Context.now for compatible absolute
deadlines. Tests replace the private clock only under the engine lock. Fatal
clock/wait faults retire pending timers and persist on that timer service; an
engine restart is needed to create a fresh service. Due pool faults affect their
job rather than disabling the entire timer service.

Timer faults cannot reclaim running or queued payloads. Those jobs retain a
latent error until the corresponding worker entry finishes or dispatches. Main
thread result delivery and retained resource cleanup remain unchanged. Shutdown
retires weak authority, cancels timers/jobs, notifies and joins the timer thread,
then joins the worker pool before freeing jobs, signals, condition variable or
engine mutex. Arbitrary running callbacks still require cooperative return.

Sleep methods register wake sources; another explicit wake can resume a poll
before its timer fires. Such a poll must inspect sleep_status/now and remain
Pending when it still needs the deadline. cancel_sleep does not retract an
already queued wake. There is no preemption, precision, broad stress/performance,
IME, accessibility, GUI/GPU or other-platform qualification claim.
