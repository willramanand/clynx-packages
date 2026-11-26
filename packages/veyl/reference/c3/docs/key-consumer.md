# Scoped Window key consumption

`ui::window::keys<Target>` provides `@dispatch`, `@dispatch_when`, `@expire` and
`@expire_when`. Numeric maps use `dispatch`/`expire`; named conditional/layered maps
use the `when` variants. The call pins the target explicitly, holds a checked
Window scope and enters a mutable target scope around each lexical callback.
It drives the actual committed Tree resolver.
Maps, packet results and context snapshots are staged on the heap.
The numeric adapter also accepts an ordered `Keymap` produced by
`NamedKeymap.resolve`; it tries the same evidence-filtered candidates in order,
then replays original input once if every action propagates.

The lexical body receives `KeyStep`, `KeyControl`, the typed model context and
the event Window context. It runs at three stages:

- `INTERCEPT` precedes binding resolution for ordinary key-down and recognized
  standalone modifier release. Stop propagation to bypass binding resolution. The stopped raw-capture behavior below still applies.
- `ACTION` visits actual capture/bubble handlers and ordered binding candidates.
  Capture propagates by default; bubble accepts by default. Call `propagate` to
  continue, or `stop_propagation` to accept at that handler.
- `RAW` follows real raw listeners when propagation remains enabled. Prevention
  is sticky. `control.edit(controller, target, buffer, clipboard)` runs the real
  editor and records its actual outcome; it cannot spend default authority twice.
  Remaining Tree keyboard defaults run through the existing one-use authority.

The consumer routes activation Actions emitted by Tree defaults as well. A
binding with no accepting handler falls back to its original input packets.
Buffered down/up/repeat input runs in order before fresh input is retried. A
replayed Tab can change the focus used by fresh Enter defaults and editing;
fresh bindings still use the path captured when that Enter arrived. The
expiry variants drive actual deadline resolution without inventing a native key.

The consumer captures the committed origin and context path before registered
or lexical interception. Numeric and named binding resolution, action handlers,
fresh raw listeners and copied reports retain that path across focus changes.
Text-input preference and keyboard defaults use the actual current focus.
Each replay packet group captures its own raw listener path before delivery;
an earlier replayed Tab does not redirect later releases to another sibling.
These private routing helpers leave standalone Tree current-focus validation
intact and preserve ordinary epoch/generation/layout guards.

`KeyDispatchResult` separates current-input consumption, retained pending state,
requested retirement, accepted actions and delivered raw steps. There is no
public setter for handled results. Editor boundary no-ops can be recognized
without changing text or selection. An unhandled binding does not itself claim
consumption. Inspect pending input through the checked Window context; use
`control.contexts(output)` for the captured scope path and `input_preference`
for the current text-versus-binding preference.

The raw phase also routes [modifier-change listeners](keyboard-modifiers.md).
An accepted standalone-modifier binding suppresses that raw notification;
unbound releases retain the captured arrival path.

Controls expire at each stage and at model/Window scope exit. Raw listeners can
update the same target in their own sequential scopes. The body can change
focus, but cannot rebuild/free or recursively dispatch the same Tree. Explicit
target pinning keeps the target alive if the caller releases its last owner
during the body. Faults unwind all scopes and unused default authority; completed
model/editor work persists. Requested Window retirement skips remaining defaults
and completes after scopes exit.

This is an opt-in retained C3 adapter. Legacy raw primitives retain their own
explicit contracts; the adapter does not automatically replace Host input
acknowledgement or alter native clocks. Completed stages now feed the
[App-global report transport](keystroke-observation.md). Remaining interceptor
API/native integration closure stays open under T211.

Stopped registered or lexical interception now enters the captured raw path with
propagation disabled. This follows the pinned Window finish-dispatch behavior:
the first painted key wrapper checks propagation even if its event type or phase
does not match. A matching capture callback can call `propagate()` and restore
later raw callbacks, defaults and an ordinary completion report. Binding
resolution remains bypassed for that input. A bubble-only or wrong-type first
wrapper leaves the input stopped. Nodes without key wrappers do not stop the
search for the first wrapper in a descendant.

The focused keyboard-click wrapper comes first, followed by all down wrappers
and then all up wrappers, as in Div paint registration. Stopped modifier releases
cannot enter modifier listeners or reports through a skipped key pass. Pending
chords remain untouched by intercepted input, including ordinary restored raw
completion; explicit focus changes, Escape and other cancellation still apply.
`raw_steps` counts entering raw routing even when no user callback executes.
See [executed regression evidence](validation-stopped-key-capture.md).

For automatic native key acknowledgement under Host ownership, use the
[scoped desktop adapter](desktop-key-consumer.md). Standalone APIs keep their
existing explicit transport boundary.
