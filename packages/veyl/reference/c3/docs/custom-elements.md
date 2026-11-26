# Custom elements

T89 adds a scoped C3 adaptation of GPUI's `Element` phase-state contract, integrated
with frame, Taffy layout, keyed identity and staged paint/input. T92 extends it
with request-time child construction and prepared dynamic elements. Window
contexts, retained view dependencies and accessibility remain separate work.

Import `ui::custom` and select three types at each generic call: element payload,
layout state and prepaint state. `Callbacks{ElementType,LayoutState,PrepaintState}`
contains request, prepaint, paint and an optional measure callback.

| Callback | Input | Successful output |
|---|---|---|
| request | Typed element pointer and checked CustomContext | `Layout{...}` with intrinsic Size and owned layout state |
| measure, optional | Element/layout pointers, checked context and copied logical known/available constraints | Nonnegative finite Size |
| prepaint | Element/layout pointers and checked final-geometry context | Owned prepaint state |
| paint | Element/layout/prepaint pointers and checked paint context | Scoped drawing into staging |

Request runs once per admitted node, including across natural-width and repeated
list layout solves. Native measurement may run several times or not run when
dimensions are already known. Without a measure callback, the requested intrinsic
size is returned. The normal copied Element description supplies dimensions,
constraints, margins, alignment and optional background/action/focus/clip styling.
Custom descriptions accept container styles but reject own text/image,
shaped/editable and tracker fields. Add those as children through the request
callback's scoped builder. See [custom subtrees](dynamic-elements.md#custom-child-construction).

```c3
alias custom=module ui::custom;

custom::Callbacks{Meter,Measured,Prepared} callbacks={
    .request=&request_meter,
    .prepaint=&prepaint_meter,
    .paint=&paint_meter,
    .measure=&measure_meter, // optional
};
el::Node node=custom::adopt{Meter,Measured,Prepared}(
    frame, frame.root()!,
    el::box((el::Key)2,0).height(el::content()).clip().on_click(action),
    &meter, callbacks)!;
```

`adopt` clears the caller's source only after node admission succeeds. Failure
preserves source ownership. Plain payloads without `dispose` can use `add`, which
copies their value; generic copying of disposable payloads is rejected at compile
time. Assignment still aliases any handles contained in a value. There are no
implicit copy hooks or compiler-enforced moves.

Successful callback results transfer their owned phase state into the frame.
State constructed by a callback that returns a fault remains that callback's
cleanup responsibility. The frame disposes admitted prepaint state, layout state
and element payload in reverse order, visiting elements in reverse admission
order, on commit or abort. `dispose` is called only when the relevant type defines
it and that state has been admitted. No panic cleanup guarantee is implied.

`CustomContext.bounds()` and `id()` return copied final geometry/identity during
prepaint and paint. `is_measurement()` reports isolated list sampling. Paint-only
`quad(local_bounds,color)` and `rounded(local_bounds,color,radius,stroke)` translate
local coordinates into the node's world bounds and use the inherited scene clip;
`.clip()` also clips to the leaf itself. Fully clipped leaves skip painting while
retaining normal cleanup. Actions and focus use the ordinary description and the
same committed rectangle as other elements.

Copied contexts validate App/thread, active frame epoch, node, callback serial and
phase on every operation. They expire as the callback returns and remain expired
during disposal. Reentering frame mutation from a callback is rejected. Typed
payload/state pointers are borrowed for the callback and must not be retained;
C3 cannot enforce that convention. These checks do not establish memory safety.

Declared uniform-list decorations can cause additional layout. Custom prepaint
waits until they all provide final geometry, then runs once. A request, measurement,
prepaint or paint fault poisons the frame; retry/commit returns `CUSTOM_FAILED`.
Old committed scene, input and keyed identity remain. Callback effects outside
staged frame data are not rolled back. See [T89 evidence](validation-history.md#validation-t89) and
[T92 subtree evidence](validation-history.md#validation-t92).
