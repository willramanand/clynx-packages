# T56: timed foreground callbacks and wait composition

Executed headlessly on Windows x64, 2026-11-10. This extends typed deferred work
with one-shot deadlines/delays. Full foreground/background future executors,
periodic/idle scheduling and cross-thread handoff remain incomplete.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass without Windows, DirectWrite or
wgpu linkage. `tools/check.ps1 -Headless` passes generated ABI/data checks, five
tooling tests, private native fake adapters, both optimized C3 modes and thirteen
intended compile-time rejections. The final native app/check binaries are rebuilt
with compiler checks enabled.

The demo compiles with a timed weak-target metrics initializer that reads the
counter's current value at delivery, and App.wait_ms composing timer/chord limits
for the existing native poll. gpu::ticks and the default App clock both delegate
to platform ticks. No native window/input/GPU execution was used for this change.
The existing fake native finite-wait contract checks pass; live timed wakeup and
broad timing/performance/IME/accessibility/platform qualification remain unrun.

## Executed cases

`tests/unit/timers.c3` uses an injected deterministic clock to execute:

- No timer requiring no clock read/wakeup; future WAITING status/deadline without
  ready effects, pending count or redraw spin; query-only wait composition with
  shorter, longer, zero and indefinite external limits.
- One millisecond before deadline without delivery, exact deadline delivery once,
  terminal deadline metadata and no residual repeat/wait.
- Zero and past deadlines without inline invocation; callback-created zero timers
  remaining waiting until the next explicit flush.
- Late promotion sorted by deadline then registration, after already queued
  immediate work; reset acquiring a new equal-deadline registration position.
- Waiting reset, ready/terminal reset rejection, stale reset after slot reuse and
  relative reset from the current clock.
- Callback faults allowing remaining due work to run and cleaning the flush guard.
- Explicitly adopted resources retained while waiting, reset without hidden clone,
  separate explicit clone/original disposal at delivery and weak target expiry.
- Backward admission/reset/query/flush rejection preserving source, deadline,
  order, capture and unrelated ready queue; cancellation/cleanup still usable.
- Malformed journal preflight preserving waiting ownership and scheduler clock,
  followed by successful delivery after metadata restoration.
- Long finite waits clamped below the native indefinite sentinel, exact sentinel
  duration remaining finite, and cancellation restoring indefinite idle wait.
- Delay overflow preserving source and clock/order metadata; maximum representable
  absolute deadline reaching delivery without overflow.
- Weak target retirement cancelling a future timer immediately, reused target
  exclusion and checked target updates at the deadline.
- Full 64-slot waiting capacity without runnable work; rejected owned source and
  metadata preservation; cancellation returning capacity immediately; bulk discard
  and shutdown releasing waiting captures.
- Timer-order exhaustion preserving source while ordinary deferred work remains
  usable.

The new timer-resource negative fixture rejects copying a disposable capture via
after with the intended explicit-adoption diagnostic. Existing twelve ownership/
raw-handle fixtures retain their intended diagnostics.

## Scheduling contract

Timers reuse the existing explicit capture/weak target/view/handle lifecycle.
They occupy deferred slots while waiting, then enter the shared FIFO journal
when flush samples a reached deadline. Promotion is admitted as one bounded
batch; callbacks created during that batch wait for another flush. No future
callback is invoked by a wait query, and time is not advanced by the scheduler.

The clock is the app's monotonic millisecond time source. Injected providers must
remain synchronous and avoid app re-entry. Cancellation/reset have explicit
generation checks; cancellation of waiting work frees its slot immediately, while
already queued markers persist until drained. Owned capture cleanup is explicit
and non-fallible by convention, with no assignment retain or implicit destructor.

The native loop is responsible for using the composed wait and pumping flush.
This increment does not provide a separate OS timer/thread, precision guarantee,
background execution, Rust Task/async syntax or full scheduler parity.
See [source mapping](port-map.md#t56-foreground-timer-behavior).
