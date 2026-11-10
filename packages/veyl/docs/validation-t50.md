# T50: standalone modifiers and shortcut deadlines

Executed headlessly on Windows x64, 2026-11-10. Checkpoint `86027dc` adds
modifier transport/recognition and timeout policy. The completion increment
adds checked owner-scoped pause/resume and final-release handling below. These
are scoped keyboard/core behaviors, not broad platform or full-port completion.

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
inserting preview metadata. Owner pause and automatic resume are implemented in
the completion increment below.

## Entity release watches and owner pause

`Entity.watch_release(app)` validates the live typed entity and allocates one
bounded app registration. A watch stores copied full entity identity and final
disposal time; it does not retain the entity or store a callback into a tree.
Assignment aliases the watch registration; explicit `cancel` retires only its
matching generation. App/store lifetime preconditions remain. Closing the app
invalidates remaining inline weak registrations.

The app uses a C3 clock function, defaulting to platform ticks, and provides
checked `now()`. Tests inject a deterministic clock. All explicit tree timestamps
and the app clock must share a monotonic millisecond time base. Final entity
disposal records that clock time and invalidates the app. Independent cloned
leases and checked read/update scope pins delay disposal. The regression executes
final-clone release, final scope-pin release, object and watch-slot reuse, stale
cancellation, full registration capacity, foreign apps, thread checks, closed app
rejection and null-clock admission. No release callback or task service is started.

`timeout::set_paused{OwnerType}(&tree, entity, paused, now)` checks a live entity
from the tree's app. One owner can pause an active timeout, preserving its exact
remainder. Another entity cannot resume or replace that pause. Pure untimed input
cannot acquire pause ownership. A real pending advance resets the full duration
while preserving pause; invalid continuation still resolves fallback and replay.
Repeats, raw modifier events and ordinary commits do not extend the timer.

Final owner release is reconciled on the next tree chord wait/status/input/expiry
operation. The resumed deadline starts at recorded disposal time, so delayed
queries do not add extra time. Wait/status queries can reconcile this release
but never deliver actions; expiry/input uses the existing checked routing path.
The release signal does not keep the owner alive, and no background thread or
callback accesses tree storage. Paused timers permit indefinite native poll;
the normal app loop observes invalidation/recomputes its wait interval.

Manual pause/resume and automatic input reconciliation stage resolver changes.
Owner watch registration is admitted before publication. Map/focus/cancel/close
retire the watch; failed dispatch cannot consume its release signal. A regression
fills the watch table, releases the owner, rejects a malformed input map, and
observes that registration capacity remains occupied until a successful query
publishes resume. Tree closure while paused releases its slot before storage is
freed; subsequent entity disposal only updates remaining copied watch records.

Other executed cases include exact preserved remainder, due/zero remainder,
backward clocks, overflow, duplicate pause, wrong/foreign owner, owner clone
lifetime, late release observation, paused advancement, named-map change,
registration-capacity rollback, active-frame rejection, aborted frame retention,
focus cancellation and reused registrations. The headless suite also executes
the existing three intended compile-time ownership rejections with the new core
release module included in the entity fixture.

This is focused evidence for the stated behavior. It does not establish broad
IME/accessibility/performance, other OS execution, hardware-key coverage,
keystroke observer/interceptor callback parity or full GPUI/Kit completion.
