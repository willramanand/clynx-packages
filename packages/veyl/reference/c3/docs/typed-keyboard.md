# Typed keyboard delivery

T259 adds opt-in `@dispatch_typed` and `@expire_typed` to
`ui::window::keys{ModelType}` and `ui::window::desktop_keys{ModelType}`.
Both accept an owned `input::typed_bindings::Keymap` by pointer. Window dispatch
accepts an `input::Event`; Host dispatch accepts a routed batch and index, using
the existing ticket admission and default-completion path. Expiry uses the same
consumer without fabricating a fresh key event. The caller retains its map.

The bridge pins payloads while consuming input and while a chord remains pending.
Typed owners must belong to the Window's App. Typed commands use the committed
concrete-type route and checked typed model consumer, then matching App handlers.
Acceptance follows propagation control; an unaccepted command replays its original
packets through raw/default/editor processing. Legacy numeric values keep their
numeric route. The callback receives the existing `KeyStep`, `KeyControl`, model
context and Window context.

Map edits rematch buffered physical strokes against the current map before fresh
input, retaining packet order, release/text evidence and each command's acceptance
decision. Rematching does not extend an existing deadline. A pre-deadline expiry
or ignored repeat may preserve the prior capture. Focus/context cancellation,
composition suspension and pending notifications use the existing consumer.
Switching between numeric and typed consumers retires incompatible pending input.

Accepted typed commands publish an owned semantic payload clone with the existing
deferred keystroke report. `KeystrokeInfo` exposes `typed` and `concrete` alongside
received keystroke, preference and legacy action metadata. Both
`gpui::keystroke_values::View` and `AppView` provide `info()`,
`contexts(out*)`, `snapshot(out*)`, `clone_action()` and scoped `@with_action`.
`@with_action` supplies an `ActionView` for checked downcast only during its body;
the observer report/capture authority expires at callback exit. `clone_action()`
returns an explicit `ActionOwner` that may outlive the callback and must be
released. Numeric/raw reports reject typed payload access with
`ACTION_TYPE_MISMATCH`. App flush/discard and callback-failure cleanup retire
queued report owners.

Admission currently accepts physical strokes with numeric contexts. Ordered maps
from typed named resolution require a separate attachment adapter; logical and
layout-aware typed matching remain open. No full Action/Keymap family closure is
claimed. Main-thread checks remain enabled in optimized builds; assignment does
not retain and C3 does not enforce moves. These conventions establish neither
memory safety nor OS sandboxing.

Combined frozen optimized Windows checked/portable unchecked verification passes
from1,222 selected inputs; see [validation](validation-typed-keyboard.md).
Focused Host regression uses an injected private fake desktop Driver:
`Host.next` publishes a key ticket into a routed batch and actual Host
`@dispatch_typed` settles the driver's key, including duplicate fencing and failed
send retry without replaying the typed callback. This is constructed packet and
ticket-path evidence; it does not establish OS-issued keyboard tickets, physical
input, visible UI, IME, accessibility, performance or broad
platform qualification. Historical T255-T258 results remain in
[typed-action validation](validation-typed-actions.md).

Adapted selected dispatch/replay, pending rematch and accepted-action observation
contracts from Zed GPUI `window.rs` at
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0).
