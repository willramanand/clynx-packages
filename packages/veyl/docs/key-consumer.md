# Scoped Window key consumption

`ui::window::keys<Target>` provides `@dispatch`, `@dispatch_when`, `@expire` and
`@expire_when`. Numeric maps use `dispatch`/`expire`; named conditional/layered maps
use the `when` variants. The call pins the target explicitly, holds a checked
Window scope and enters a mutable target scope around each lexical callback.
It drives the actual committed Tree resolver.
Maps, packet results and context snapshots are staged on the heap.

The lexical body receives `KeyStep`, `KeyControl`, the typed model context and
the event Window context. It runs at three stages:

- `INTERCEPT` precedes binding resolution for ordinary key-down and recognized
  standalone modifier release. Stop propagation to intercept the input.
- `ACTION` visits actual capture/bubble handlers and ordered binding candidates.
  Capture propagates by default; bubble accepts by default. Call `propagate` to
  continue, or `stop_propagation` to accept at that handler.
- `RAW` follows real raw listeners when propagation remains enabled. Prevention
  is sticky. `control.edit(controller, target, buffer, clipboard)` runs the real
  editor and records its actual outcome; it cannot spend default authority twice.
  Remaining Tree keyboard defaults run through the existing one-use authority.

The consumer routes activation Actions emitted by Tree defaults as well. A
binding with no accepting handler falls back to its original input packets.
Buffered down/up/repeat input runs in order before fresh input is retried, so a
replayed Tab can change focus before the fresh Enter is matched or armed. The
expiry variants drive actual deadline resolution without inventing a native key.

`KeyDispatchResult` separates current-input consumption, retained pending state,
requested retirement, accepted actions and delivered raw steps. There is no
public setter for handled results. Editor boundary no-ops can be recognized
without changing text or selection. An unhandled binding does not itself claim
consumption. Inspect pending input through the checked Window context; use
`control.contexts(output)` for the captured scope path and `input_preference`
for the current text-versus-binding preference.

Controls expire at each stage and at model/Window scope exit. Raw listeners can
update the same target in their own sequential scopes. The body can change
focus, but cannot rebuild/free or recursively dispatch the same Tree. Explicit
target pinning keeps the target alive if the caller releases its last owner
during the body. Faults unwind all scopes and unused default authority; completed
model/editor work persists. Requested Window retirement skips remaining defaults
and completes after scopes exit.

This is an opt-in retained C3 adapter. Legacy raw primitives retain their own
explicit contracts; the adapter does not automatically replace Host input
acknowledgement or alter native clocks. App-global resolved-key transport,
reservation and the remaining interceptor policy audit are still open under
T211. No keystroke observer reports are emitted by this milestone.
