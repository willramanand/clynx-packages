# Scoped notifying mutable borrows

`Entity.@as_mut(app; MutableBorrow value)` and the common context facade's
`@as_mut(origin, target; value)` enter a checked exclusive scope. The value is an
expiring non-owning view, not an owning lease or escaping Rust borrow. Copying it
retains nothing. Saved views reject access after scope exit.

The view supplies `app`, `revision`, explicit `entity` clone, `weak_entity`, plain
`read`/`set`, and explicit resource `clone_owned`, `adopt`, `take_state`. Declared
disposable state cannot use copying read/set. There is no public notify, close,
Context getter or raw mutable pointer API. Resource operations preserve the
existing source-alias and cleanup reentry guards.

Edits are silent during the body: revision stays at its entry value. Every
admitted exit—including unchanged state, callback fault and nonlocal ordinary
return—performs one revision increment and one notification operation. Body
defers run first. Edits are not rolled back. Existing App coalescing can combine
multiple notifications into one queued identity/observer wave. Final entity
retirement is a separate invalidation.

Fresh notification/effect capacity is held before mutable access. Nested entity,
event, global, deferred and task work accounts for that hold, so it cannot consume
the exit authority. Existing queued targets reuse their notification slot.
Cleanup performs no new fallible admission after edits. Exclusivity and pins are
released before observer delivery; App.flush remains explicit, with nested
observer work queued for a later wave.

This differs from ordinary `@update`: its Context setters retain their original
notification semantics. It adds no implicit destructor, compiler-enforced move,
shared-thread ownership or memory-safety guarantee. See [evidence](validation-history.md#validation-t150).
