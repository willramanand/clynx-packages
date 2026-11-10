# T61: weighted background priorities

Executed headlessly on Windows x64, 2026-11-10. Background CPU jobs and manually
polled futures now accept HIGH/MEDIUM/LOW priority, with MEDIUM preserving
existing calls. Scheduling uses deterministic 6:3:1 weighted opportunities and
FIFO within each lane. This adapts upstream priority intent rather than claiming
its randomized selection policy, preemption or native thread priority changes.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real standard-
library workers and the test completion-signal adapter. They do not link project
Win32 window, DirectWrite or wgpu backends or establish macOS/Linux support.
`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private fake native-adapter tests, checked/unchecked optimized C3 suites
and the existing 23 intended compile-time rejections. Final native application/
check binaries are rebuilt with compiler checks enabled.

`tests/unit/background_priority.c3` executes:

- Two workers are occupied before 20 mixed-priority jobs are admitted, with low
  and medium arrivals before high arrivals. One worker stays gated while the
  other dispatches each job individually. Actual callback entry follows two
  complete weighted cycles: six high, three medium and one low per cycle.
  Low work runs while high work remains queued; each lane preserves FIFO.
- CPU callbacks inspect their explicit/default priority and retain independent
  typed results. The observed order comes from live callback gates/trace rather
  than a model-only queue simulation.
- Stale ready-entry generation, out-of-range slot, malformed cursor and invalid
  ready count reject through ordinary branches. Failed claim preserves queue
  count and restores no authority to a replacement job.
- A forged invalid priority rejects before consuming an owned source or changing
  effects. A ready-enqueue pool fault after preparation preserves staged input,
  disposal count and ready/effect queues; the caller disposes its source once.
- Cancelling a queued high-priority job preserves transferred input until its
  marker is claimed. The user callback never runs, cancellation remains
  observable, and main-thread collection disposes input once before subsequent
  work proceeds.
- A high-priority future retains its priority across initial/self/external/timer
  scheduling. With workers gated and low work already queued, its due/coalesced
  wake remains in the high lane; actual resumed entry precedes the low callback
  at the controlled weighted turn.

All T58/T59/T60 tests continue to execute, including 64-job waves, simultaneous
weak producers, job/task reuse, dormant/running/queued faults, real/injected
timers, admission rollback, cancelled shutdown queues and weak rejection after
app allocation has been freed. The T60 timer-order fixture now inspects the
engine's MEDIUM ready lane, preserving its deadline/registration-order assertion
after scheduling moved out of the standard-library FIFO.

The counter compiles with an explicitly LOW background metrics future and a
foreground dependency consumer. New live native message-loop/input/GPU review
remains unrun. No broad stress, performance, IME, accessibility or other-platform
qualification is claimed.

## Scheduler and lifetime

Each engine has three bounded ready rings, with at most 64 total queued entries.
One shared weighted cursor advances on each claim and skips empty lanes. A
continuously ready low lane receives a selection opportunity within each ten
weighted turns; this is a dequeue opportunity, not a wall-clock latency promise.
Callback execution on two workers can overlap and finish in another order.
Running callbacks are never interrupted by higher-priority arrivals.

The standard-library pool still supplies the two native workers. First work
admission starts two engine drain callbacks; they wait on the engine's ready
condition variable and select jobs under its mutex. Priority and ready metadata
are private C3 values. Each marker carries a job slot/generation, validated
before claim/pop. Claimed jobs remain marked queued until their worker entry
starts, preventing cancellation or timer failure from freeing their payloads in
the handoff interval. Existing per-poll TLS checks and main-thread result/
retained-resource delivery remain in force.

Initial admission, self/external wakes and due timers all use the same ready
enqueue path. Priority is immutable per job. Source ownership transfers only
after ready admission succeeds. Partial drainer startup remains owned by the
app engine so a failed first submission can be followed by retry or joined
shutdown without consuming a caller payload.

Shutdown retires weak directory authority, cancels jobs/timers and broadcasts
both condition variables. Drainers consume cancelled ready markers through the
normal checked worker entry, then exit when the ready queue is empty. The timer
thread and worker pool join before engine synchronization/storage is destroyed.
No implicit retain, compiler-enforced move, Arc/App thread-safety, panic-unwind
or memory-safety guarantee is added. Dedicated/realtime sessions and broader
scheduler/context facades remain incomplete.
