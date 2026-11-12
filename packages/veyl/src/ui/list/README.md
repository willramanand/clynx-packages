# Bounded core list state and viewport services

The measurement index and retained variable lists adapt pinned GPUI
`elements/list.rs` at Zed commit `f0d896f2c18a543335eb155f729d36b624695591`,
Apache-2.0. Source methods are split between explicit C3 owners: `ui::list::State`
owns item identities/cache and optional callbacks; each `ScrollHandle` owns one
viewport, queued scroll intent, copied committed geometry and drag state. No Kit
scrollbar widget or OS service is involved.

`State.set_scroll_handler(ScrollHandler*)` and
`set_item_measurement_readiness(ReadinessHandler*)` adopt the supplied lease only
on success. Replacements and explicit clear release the previous owner. Handler
owners live in the resource header, outside copied measurement banks. A separate
App-affine `ui::list::callbacks::Registry` creates scoped typed captures through
`capture::adopt_scroll/adopt_readiness`, or nonowning `bind_*`/explicit cloning
`bind_*_clone`. Registry/handlers support checked close, clone, take, release and
weak upgrades; no assignment retains and no implicit destruction/move is claimed.
Registries and weak-reference headers must retain their documented C3 lifetimes.

Scroll delivery upgrades its typed weak entity for one checked update; expiry
skips delivery. Readiness upgrades for a read-only entity context; expiry is false.
Readiness payload mutation also rejects. The stored predicate and explicit
`Frame.variable_row_ready` gate must both be true. Callbacks must give consistent
answers during a frame; existing visible/sample checks reject contradictions.
Borrow conflicts and callback faults propagate, and scoped payload views expire
on every exit. Delivery pins owners, guards source mutation/replacement and
Tree rebuild/close/reentry, and cleans up on faults. Ordinary extra lease release
leaves the explicitly pinned delivery owner live; registry close and source unsubscribe remain
guarded. There is no native callback or retained raw model pointer.

Wheel callbacks run after the entire numeric/resource chain passes admission and
the valid offsets/dirty state commit. A callback fault preserves that committed
mutation and unwinds remaining deliveries. Generic listener prevention runs first
and suppresses the real default scroll and callback. Reset drops stale wheel
movement/callbacks until repaint. Zero vertical delta does not deliver; a nonzero
saturated delta still delivers. Programmatic and scrollbar requests do not emit a
wheel callback. The actual pinned implementation passes the **pre-scroll painted
range** and **total item count**, despite the public comments saying otherwise.
Its Height/Bias::Left range arithmetic is preserved, including a possible end
cursor of `count+1`; callers must not treat that as item access authority.

Source-style viewport authoring is on `ScrollHandle`:

- `list_scroll_to(Position)`, `list_scroll_by(distance)`, `list_scroll_to_end()`
  use positive logical distances. Indexes at/past count become the end sentinel.
  Requests are explicit pending C3 intent; a successful frame publishes visual
  geometry. First-bind requests resolve their count clamp at layout. Before a
  viewport has bound a model, model-dependent queries return `SCROLL_NOT_BOUND`.
  Bound ordinary/uniform containers reject list-only requests; an incompatible
  first binding resolves a pending request with `NOT_VARIABLE_LIST` in its
  checked error snapshot and does not substitute another scroll operation.
- `scrollbar_drag_started/ended`, `is_scrollbar_dragging`,
  `set_offset_from_scrollbar`, `max_offset_for_scrollbar` and
  `scroll_px_offset_for_scrollbar` use the source scrollbar convention: current
  offset has negative y, maximum has positive y, x is unused. Drag freezes the
  measured content height while viewport size remains live. Reset revokes that
  freeze immediately. Reaching within one pixel of the frozen bottom resumes
  tail following against the live content, including growth during the drag.
- `list_logical_scroll_top`, `list_viewport_bounds`, `is_scrolled_to_end`,
  `bounds_for_list_item`, `item_is_above_viewport` and `item_is_below_viewport`
  expose copied source query behavior. `ListBool.known`/`ListBounds.present`
  distinguish source absence from typed lifetime/numeric faults. Unknown total
  height or non-scrollable content gives unknown end status; zero-height
  viewports still give definitive relative answers when layout is known.

These source queries use the last committed outer viewport/padding and a checked
temporary weak upgrade of the current measurement state, so remeasure/reset are
visible immediately. They deliberately preserve measured-only item bounds and
source query arithmetic (horizontal padding, no added vertical padding/bottom
shift), rather than substituting hit boxes. Existing `child_bounds`, offsets,
visible-item and stale-layout policies remain distinct. Positive finite bounded
Position offsets and finite scrollbar points are explicit strict C3 admission.
The weak association adds no retained State owner. New source queries reject a
dead/closed model; legacy copied scroll geometry retains its existing lifetime.

Runtime thread/anchor/generation/ownership checks remain ordinary optimized code.
No memory-safety, Rust lifetime, Arc/Send, implicit destructor, native platform or
accessibility qualification claim follows from this facade.
