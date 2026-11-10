# T50 in progress: standalone modifiers and shortcut deadlines

Headless Windows x64 checkpoint, 2026-11-10. T50 remains active: owner-scoped
timeout pause/resume and release handling have not been implemented. This
checkpoint adds native modifier snapshots, portable tap recognition, checked
tree integration and explicit timeout policy/status.

`tools/check-portable.ps1` passes with checked and unchecked optimized builds.
`tools/check.ps1 -Headless` executes generated bindings/fixtures, five tooling
tests, native fake adapters, both C3 modes and three compile-fail ownership
fixtures. Final native binaries are checked. No real window, physical keyboard
input, layout switch, GPU presentation or clipboard access is used here.

## Modifier transport and recognition

Private Windows helpers copy aggregate Shift/Control/Alt/Super and Caps Lock
state, suppress duplicate snapshots and explicitly publish baseline sync on
focus return. Eleven standard left/right/generic modifier virtual keys enter
the modifier-change path; they do not enter ToUnicodeEx preview or ticket
ownership. Reserved system shortcuts keep native processing and first publish
sync so their otherwise unseen key cannot leave a standalone Alt tap armed.
These native window branches are compiled; real message/window execution
remains unreviewed. Caps Lock keeps its existing named-key path as well as state
notification, an explicit C3 compatibility behavior.

The fake native API executes 32 modifier/Caps combinations, aggregate Win-side
release, duplicate suppression, explicit sync, reserved-key classification,
atomic malformed-state rejection and absence of text/tickets. Public
normalization exposes a Caps Lock bool rather than the private tagged scalar
payload, with bounds checked before boolean conversion. C/C3 event constants
remain independently verified; private packet structure sizes are unchanged.

Portable checks cover every nonzero combination of five modifier bits. A clean
single modifier is recognized only when released to zero. Presses, duplicate
snapshots, multiple modifiers, other key input, Caps changes, direct nonzero
state switches and lifecycle reconciliation do not generate a tap. Pointer
press/wheel also suppress a tap in this C3 policy. The Function bit is exercised
synthetically only; Windows hardware Fn capture is not implemented or claimed.

Tree checks execute contextual logical standalone dispatch, ordinary modified
shortcuts without a second tap, focus baseline suppression, explicit tap
interception, printable-prefix completion and checked action routes. Consumed
modifiers preserve pending input and its deadline. Mismatches return copied
recognized retry input so a raw release never needs recognition twice. Callers
must use `retry_input` when `has_retry_input` accompanies `retry`; the demo does.
Failed dispatch preserves tracker state and caller output. `Tree.modifier_state`
reports the state maintained by the chord event pipeline; raw `Tree.dispatch`
does not itself perform standalone binding recognition.

## Timeout policy

Legacy ALWAYS remains the default. Opt-in NEEDED starts a timer for an ambiguous
exact fallback, a nonempty pending text preview when the target accepts text, or a lone
standalone modifier prefix. Pure prefixes can wait indefinitely. Once required,
the timer remains required and resets on a real pending advance; repeats and
raw/intercepted modifier changes do not extend it. The demo selects NEEDED.

Copied status distinguishes absent timeout from zero remaining time. Tests
reject empty preview metadata as a text-triggered timeout and execute untimed prefixes across elapsed time, later text-triggered timers,
fallback ordering, advancement/reset, repeat preservation, modifier timeout,
policy-change retirement, unknown policies, backward clocks and deadline
overflow. The native DirectWrite field regression executes focused editable
text acceptance through the tree and returns an owned literal on expiry without
inserting preview metadata. Owner pause, automatic resume on release and related
upstream lifecycle behavior remain outstanding.

This is focused evidence for the stated behavior. It does not establish broad
IME/accessibility/performance, other OS execution, hardware-key coverage,
keystroke observer/interceptor callback parity or full GPUI/Kit completion.
