# Generic element listeners

This portable C3 layer adapts selected GPUI `elements/div.rs` and `window.rs`
listener behavior from Zed revision
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0). It does not install
native input hooks. Events come through the existing checked input route.

Initialize an address-stable `input::listeners::Registry` with its owning App.
`capture::adopt{Model,Payload}` adopts a payload and a checked weak model target;
`bind` accepts non-disposable values, and `bind_clone` explicitly clones owned
payloads. The source is cleared only after successful publication. A `Listener`
supports explicit `clone`, `take`, `release`, `downgrade` and weak `upgrade`.
Assignment aliases a lease. Registry and target Store/App headers must outlive
their owner/weak metadata; these conventions do not provide memory safety or
implicit retention. Registry close rejects live owners and active callbacks.

`Element.listen(listener)` borrows a descriptor until admission. A frame clones
each admitted listener, keeps committed owners through failed renders, and drops
the previous owners after successful publication. Owned dynamic descriptions
also clone their descriptors. Limits are eight descriptors per element, 64
elements, and the existing registry's 64 resources/256 simultaneous owner leases;
staging and callback pins count toward that owner limit. A listener-bearing cached
view uses the normal render path (`CacheSkip.UNSUPPORTED`). Plain cached children
still carry copied paths for ancestor key handlers.

Callbacks receive a typed scoped payload View, a checked writable model Context,
a copied Event, and scoped Control. `stop_propagation`, `propagate`, and sticky
`prevent_default` act on the current route. Copied scopes expire after the callback.
The callback's weak target is upgraded and pinned only during delivery; expired
targets are skipped. Overlapping model borrows fail with the existing checked
borrow fault. Dispatch holds a Tree reentry guard and retained Window update scope:
rebuild, close, removal, and recursive dispatch reject before storage is retired.
Callback effects already performed on models remain effects if a later handler
faults; owner/scope/default-token cleanup still runs.

Mouse capture follows actual paint registration order; mouse bubble reverses
it. Normal hitboxes do not occlude lower hitboxes. Hit tests use committed clipped
bounds, including deferred paint order. Key capture follows focused ancestry from
root to leaf and bubble follows leaf to root; raw key listeners on one node stay
in declaration order. Generic clicks preserve source DOWN-button selection even
when UP has a different button, grouped same-element click delivery, release-
outside clearing, unmodified Enter/Space activation, and focus-generation ABA
checks. The focused keyboard click group precedes that element's raw bubble key
listeners, as `paint_mouse_listeners` precedes `paint_keyboard_listeners` in the
pinned source. C3 uses its current checked focused ElementId for key activation;
it does not recreate Rust focus-handle/frame-arena lifetimes. Existing fixed
`on_click(Action)` primary-release isolation remains unchanged.

`Tree.dispatch_event` / `AnyWindowHandle.dispatch_event` return an `EventResult`
with action, propagation/default flags, consumed status, and a copied
`DefaultToken`. Existing `.dispatch` returns just the action. Generic interception
runs before legacy Action/editor defaults; gating all those defaults on stop or
prevent is an explicit C3 adaptation. To edit a focused field after listener
routing, pass `result.token` as the final `Controller.dispatch` argument (after
clipboard), or retrieve it explicitly with `Tree.default_token()`. A missing
token faults only when listeners are installed. It is one-use, tied to Tree,
committed epoch and dispatch serial, and expires on the next dispatch, frame
build/publication, callback fault, cancel, or close. Consecutive identical events
are distinct. No stored event-value matching silently suppresses future events.
`Tree.cancel_default(token)` explicitly abandons an editor default. Callers still
resolve native key tickets through the existing Host decision API using the
copied result; this module does not change Host policy.

Direct low-level `Tree.pointer`/`key`/binding/chord calls remain separate existing
pipelines. Use the event front door to run generic listeners. This is a bounded
facade, not complete GPUI event parity: outside-hitbox listeners, occluding mouse
hitbox styles, touch/pressure/gesture/drag/file-drop events, typed IME/text listener
families, named action/key interceptors and exact Rust focus-frame reuse are not
implemented here. Existing editor composition/default routing remains available.
