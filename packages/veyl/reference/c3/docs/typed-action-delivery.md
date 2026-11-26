# Typed action delivery

T255 adds selected typed App and Window delivery to the immutable action values
in [typed actions](typed-actions.md). This document describes the stable
`typed-actions-20261112a` source capture named there. Subsequent worktree native
keyboard bridge changes are described in [typed keyboard](typed-keyboard.md).

`gpui::typed_app_action::on_typed_action{CaptureType}` registers a concrete action
type and checked App-owned capture; disposable captures use `adopt`. App callbacks
receive a scoped `ActionView`, event/capture views and propagation control.
`App.dispatch_global_typed_action(owner)` delivers synchronously with a private
pin, preserving the original action through caller release or self-cancellation.
App-only listeners run newest first and propagate by default. Their event has no
fabricated Window. Nested global dispatch rejects with `APP_ACTION_BUSY`.

`App.dispatch_typed_action(owner)` selects the native-active Window at request
time, or uses App-only delivery when no Window is active. An active Window
admission/update failure does not redirect to globals. `is_typed_action_available`
checks the active committed typed route OR typed globals, including when Window
inspection fails. `has_global_typed_action` checks globals directly. Ambient
Window contexts and Tree activation flags do not determine native activation.
Foreign-App action owners reject before admission.

Window declarations use `on_typed_action(typeid)` on elements and
`ui::window::typed_actions{ModelType,CaptureType}` for the checked model consumer.
A Window may have independent numeric and typed consumers. Their binding tags
and generations prevent stale or wrongly tagged cancellation from cancelling the
other consumer. Typed callbacks borrow an `ActionView`; concrete downcast checks
the payload type. Views and dispatch/capture/control authority expire at callback
exit, while explicit owned clones may survive it.

`Context.dispatch_typed_action(owner)` and the Window-handle equivalent perform a
semantic payload clone before deferred admission. The caller retains its owner.
`adopt_typed_action(&owner)` transfers only after successful admission and leaves
the source intact on failure. Both capture the Window generation and weak focus
identity at request time. Delivery routes through the committed tree using that
captured identity; listener/model access is checked. Window bubbling consumes by
default, with explicit `propagate()` continuing to ancestors and typed App globals.
A removed Window generation cancels both the Window route and its App bubble.
Callback errors and cancellation release request ownership through explicit
cleanup; they do not make escaped borrowed views valid.

Queued payloads remain explicit App resources. App close rejects while queued
action owners remain, before tearing down the App catalog. Drain them with
`flush()` or explicitly retire them with `discard_deferred()` before closing.
Release action owners and cancel bindings/subscriptions explicitly. Assignment
does not retain; C3 does not enforce moves. Keep App storage stable and alive
through every checked use. Checks remain enabled in optimized builds; these
conventions establish neither memory safety nor OS sandboxing.

`tests/unit/action_delivery.c3` covers scoped downcast failures, self-cancellation,
callback failure cleanup, request-time native selection, failed admission,
Window removal, queued close/discard and numeric/typed coexistence. Focused O0/O1
and combined frozen optimized Windows checked/portable unchecked suites pass;
see [validation](validation-typed-actions.md). These results cover the original
capture. T259 adds opt-in native consumer transport and typed accepted-action
reports; its combined frozen verification is pending.

Adapted selected contracts: Zed GPUI `app.rs` action dispatch/global listeners and
`window.rs` deferred focus-captured dispatch at
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0). Explicit checked owners,
callbacks and deferred capture replace Rust trait-object and borrow lifetimes.
Full Action/Keymap API closure, logical/layout-aware typed input and remaining
native backends remain separate work. T260's [named bindings](typed-named-bindings.md)
provide canonical-name controls and owned physical resolution.
