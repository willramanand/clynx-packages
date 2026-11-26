# Typed named bindings

T260 adds `input::typed_named_bindings`, an owned companion to the bounded named
physical keymap. `BindingSpec` carries a typed-or-legacy `Value`, condition,
source and repeatability. `NamedKeymap.add_binding` and `replace_at` semantically
clone the payload; callers retain their values. `replace_at` publishes one revision
change and gives the replacement newest registration precedence. Conditions use
the existing named-context parser and depth/source/registration ordering.

`add_unbind(keys, canonical_name, condition, source)` targets the registered
canonical action name across unequal payloads of that type; it does not use
payload equality or display labels. `add_no_action` suppresses matching input
independently of action identity. Existing condition coverage rules determine
whether a later control hides an earlier binding. `bindings_for_action(value,
out*)` compares concrete type and semantic payload equality, then excludes
bindings hidden by covering later Unbind/NO_ACTION controls. Its copied inspection
rows own no action lease. `action_at(registration)` explicitly clones the current
action; inspection does not freeze that later lookup.

`resolve(full_scope_path*, out*)` produces an owned `ResolvedKeymap` containing
a physical typed `map`, numeric `contexts`, copied full `scopes`, source revision
and source identity. Resolution expands canonical-name Unbind controls to active
payload slots; a nonmatching name remains a prefix control without an invented
owner. Both source and ordered resolved output have a 64-entry bound. Expansion
can exceed that bound even when source rules fit; failure leaves output empty and
source intact. Payload clone failure has the same staged cleanup contract.

Owning `NamedKeymap` storage must remain address-stable. Its checked anchor rejects
plain assigned copies, including maps containing only controls. Use explicit
`clone(out*)`, `take_into(out*)`, `release()`, `remove_at` and `clear`; destinations
must be empty. Clone obtains a fresh monotonic map identity, while take reanchors
the destination. `ResolvedKeymap.validate(source*, full_scope_path*)` checks
source address, identity, revision and the entire scope path, detecting stale
resolution even after same-address release/recreation with a coincident revision.
The source must remain valid storage while validating it. A resolved map owns its
cloned actions independently; use its `take_into(out*)` and `release()` explicitly.

Callers resolve to the owned physical typed map and matching contexts before
using the typed resolver. Direct Window attachment of this ordered result remains
separate from the physical/numeric-context opt-in [keyboard bridge](typed-keyboard.md).
Logical/layout-aware typed keybinding parsing, automatic named-map attachment and
blanket upstream Keymap equivalence remain open. No assignment retains ownership,
compiler-enforced moves, memory safety or OS sandboxing are claimed. Main-thread
and runtime lifetime checks remain enabled in optimized builds.

Focused O0/O1 named ownership/identity and combined frozen optimized Windows
checked/portable unchecked checks pass; see [validation](validation-typed-keyboard.md).
This does not qualify actual
OS input, visible UI, IME, accessibility, performance or remaining platforms.

Adapted selected canonical-name Unbind, semantic action inspection and named
precedence contracts from Zed GPUI `keymap.rs` and boxed clone from
`keymap/binding.rs` at `f0d896f2c18a543335eb155f729d36b624695591`
(Apache-2.0), using explicit C3 owners and bounded physical input.
