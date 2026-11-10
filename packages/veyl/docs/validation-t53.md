# T53: explicitly owned resource-bearing entity state

Executed headlessly on Windows x64, 2026-11-10. This extends the existing checked
entity lifecycle to explicitly owned state. It does not complete the entity/app
context API, reservations, dependency invalidation or the full port.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially without Windows,
DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes generated ABI/data
checks, five tooling tests, private native fake adapters, both optimized C3 modes
and nine intended compile-time rejections. Final native application/check binaries
are rebuilt with compiler checks. The counter application compiles with an
image-owning entity and an explicit scoped resource clone for rendering.

No real window/input/clipboard or GPU presentation is used. Live review of this
increment and broad IME/accessibility/performance/platform qualification remain
unexecuted. Earlier live review does not qualify these new ownership paths.

## Executed ownership cases

`tests/unit/entity_resources.c3` executes:

- Store adoption clears the caller source without cloning or disposal; null
  source rejection occurs before dereference/publication.
- Entity assignment aliases a lease, while Entity.clone retains the entity
  without cloning its resource state. Context.clone_owned explicitly creates a
  resource lease that can outlive the entity independently.
- Checked reader rejection of replacement/transfer, stale copied context
  rejection, explicit take_state leaving the wrapper's empty state, and later
  replacement of that empty state.
- Replacement publishes new state and disposes old ownership once; a later
  ordinary fault retains that committed replacement and cleans the access scope.
- Exact installed-payload alias adoption rejects through both Store and Context
  APIs before clearing source or publishing another entity.
- Scope pins delay final disposal after the external entity lease is released;
  weak identity is retired before typed state disposal.
- Cleanup reads a surviving global dependency while recursive flush/close and
  app-bound store/entity creation reject. Nested state owning another resource
  entity releases it and restores the cleanup guard.
- Full 64-object storage preserves an unadmitted source/live count. Full 256-lease
  storage rolls back a newly attempted cell without disposing caller ownership;
  the slot can be used after lease capacity returns.
- Full notification storage rejects replacement/take before state/revision/source
  changes. Revision exhaustion preserves source and effect queue; replacement
  succeeds after capacity/exhaustion conditions are removed.

The existing disposable entity-constructor fixture now rejects the copying
constructor with an explicit-adoption diagnostic, rather than stating that owning
state is unimplemented. New fixtures reject copying disposable state through
Entity.read and Context.set. The seven existing resource/global/event/raw-handle
rejections retain their intended scope, for nine fixtures total.

## Contract and boundaries

State declaring `dispose` uses explicit Store.adopt, scoped Context.adopt,
take_state and clone_owned, or a trusted typed adapter. Generic new/read/set do
not copy it. Replacement admits the notification/revision before taking ownership,
then installs new state and synchronously disposes the old value. Final explicit
lease/scope-pin release retires entity identity and disposes the final state.
Disposers are non-fallible conventions; ordinary fault cleanup is exercised, not
panic/unwind recovery.

Resource wrappers must support a valid empty `{}` state and empty disposal.
Adoption/transfer use ordinary C3 value copying internally and explicitly clear
the source. There are no implicit destructors/copy hooks or compiler-enforced
moves. An inline address-anchored registry cannot be moved this way; reference
stable storage with checked handles instead. Nested ownership and borrowed slices
are not inferred or recursively protected. App/store memory must remain alive
and address-stable; this is not a memory-safety or threading guarantee.

The counter adopts its decoded image owner into DemoAssets state, clones that
resource explicitly through a checked read context, and disposes both independent
leases before the image registry closes. The standalone clone remains owned by a
named scoped variable; the render helper receives a borrowed alias to that lease.
Only compilation, not interactive rendering, was verified for this consumer.

Entity reservations, broader app/async contexts and dependency tracking remain
open. The pinned behavior/source mapping is in
[T53 source references](port-map.md#t53-resource-bearing-entity-state).
