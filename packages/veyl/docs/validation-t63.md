# T63: managed dedicated-session local resources

Executed headlessly on Windows x64, 2026-11-10. A typed worker initializer can
now create session-local state and retain it across jobs/polls. Retained local
state disposes on that same dedicated thread before it exits. CPU seed and job
input/result ownership remain separate. Realtime/audio, concrete device resource
qualification and broader scheduler/context facades remain open.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real standard-
library threads and the test completion-signal adapter. They do not link project
Win32 window, DirectWrite or wgpu backends and do not establish macOS/Linux
support. `tools/check.ps1 -Headless` passes generated-source/data/ABI checks,
five tooling tests, private fake native-adapter tests, optimized checked/
unchecked C3 suites and 31 intended compile-time rejections. Six new fixtures
reject copying declared disposable seed/local values through startup open/seed
read, initializer local read/set and per-job local read/set. Final native
application/check binaries are rebuilt with compiler checks enabled.

`tests/unit/session_local.c3` executes:

- Heap-backed local resources record their construction thread; clone, explicit
  replacement and final disposal check that same native worker identity.
  CPU seed clones clean up on their explicit worker owner, while accepted seed
  storage cleans up on the app thread after joined local teardown.
- Fault before construction, fault after partial local adoption and success
  without installing state return failures without publishing a session owner.
  Partial local cleanup completes before failed open returns. Caller seed
  ownership/value remains available for retry or explicit disposal.
- A failed initializer's saved token rejects on retry even after the fixture
  simulates reuse of its OS thread ID. This regression failed before reserving
  session generation at native thread startup rather than owner publication.
- Startup seed/local type mismatches reject before casts/mutation. Main-thread
  startup/local access rejects. Startup scope expires before later jobs and
  before teardown; local job scopes expire before another callback/poll and
  before final worker resource disposal.
- Explicit clone, failing clone, replacement, take/uninitialized status and
  re-adoption preserve ownership. Local clone/disposal blocks reentrant local,
  job input, result and timer mutations; failed clone releases its guard. Seed
  clone and initializer replacement cleanup also reject reentrant adoption.
- Local values persist across jobs and three same-thread self/timer future
  polls. Ready output remains usable after managed-session shutdown.
- Running cancellation retains local resources until the active callback
  returns, skips queued local access, then disposes state before joined close
  returns. Accepted seed cleanup rejects recursive app teardown through the
  normal app mutation guard.
- Shared-pool and unmanaged-session work cannot obtain managed local state.
  Plain-value seed/local open, read and set also execute end to end.

All existing entity, task, timer, priority, dedicated, ownership, rollback and
shutdown suites continue to run. Counter compilation remains verified through
existing APIs; managed consumers execute in the check runner. No interactive
window/input/GPU review, broad stress/performance, IME, accessibility, audio or
other-platform qualification is claimed.

## Startup, scope and ownership

session_local::{Seed,Local} builds private typed capture storage and starts the
dedicated worker with an initializer. Managed open waits for ordinary callback
success/failure under the engine condition variable. Only success publishes a
Dedicated owner and clears an adopted caller seed. Failure stops/joins the
thread before freeing capture storage; its seed alias is not disposed because
the caller retains ownership. Callback side effects outside these managed values
are not rolled back. The thread-started generation is reserved even on failed
startup because an initializer may have exposed a scope token.

Initializer access validates worker TLS, app/engine/session generation and seed/
local types before pointer use. Later session_state::{Local} contexts validate
the current background job/poll token and local type. Copied contexts retain
nothing and expire at their respective callback boundary. No local resource
pointer is exported by the public context API; trusted typed adapters can access
checked payloads under the same explicit conventions as other resources.

One local value is retained per managed session. Generic copying rejects
declared dispose types. clone_owned invokes an explicit clone; take transfers
responsibility and leaves uninitialized state; adopt installs an explicit value
and clears its source. A worker-local busy guard excludes reentrant state/input/
result/timer mutation during clone/replacement cleanup and resets on ordinary/
fault exit. Explicit clones/taken values still require caller cleanup on a
suitable thread; the framework cannot inspect nested ownership or stop callers
from exporting inappropriate thread-bound values in results.

Retained local disposal runs after all session callbacks have returned/skipped,
before standard-library temporary allocation teardown and native thread exit.
Joined main-thread reclamation then disposes accepted seed storage under the app
mutation guard. Existing queued/running job pins, owner leases and ready task
result lifetimes remain in force. Initializers and running callbacks must return;
there is no forced interruption, finite startup/close guarantee or panic-unwind
cleanup claim. No Send, Arc, implicit destructor, enforced move, OS sandbox or
general memory/thread-safety guarantee is inferred.
