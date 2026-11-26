# Typed physical keybindings

T256 adds `input::typed_bindings`, a companion to the existing bounded physical
keymap/resolver. The original `typed-actions-20261112a` source capture is
identified in [typed actions](typed-actions.md). T259 adds the opt-in
[Window/Host keyboard bridge](typed-keyboard.md); T260 adds
[typed named bindings](typed-named-bindings.md).

`Value` explicitly tags a legacy numeric action or an owned typed action.
`legacy(id)` validates a nonzero numeric ID; `typed(owner)` semantically clones a
typed payload; `adopt(&owner)` transfers after validation and clears the source.
Use `Value.clone`, `take` and `release` explicitly. Equality distinguishes tags,
then compares numeric IDs or concrete typed payload equality.

`Keymap.bind` and `bind_sequence` use physical strokes, numeric contexts and an
explicit repeatable flag. Successful binding clones its action; callers retain
their input value. Equal payload/sequence/context/repeatability is a no-op, while
payload replacement advances map revision even when the private routing slot
stays the same. Routing slots are implementation values, not concrete action
types. `unbind_sequence` and `clear` release affected owners. `Keymap.clone`
semantically clones payloads; `take` transfers and `release` explicitly retires
the map. The companion inherits the bounded physical map capacities.

`bindings_for_action(value)` compares semantic payload equality as well as the
concrete type. Its inspection rows contain keys/context/repeatability/registration
and own no action lease. `action_at(registration)` explicitly clones the action
from the current map; inspection does not freeze that later lookup.

Create a `Resolver` with `resolver(timeout_ms)`, then call `step`, `step_event`,
`expire` or `finish` with the current map and context path. It preserves the
physical resolver's chord, prefix, timeout and replay behavior. Each COMMAND
in the returned owned `Resolution` carries a cloned `Value`; replay rows carry
no action. Use `Resolution.take`/`release` explicitly, and release the resolver
or cancel pending input when finished. `Resolver.take_into` transfers into an
empty caller-owned destination.

Pending input pins its captured map's values. On map edits, actual push/flush
rematches buffered input against the current map, rather than dispatching a stale
saved payload. A rematch cannot extend an existing timeout. A pre-deadline expiry
query or ignored repeat may leave pending input unchanged until a real push/flush;
context changes cancel pending input. Staging protects existing state on clone
failure; semantic clone callbacks run against pinned owners with resolver reentry
rejected.

`tests/unit/typed_bindings.c3` covers owned payload replacement, equality,
inspection, map clone/disposal, pending rematch, timeout/context behavior and
failure cleanup. Focused optimized checks and combined frozen optimized Windows
checked/portable unchecked suites pass; see [validation](validation-typed-actions.md).
Those results describe the original captured slice. New keyboard/named combined
verification is pending. Canonical-name Unbind and accepted typed keystroke
observation now have bounded additive contracts in the documents above.
Logical/layout-aware typed bindings and blanket Keymap/API equivalence remain open.

Adapted selected boxed-clone/equality and pending rematch contracts from Zed
GPUI `keymap/binding.rs`, `key_dispatch.rs` and `window.rs` at
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0). Explicit owners and
runtime lifetime checks replace implicit drops; assignment retains nothing and
C3 does not enforce moves. Main-thread ownership remains the contract.
