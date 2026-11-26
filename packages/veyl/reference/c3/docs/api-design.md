# API design

## Path geometry and painting (T95)

`ui::path` exposes copied fill/stroke builders, curves/transforms and immutable
Path/WeakPath owners over pinned private Lyon tessellation. Scene/custom painting
preflights clipped triangle instances atomically. Canonical top-left edge
ownership avoids double alpha at shared edges in the CPU reference. The actual
WGSL/pipeline validates on a headless device. Binary edges, SVG arcs/dashes and
full canvas/material behavior remain; see [path API](paths.md) and
[T95 evidence](validation-history.md#validation-t95).

## Native desktop Host (T94)

`gpui::desktop::Host` owns native renderer attachments for retained shared windows.
It opens roots with rollback, polls fair routed batches, preserves per-window
key decisions and separates dirty scene rebuilds from pending presentation. The
private driver keeps platform/wgpu state behind portable values and copied
identities. Closed registry tombstones stay in address-stable Host storage. See
[desktop API](desktop-windows.md) and [T94 evidence](validation-history.md#validation-t94). Real
Windows and the two-window example compile; live native/GPU review remains open.

## Retained shared windows (T93)

`ui::windows::Registry` owns root AnyViews and independent UI trees. Copied window
handles are nonowning, with checked App/registry/generation/type access. Typed
`ui::window::WindowHandle{Model}` opens scoped root reads/updates. Explicit root
replacement/removal disposes owners while retiring identity authority. Rendered
entity/global reads become commit-only per-window dependencies; matching changes
schedule redraw without retaining those models. See [window API](windows.md) and
[T93 evidence](validation-history.md#validation-t93). T94 connects native renderer/pump ownership to this
shared lifecycle; full Window facade, live review and per-view caches remain open.

## Dynamic elements and custom subtrees (T92)

Prepared `ui::dynamic::AnyElement` owns copied descriptions and explicit resource
snapshots for built-ins, components, custom payloads and typed/erased views.
Checked typed mutation scopes provide plain reads and explicit owned clone/adopt/
take; one-shot attach consumes the prepared owner. Custom request callbacks build
scoped subtrees through the existing native layout/phase pipeline. See
[dynamic element API](dynamic-elements.md) and [T92 evidence](validation-history.md#validation-t92).
Independent manual element phases/root operations and retained Window dependencies
remain open.

## Dynamic views (T91)

`ui::views::{Registry,AnyView,AnyWeakView}` stores heterogeneous entity-backed
views behind private typed operations. Generic `ui::view` erase/erase_clone/
erase_weak and checked clone_typed/downcast/downcast_entity convert ownership
explicitly. Separate strong and weak metadata controls let an erased weak view
upgrade after erased strong wrappers expire if another entity owner remains,
without retaining the model. Type/identity and moved/foreign registry guards stay
active unchecked. See [AnyView API](any-views.md) and [T91 evidence](validation-history.md#validation-t91).
Cached/reactive Window boundaries remain open. T92 adds prepared AnyElement.

## Components and typed views (T90)

`ui::component` builds a scoped subtree from a consumed owned payload or plain
value. `ui::view::View{Type}` pairs an explicit entity lease with a checked model
render callback; clone/take/release and weak upgrades preserve the existing
ownership conventions. Root admission precedes renderer execution. Nested
ComposeContext scopes confine construction to the current subtree; callback
faults poison staging and preserve prior committed UI. Exact component-type and
entity namespaces distinguish model replacement from ordinary rebuilds.
See [composition API](composition.md) and [T90 evidence](validation-history.md#validation-t90).
This is eager uncached construction. T91 adds dynamic AnyView and T92 adds
prepared AnyElement. Retained window/cache/dependency integration remains.

## Custom leaf elements (T89)

`ui::custom` adapts the typed request-layout/prepaint/paint state relationship into
frame-owned leaf payloads with explicit adoption and checked callback contexts.
Optional native measurement uses the same Taffy engine as built-in elements.
Local quad/rounded paint stays in staging and shares inherited clipping; failed
callbacks poison the frame and preserve prior committed scene/input. Reverse
cleanup releases each admitted phase state and payload exactly once. Plain
payloads may use generic value `add`; disposable payloads require `adopt`.
See [custom element API](custom-elements.md) and [T89 evidence](validation-history.md#validation-t89).
T90 adds typed eager view/component composition; T92 adds scoped custom child
graphs and prepared AnyElement. Full window contexts remain.

## Production layout engine (T86–T88)

`ui::layout::Registry` is address-stable and bound to an App/thread. `create()`
returns an explicitly leased `Engine`; clone creates another lease, assignment
aliases one, take clears its source, release retires it, and `WeakEngine.upgrade`
checks lifetime. The registry must outlive all handles and rejects close while
owners remain. The App must outlive the registry.

`Engine.request(style, children)` copies a style and child IDs after validating
that every child belongs to this engine/epoch and has no parent. Children are
requested before parents. `request_measured(style)` creates a measured leaf.
The returned `LayoutId` is nonowning; engine identity, clear epoch and index are
checked whenever it is used. Clear retires the previous IDs even when indices
are reused. Set-style admits the whole value before mutation and invalidates
previous geometry. T87 adds the layout fields consumed by pinned GPUI's adapter:
dimensions/min/max/basis/aspect, signed margins/insets, per-edge padding/strokes,
wrap/alignment/overflow and grid tracks/placement. See
[layout styles and device pixels](layout-style.md) for field types and bounds.
`flex_style()` supplies shrink 1; a zeroed C3 Style has shrink 0. The registry has
64 engine objects and 256 leases; each engine admits 4096 nodes and depth 256.
Capacity faults preserve accepted state. These are not performance claims.

`Engine.compute(root, available)` computes an unparented root without measured
leaves. `ui::layout::measured::compute{ContextType}` instead borrows typed context
and a fallible callback for this solve. The callback receives a checked LayoutId
and copied known/available dimensions. Only measured leaves call user code;
ordinary intrinsic leaves are handled internally. The callback/context are never
retained. Mutation and release reject `LAYOUT_BUSY` during solve. Read-only
queries can observe previously committed geometry, never a partial candidate.
Caller callback side effects are not rolled back.

```c3
ly::Registry registry; registry.init(app)!;
defer registry.close()!!;
ly::Engine engine=registry.create()!;
defer engine.release()!!;
ly::LayoutId child=engine.request({.width=ly::pixels(80),.height=ly::pixels(20)})!;
ly::LayoutId[1] children={child};
ly::LayoutId root=engine.request({.padding=4},children[..])!;
engine.stretch_auto_size_to_fill(root,{200,100})!;
engine.compute(root,{ly::definite(200),ly::definite(100)})!;
ly::Bounds bounds=engine.bounds(child)!;
```

`stretch_auto_size_to_fill` resolves only auto dimensions and preserves explicit
ones. Bounds are finite logical values. T87 defaults to device-space authored,
measurement and absolute-edge snapping, then derives relative bounds from final
absolute positions. Raw device origins are accumulated before snapping so child
positions never inherit rounded parent errors. `LayoutOptions` defaults to
scale 1, rem size 16 and snap enabled; explicit snap=false is a comparison mode.
All selected rectangles publish together only after the whole solve succeeds.
Failed recompute preserves prior valid geometry; model edits make it stale until
successful recompute. Independent roots retain geometry at the same model
revision. Windows and portable CPU checks select the private Taffy adapter.
T88 makes it the default for element text/image layout, mixed containers, list
viewports/rows and natural-width samples; Tree owns and explicitly releases its
engine and registry. Native bounds feed staged input/scene publication at 1x.
Full window DPI integration and live qualification remain. See
[T88 validation](validation-history.md#validation-t88),
[T86 validation](validation-history.md#validation-t86) and [T87 validation](validation-history.md#validation-t87).

`ui::layout` now defines copied `AvailableSpace`/`SpaceSize`, `KnownDimension`/
`KnownSize`, `Measurement` and `Size` values. Helpers select definite, min-content
and max-content space. Known zero is distinct from unknown. Validation rejects
nonfinite values, negative known/result sizes, invalid enum ordinals and nonzero payloads for
unknown/indefinite variants, including unchecked builds. Definite available space
is finite signed; T87 fixes the earlier guard after an oversized-padding
regression demonstrated legitimate negative content constraints. T85's private bridge
borrows a typed C3 context for synchronous fallible measurement; first failure
stops user callbacks and preserves geometry output. Caller callback side effects
are not rolled back, and the callback/context cannot be retained by the bridge.
The T88 frame adapter preflights text/images and borrows copied frame state only
for the solve. Rich/custom-element/window text services remain incomplete. See
[T85 validation](validation-history.md#validation-t85).

The [first pinned API audit](api-audit.md) records the remaining context,
custom-element/view and layout contracts. The production engine preserves C3
runtime lifetime checks and private ABI separation. Default frame integration
now preserves transactional publication and list model staging; custom elements,
entity-backed views, retained dependency capture and window integration remain.

The public language is C3. Use modules, typed generics, hygienic trailing-body
macros, optionals/faults, slices, distinct IDs and explicit allocator ownership.
Use compile-time constraints to reject invalid type shapes. Runtime checks must
protect stale handles even when contracts are compiled out.

## Ownership model

`Owner{T}` is a checked ownership lease, not a C++ smart pointer. Assignment copies
the token and therefore aliases the same lease. `clone()` creates a new independent
lease and increments the resource count. `take(&source)` transfers a token and
zeros that source. `release()` retires the lease, zeros that variable, and destroys
the payload only after the last independent lease disappears. Releasing an alias
returns an error rather than touching freed memory. Lease and object generations
prevent slot reuse from reviving stale handles. A registry identity rejects
accidental cross-registry token use, and an address anchor detects a copied
active registry. Tokens are validated before payload access; the registry pointer
itself must remain valid under the lifetime precondition below.

`Weak{T}` contains a registry/slot/generation identity. `upgrade()` returns a new
owned lease or a stale-reference fault. Weak handles do not own the registry. The
registry must outlive every handle, stays at a stable address, and is confined to
the UI thread. Arbitrary raw-pointer escapes and copies of the registry itself
remain outside this guarantee; this is not Rust-equivalent memory safety.
The prototype bounds each registry to 64 payloads and 256 independent leases;
capacity failures are explicit. Failed adoption leaves the value owned by its
caller. For disposable resources, `write()` is rejected at compile time: resource
replacement needs an explicit API that accounts for the previous resource.
`read()` likewise rejects disposable payloads so callers cannot accidentally copy
an owning native pointer through the ordinary state API. Typed resource adapters
use a private validated accessor; C3's explicit `import @public` override remains
an intentional escape hatch, not a security boundary.

```c3
import ownership::lease;

struct Counter { uint clicks; }
alias Entities = lease::Registry{Counter};
alias Entity = lease::Owner{Counter};

fn void example()
{
    Entities entities; // address-stable until after all handles are released
    Entity counter = entities.new({ .clicks = 0 })!!;
    defer counter.release()!!;
    Entity another_owner = counter.clone()!!;
    defer another_owner.release()!!;
    lease::Weak{Counter} weak = counter.downgrade()!!;
    Entity temporary = weak.upgrade()!!;
    defer temporary.release()!!;
    Counter value = counter.read()!!;
    value.clicks++;
    counter.write(value)!!;
}
```

Use `defer owner.release()!!` or a scoped trailing-body macro. C3 deliberately has
no implicit constructors/destructors, assignment hooks or compiler-enforced moves.
Do not advertise transparent RAII, automatic reference counting on assignment,
non-escaping borrows or compile-time thread safety. Panic/process termination does
not run normal deferred cleanup. Long-lived UI callbacks should capture weak
entity IDs and be retired with their subscriptions. Arc/shared cross-thread state
is deferred until an actual worker boundary needs it.

## GPU API

Raw ABI and pinned C descriptors stay private. Public APIs accept C3 slices and
value descriptors and return typed errors. Resource families should gain typed
owners using the native AddRef/Release functions, without a second hidden refcount
for the same lease. Distinguish releasing a handle from destroying a GPU resource.
Do not let mapped bytes outlive their mapping scope or let a frame texture escape
its acquired frame. These are next-layer APIs, not yet implemented promises.

The renderer owns stable heap state containing its device/surface/pipeline/buffer
internals. All GPU descriptor construction and calls now run in C3 through a
generated private raw module. A frame scope releases acquired textures, views,
encoders, passes and command buffers on every regular exit. The shader module
has its own initialization scope; partial setup uses fault-exit cleanup. The
Win32 window is destroyed after the surface/device are retired.

The error callback only updates an atomic mailbox. UI and lease operations stay
on the UI thread. Adapter/device callback behavior is pinned to this backend's
synchronous implementation; its declared WaitAny export is unimplemented and
excluded. A backend upgrade must recheck callback completion/lifetime behavior.
Wrong-thread draw/poll/query returns a fault. Final destruction on a wrong thread
aborts rather than silently leaking; callers must uphold the main-thread lifetime
precondition. There is no cross-thread ownership guarantee.

Raw handles and enums are distinct types. Descriptor defaults come from header
INIT macros, with independent field comparisons against C. These bindings cover
the renderer's transitive API, not every WebGPU function. Generation rejects
changed headers and known unimplemented native exports. The public scene still
contains quads, so UI code does not depend on wgpu descriptor layout.

## GPUI adaptation

Retain application state; construct transient elements per invalidated frame.
Keep layout, hit testing and painting distinct. Use typed entities/context access
before general dynamic dispatch. Prefer value descriptors/fluent methods and
small compile-time macros over recreating Rust traits mechanically. Callbacks
execute on the UI thread. Entity notifications are delivered through an explicit
flush after access scopes exit.

No universal smart-pointer or reflection framework before concrete use. Grow
generics/constraints/interfaces when they simplify actual renderer/entity APIs.

### Typed entities and access scopes

`gpui::App` owns scope validation, pending notifications and subscriptions.
`entity::Store{T}` owns stable cells for one value or explicitly adopted resource type. Initialize the app
first, initialize each store against it, then create `Entity{T}` handles. Release
entities, close stores, and close the app in reverse order. App and stores must
stay at their initialized addresses and outlive every token, including weak
handles, copied contexts and subscriptions. A copied app/store is rejected at
runtime; this cannot validate a pointer after its containing memory is freed.

Entity assignment aliases a lease; use `clone`, `take`, `release`, `downgrade` and
weak `upgrade` explicitly. An access scope takes an independent lease, so releasing
the external owner inside that scope cannot destroy the active state. Nested
reads are permitted; a writer excludes all other reads/writers of that entity.
Access to a different entity can nest. Wrong app/thread, expired leases and copied
contexts used after scope exit return faults even with compiler safety disabled.

For types without `dispose`, `Entity.read(app)` and `Context.read()` return value copies. `@read` and `@update`
expose a checked context through a trailing-body macro. `Context.set(value)` is
available only in an update scope and automatically queues a notification before
committing the value. `notify()` queues one without replacement. Revisions advance
per successful set/notify; repeated notifications coalesce until a flush. Failed
queue admission leaves the value/revision unchanged. An error after a successful
write keeps that write and notification; access scopes are not transactions.

```c3
import gpui, gpui::entity;
struct Counter { uint clicks; }
alias Counters = entity::Store{Counter};
alias CounterEntity = entity::Entity{Counter};
alias CounterContext = entity::Context{Counter};

fn void? example()
{
    gpui::App app;
    app.init()!;
    defer app.close()!!;
    Counters counters;
    counters.init(&app)!;
    defer counters.close()!!;
    CounterEntity counter = counters.new({})!;
    defer counter.release()!!;
    counter.@update(&app; CounterContext context)
    {
        Counter state = context.read()!;
        state.clicks++;
        context.set(state)!;
    }!;
    (void)app.flush()!;
}
```

`Store.new`, `Context.set`, and copying read operations reject `T.dispose`.
Resource-bearing state instead uses explicit adoption and checked typed access,
described below. Pointer fields and shallow copies do not gain borrow protection.
No raw state pointer is returned by the normal entity API. Struct internals and
C3's explicit privacy override are implementation escape hatches, not a security
boundary.

### Explicit resource-bearing entity state

`Store.adopt(&source)` creates an entity from an explicitly transferred state and
clears source only after successful storage/lease admission. `Context.adopt`
requires a writer scope, admits notification/revision first, installs the new
state, clears source and disposes the previous state. `Context.take_state()`
admits notification first, transfers the state out and replaces it with `{}`.
Resource wrappers must define a valid empty state and tolerate empty disposal.
Rejected operations preserve caller ownership and the installed state.

`Context.clone_owned()` invokes the state's explicit `clone` operation inside a
checked read/update scope. It creates an independent resource value according to
that operation. `Entity.clone()` instead retains the same entity with a new lease;
it never clones its state. Generic read/set operations remain compile-time
rejections for disposable types, including copying reads through a WeakEntity.
Typed adapters may use private `scoped_data` for checked operations on particular
fields; they must admit notifications before their own fallible mutations.

Final entity lease release disposes its state through the explicit ownership
registry. A checked scope's pin delays this until its scope cleanup releases the
last lease. Weak identity retires before typed state disposal. Cleanup can read
surviving app dependencies and release owned dependencies, while app-bound
creation/mutation and recursive flush/close reject. Already committed replacement
or transfer persists on a subsequent ordinary fault; scope guards still retire.

These are explicit main-thread ownership conventions. State transfer performs
ordinary C3 value copies internally; assignment never retains and moves are not
compiler-enforced. Do not adopt an address-anchored inline registry whose self
pointers would refer to the source address; use checked handles to stable storage.
Nested fields/slices are not recursively checked for ownership, and the convention
does not prove memory safety. See [T53 validation](validation-history.md#validation-t53).

### Entity reservations and construction identity

`Store.reserve()` allocates a typed entity identity and one explicit reservation
lease before installing any state. `Reservation.id()` returns that full identity.
The reservation consumes an object slot and keeps its store/app alive under their
existing lifetime preconditions. Use explicit `take` or `cancel`; assignment
aliases its lease and does not retain.

`Store.insert(&reservation, value)` copies an ordinary value into the reserved
slot. `Store.insert_adopt(&reservation, &source)` transfers declared resource
state and clears source on success. Both consume and clear the reservation,
returning its original lease as an Entity. Insertion needs no extra object or
lease capacity, does not queue an ordinary change notification, and invalidates
the app for redraw. Copying insertion rejects disposable state at compile time.

```c3
entity::Reservation{Counter} slot = counters.reserve()!;
defer slot.cancel()!!;
Counter candidate;
entity::Entity{Counter} counter = slot.@construct(&candidate;
    entity::Construction{Counter} construction)
{
    candidate.identity = construction.id()!;
}!;
defer counter.release()!!;
```

`Reservation.@construct` holds a writer scope and temporary pin while its body
builds the caller-owned candidate. Construction provides checked `id`, `app`,
`entity` and `weak_entity` methods. Future entity handles may be cloned/released
and used as identity, but ordinary reads/updates reject unfinished state. Typed
weak references can therefore be stored before insertion without owning a cycle.
There is no ordinary state read/set or emit method on Construction.

After a successful body, construction explicitly adopts the candidate and
consumes the reservation; the copied construction context expires on exit.
An ordinary fault/early return ends the scope and leaves the reservation pending
and candidate ownership with the caller. User changes to the candidate or other
app state are not rolled back. Explicitly dispose partially built resources when
abandoning them. Recursive insert/cancel during construction rejects.

Cancellation marks a still-pending identity unusable and releases its reservation
lease. Escaped future handles remain releasable and keep the store alive, while
state access/upgrades reject the cancelled identity. Final escaped-handle release
retires weak identity and signals release watches. No disposer is called for
state that was never installed. A copied consumed Reservation cannot cancel or
replace a ready Entity; reused slots/leases cannot revive old authority.

These explicit C3 operations adapt the selected reservation/build behavior.
Construction is an identity scope, not the complete GPUI Context facade.
App/store lifetime, main-thread and shallow-value ownership conventions remain.
See [T54 validation](validation-history.md#validation-t54).

### Weak observers and redraw scheduling

`observation::observe{Source, Target}(app, source, target, callback)` returns a
`gpui::Subscription`. Its typed callback receives `WeakEntity{Source}` and a writable
`Context{Target}`. The registration holds weak endpoints, upgrades both for each
delivery, and pins them until return. Use `defer subscription.cancel()!!`; ordinary
assignment aliases cancellation authority. Cancellation is explicit, idempotent
while the app lives, and cannot cancel a later registration reusing the same slot.
Endpoint retirement cancels matching registrations. A callback may cancel itself:
its allocated capture is freed only after return.

Call `app.flush()` outside all entity scopes. A flush snapshots the pending entity
IDs and subscription generations. New notifications and registrations made by a
callback wait for the next flush; cancellation takes effect before a pending
delivery. Recursive flush returns a fault. Callback faults release access guards,
allow other eligible callbacks to run, and return the first fault after the batch.
Callbacks are function pointers with weak endpoints, not arbitrary owned closures.
For self-observation, read state from the writable context; upgrading and reading
the subject separately conflicts with that same entity's active writer.

`invalidate()` requests redraw, `needs_work()` prevents sleeping while work is
pending, and `take_redraw()` consumes the redraw flag. The demo flushes before
painting and uses a second entity to display observer deliveries. This is one
application-wide dirty flag, not GPUI's per-window dependency graph. A flush does
not recursively drain feedback loops.

Prototype limits are explicit: 64 cells and 256 independent leases per typed
store; 64 simultaneous scopes, pending distinct entities and subscriptions per
app. There is no thread-safe shared ownership, asynchronous context, Unicode/IME,
general event bus or compiler-enforced lifetime guarantee in the entity API.

### Element descriptions and frame phases

`ui::elements` adds a built-in element pipeline above the low-level `ui::Scene`.
The demo now builds a keyed tree rather than manually placing scene rectangles.
This is a concrete column/label adaptation, not a generic implementation of the
GPUI Rust `Element` trait. The existing scene helpers remain available.

Initialize an address-stable `elements::Tree` against the app and close it before
closing the app. The tree owns bounded frame storage and two quad scenes on the
heap. App close rejects outstanding trees. A copied initialized tree is rejected
through its address anchor; assignment does not transfer ownership.

```c3
import gpui, ui, ui::elements;
alias el = module ui::elements;

fn void? build_frame(el::Tree* tree)
{
    tree.@frame({0, 0, 640, 480},
        el::box((el::Key)1, 0).column(20, 12); el::Frame frame)
    {
        el::Node root = frame.root()!;
        (void)frame.add(root, el::box((el::Key)2, 48)
            .bg(ui::rgb(0x419bad)).on_click((ui::Action)1)
            .label("INCREMENT", 2, ui::rgb(0xffffff)))!;
        frame.finish()!;
    }!;
}
```

`Frame.finish()` runs the four explicit phase methods in order:

| Phase | Responsibility | Output |
|---|---|---|
| Build | Add value descriptions below typed parent nodes; copy label bytes | Transient tree |
| `layout` | Fixed-height columns, fill width, padding/gap; measure direct children | Unscrolled rectangles and extents |
| `prepaint` | Match key paths, clamp scroll, translate children, intersect clips | Candidate identities/hits/scroll regions |
| `paint` | Emit backgrounds and bitmap text in depth-first tree order | Staging quad scene |
| `commit` | Publish completed identities, hits and scene together | Current frame |

Skipped, repeated and out-of-order phases return faults. The viewport sets the
root bounds; the root description's height is ignored. Children fill the parent's
content width, clamped at zero after padding, and use their explicit heights.
Text is vertically centered. Columns may contain columns. `label`, `bg`,
`hover_bg`, `pressed_bg`, `on_click` and `inset` return fluent value descriptions.

Every node requires a nonzero `Key`, unique among siblings. Identity compares the
exact ancestor-key path, including the root, without hashing. Reordering retains
the `ElementId` and its local activation count. Omitting a path in a successful
commit retires it; reappearance or reparenting creates a new generation.
Generations consumed by aborted frames are never issued again, so an unpublished
ID cannot later refer to a different element.

`Frame` and `Node` are transient checked tokens: copying does not extend their
epoch. Commit or scope exit expires them. `@frame` discards uncommitted work on
normal and fault exits. A paint failure leaves the previous identities, hits and
quads intact. Only internal epoch/generation counters advance on aborted attempts.
`Frame.bounds` and `Frame.id` expose value results after their respective phases.

Label slices are borrowed until `Frame.add` or root-frame entry copies the bytes.
Callers may reuse a formatting buffer immediately afterward. Limits are 64 nodes
and identities, 16 keys per path, 4096 copied text bytes, 64 hit regions and 8192
output quads. Invalid/nonfinite geometry and exhaustion return faults. Required
phase, epoch, identity and bounds checks remain active in unchecked builds.

### Pointer identity and output lifetime

`Tree.pointer(Pointer)` processes primary-button edges against committed hits,
returning an action or zero. Press records both identity and action; release
activates only the same live identity/action under the pointer. A matching action
at the old array position is insufficient. A retained press follows a reordered
element's new bounds. Removal, cancellation or lost button state clears it.
Activation increments local per-element state; the demo's counts follow Increment
and Reset when swapped.

Hit order matches depth-first paint order, including children added after a
parent's following sibling. Only action-bearing rectangles participate; decorative
backgrounds do not block underlying hits. Pointer dispatch rejects an active
frame and invalidates the app when pointer state changes. Application actions
still update typed entities, and observers still flush before the next frame.

`Tree.hit` returns a value record; `find(path)` and `activations(id)` validate
committed identity. `Tree.quads()` returns a borrowed slice for `gpu::draw`:
consume it before the next successful commit or tree close, without retaining it.
App/tree storage must outlive every copied frame/node token. These conventions
do not protect arbitrary raw-pointer escapes or provide compiler-enforced borrows.

The Win32 adapter now preserves ordered press/release positions across multiple
clicks per poll; capture loss cancels held input. Flex/intrinsic sizing,
text wrapping/shaping, text input/IME, custom element interfaces and accessibility
remain future work. Basic focus and keyboard activation are described below.

### Clipping and vertical scrolling

The root viewport always clips painting and hits. `Element.clip()` additionally
clips the element's label and descendants to its bounds. `scroll_y()` requires a
column and enables clipping: its background remains fixed, while its children
move inside the viewport remaining after padding. Unclipped descendants may
overflow their declared parent box, subject to all ancestor/viewport clips.

```c3
el::Node list = frame.add(root,
    el::box((el::Key)30, 130).column(8, 6).scroll_y()
        .bg(ui::rgb(0x1c2b46)))!;
for (uint i = 0; i < 12; i++)
{
    (void)frame.add(list, el::box((el::Key)(i + 1), 30)
        .label("ROW", 2, ui::rgb(0xffffff)))!;
}
```

The scroll range is the direct children's heights and inter-child gaps minus the
available content height. It does not measure arbitrary overflowing descendants.
Forward-flow offsets are nonnegative; reversed-column leading overflow can
extend the range below zero. Positive movement raises content in either case.
Offsets belong to keyed element state, survive rebuilds/reordering and reset after identity
retirement. Prepaint clamps a candidate offset if content shrinks or the viewport
grows; a failed frame cannot publish that clamp. `Frame.bounds` is unscrolled
after layout and translated after prepaint.

`Tree.scroll(x, y, delta)` accepts finite client coordinates and signed pixel
distance, returning `ScrollResult { consumed, remaining }`. It starts with the
last painted visible scroll region under the pointer, then passes unconsumed
distance to scrolling ancestors. Fully clipped regions cannot receive input.
At boundaries, residual distance keeps the input sign, including when large
float offsets quantize small movement. Consumed distance describes accepted input;
the stored float position may round by an ULP at large magnitudes.

A consumed scroll invalidates the app, cancels any held press and marks geometry
stale until a successful frame commit. During that interval, `hit` and another
`scroll` return `STALE_LAYOUT`; `pointer` records the latest pointer state but
returns zero without activating anything. The previous quad scene remains usable.
Rebuild before routing more geometry-dependent input. `scroll_info(id)` returns
the requested offset and last committed minimum/limit; a non-scrollable identity returns
`NOT_SCROLLABLE`. Dispatching scroll inside an active frame returns `FRAME_BUSY`.

The demo processes individual ordered wheel events, flushing/rebuilding between
events before presenting once per poll. Wheel deltas preserve signed fractional
detents and client positions. `Tree.dispatch` maps a detent to 48 pixels with the
opposite sign. This is a prototype sensitivity, not Windows line/page settings or
touchpad physics. Direct `Tree.scroll` continues to accept pixel deltas.

`Scene.@clip(rect) { ... }!` provides nested scoped clipping to low-level scene
code too. It intersects with the prior clip and restores it on regular/fault exit.
Both flat scene hits and quad geometry use that intersection. Solid rectangles
and individual bitmap glyph pixels are cropped before capacity is charged;
invisible output uses no quad/hit capacity. This leaves the renderer's quad-slice
interface unchanged. Textured primitives will need appropriate UV/mask support;
this is not a general GPU scissor, rounded mask or transformed clip system.

Storage remains bounded by the element limits, including at most 64 scroll regions.
There is no scrollbar/thumb, horizontal scroll, inertia, virtualization or
automatic scroll-to-selection yet. Each wheel event retains its own position;
events over different targets in one poll are routed separately.

### Ordered input batches

`input::Event` uses typed `Kind`, `Key`, distinct `Modifiers`, `Size` and C3 value
fields. `gpu::Input` now aliases `input::Batch`, not a native struct. A batch owns
up to 128 event values. `Batch.events()` returns a checked borrowed slice valid
until that batch is overwritten; assignment copies values rather than consuming
events. Applications must avoid unintentionally dispatching a copied batch twice.

| Event kind | Relevant data |
|---|---|
| Move / press / release | Individual client `x`, `y` |
| Wheel | Individual client position and fractional signed detent `delta` |
| Key down / up | Typed key, Shift/Control/Alt snapshot, down-repeat flag |
| Focus in / out / cancel | Window/capture lifecycle boundary |
| Resize | Size at that point in the stream |

The private C adapter now uses 40-byte packets and a 5156-byte queue snapshot. Forty-seven
independent C/C3 size/offset/constant facts protect that boundary. Normalization
checks counts, kinds, key/modifier ranges, boolean fields and finite positions
before publishing the whole batch. Invalid later packets cannot expose an earlier
partial batch. No native callback or owning pointer enters an event value.

Queue exhaustion latches an error until window destruction. `gpu::poll` returns
`input::OVERFLOW` with an empty output batch; the demo exits through normal cleanup.
It does not silently drop events or continue with a partially delivered gesture.
Platform errors and invalid packets are separate faults. This prototype has no
overflow recovery/resynchronization API or dynamic queue growth.

`Tree.dispatch(event)` validates public values and returns the same `ui::Action`
used by pointer controls, or zero for no activation. Applications apply that action
to typed state, flush observers and rebuild dirty CPU geometry before the next
event. The demo does exactly that, including resize-size changes, then submits the
final scene once per poll. Thus a later press/release/wheel uses the geometry
produced by preceding actions and scrolls. Geometry is never rebuilt during an
active access/frame scope.

Mouse moves, wheel packets, supported keys, focus and resize boundaries are kept
in order without application-level coalescing. Native OS event generation may
itself coalesce moves. Close ends the window loop; it is not an application action.
The initial Tab/Enter/Space/Escape map now also includes editing/navigation keys
and A/Z/Y shortcuts. Unicode scalar text has its own packets. Full key mapping,
system-key messages and IME remain outside this subset.

### Keyed focus and button activation

`on_click(action)` makes an element keyboard-focusable by default.
`focusable(false)` keeps its pointer action but removes it from keyboard traversal;
`enabled(false)` removes that element's own action from both hit and focus lists.
Disabled state does not cascade to descendants. `focus_ring(color)` customizes
the default gold outline. The outline is painted through the same clip scopes.

`Tree.focus(id)` requires a live, visible, enabled focus target; zero clears focus.
`focused()` returns its logical identity. A tree starts active for manual/headless
use; platform focus events drive its window-active state. `window_focus(false)`
cancels held input and hides the ring while retaining logical focus for return.
Activation is ignored while the window is inactive.

| Input | Behavior |
|---|---|
| Pointer press | Focus its eligible target; background/nonfocusable press clears logical focus |
| Tab / Shift+Tab | Traverse committed visible tree order, wrapping; repeat ignored |
| Enter / Space | Initial down arms; matching up activates once |
| Escape | Cancel held input; demo separately chooses to quit |
| Focus change / blur / resize / consumed scroll | Cancel held activation |

Tab cancels holds even when a single target wraps to itself. Control/Alt shortcut
combinations do not activate buttons. Key repeat and keyup without an initial
matching down cannot multiply actions. A key arm carries identity, key and action;
replacement of any required target/action invalidates it. Pointer arms likewise
must remain eligible across every committed frame, so disable/re-enable cannot
resurrect a prior press.

Focus survives keyed reordering. Removal, full clipping, disabling or loss of
focusability clears it at commit; an aborted frame cannot publish new focus lists.
Partly visible controls may receive focus. Hidden/offscreen controls are skipped
rather than automatically scrolled into view. Focus/query/mutation methods retain
the tree's thread/lifetime/phase checks, including in unchecked builds.

This is direct focused-element action dispatch, not GPUI's full focus tree,
capture/bubble key propagation, key-context registry, tab-index system, text
editing, accessibility focus or focus trapping/modal framework.

### Measured rows and columns

`box(key, height)` keeps an explicit pixel height and content width. A column
stretches content-width children by default; a row measures their intrinsic width.
`.height(content())` opts into measured height. `width(px(120))`,
`width(percent(0.5))` and `height(percent(0.25))` resolve against the parent's
content box. Percent values are fractions, not numbers from 0 to 100.
`px(120).between(80, 160)` applies inclusive bounds; `between(0, 0)` means zero.

`row(padding, gap)` and `column(padding, gap)` set the main axis. Measurements
include copied bitmap text, direct children, padding and gaps. Percentage children
contribute zero before constraints during intrinsic measurement; their final size
uses the assigned parent box. The root always uses the supplied viewport.

`.grow(weight)` distributes positive free space along the parent's main axis.
Items at a maximum freeze and their remaining share redistributes. A zero-pixel
base plus grow gives proportional flexible space. Fixed items overflow when space
is insufficient; this slice does not implement shrink or wrapping. Cross-axis
`align(STRETCH|START|CENTER|END)` and main-axis
`justify(START|CENTER|END|SPACE_BETWEEN)` belong to the parent. Content dimensions
stretch; explicit pixel/percentage dimensions keep their resolved size.

Layout validates finite calculations before advancing phases. Frame failure keeps
the previous committed hits, focus, keyed state and scroll limits. Vertical scroll
uses resolved child bottoms on either axis. Clipping and paint use those same
resolved boxes. Limits remain 64 nodes and 16 keyed path levels.

This engine is original C3 code; it does not provide Taffy, full CSS flexbox,
baseline alignment, absolute positioning, text wrapping, grid or API parity.

### Shaped text

`shaped_label(utf8, pixel_size, color)` uses Windows DirectWrite. The current
default is Segoe UI with system fallback and an `en-us` format locale. Strict UTF8
conversion rejects malformed scalars and surrogate encodings. The single-line
API rejects controls, limits a label to 2048 bytes and limits font size to 1–128.

DirectWrite text layouts provide natural widths, line height and overhangs.
A C3 `IDWriteTextRenderer` callback obtains glyph-run alpha masks through
`IDWriteGlyphRunAnalysis`. Antialiased subpixel coverage is averaged to grayscale;
this path does not claim display-specific ClearType, gamma or color-emoji parity.
The existing wgpu renderer uploads an R8 atlas and samples it while preserving
paint order. Solid quads use a reserved opaque texel. Cropping adjusts geometry
and atlas coordinates together.

Each staging scene owns its copied 2048×1024 atlas, 64 exact text/size cache entries
and 4096 cached string bytes. Layout resets staging storage; aborted work cannot
alter the committed scene. This is a per-frame cache, without cross-frame glyph
eviction or a performance claim. Factory, format, layout and glyph-analysis COM
references are explicitly released on normal/fault exits. The renderer callback
is synchronous and does not escape its drawing scope.

Method slots are generated from the pinned SDK inheritance declarations. Eighteen
independent C++ SDK facts check structs, offsets, constants and factory identity.
The GPU subset now contains 49 functions, 122 types and 40 initializers, checked
against 911 layout/enum facts and 264 default fields.

References: [DirectWrite rendering interfaces](https://learn.microsoft.com/en-us/windows/win32/direct2d/direct2d-and-directwrite),
[glyph analysis](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefactory-createglyphrunanalysis),
[alpha textures](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwriteglyphrunanalysis-createalphatexture).
Wrapping, editing/caret/selection, IME, font/style selection, DPI qualification and
accessibility remain follow-up work. Native visual review is pending.

### Editing values and history

`text::editing::Buffer` copies up to 2048 bytes of single-line UTF8. Its selection
has directional anchor/caret byte offsets, validated at extended grapheme boundaries. Public
methods validate lengths and contents before slicing, including unchecked builds.
`replace` snapshots borrowed insertion bytes before mutation, so inserting a slice
of the same buffer works. Invalid encodings, control/line separators, capacity
failure and revision exhaustion leave the buffer unchanged.

`command(LEFT|RIGHT|HOME|END|BACKSPACE|DELETE|SELECT_ALL, extend)` provides logical
logical grapheme navigation and directional selection extension. A plain buffer copy owns
independent byte storage. `value()` borrows a slice only until that buffer changes
or leaves scope. `Change` distinguishes content and selection changes; content
revision advances only when bytes change.

`History` is an explicit, caller-owned value with 16 snapshots. Its `replace` and
`command` methods record content edits; undo/redo restore text and selection while
issuing fresh content revisions. A new edit discards the redo branch. Untracked
content mutation produces `HISTORY_DIVERGED` until `clear`. Navigation can change
selection between history operations. Keep this relatively large value outside
per-entity stores; explicit heap allocation plus scoped free is suitable for an
editing session. It owns no native resources.

The value model is separate from its text-field widget. Navigation/deletion now
uses pinned Unicode 17 extended grapheme clusters, with visual bidi movement still open.
Caret/selection rendering, hit testing, clipboard, general shortcut routing,
IME and edit coalescing remain open. Single-line admission includes
Unicode NEL/LS/PS rejection; see [Unicode newline guidelines](https://www.unicode.org/standard/reports/tr13/tr13-5.html).

### Scalar input and editing command dispatch

T15 adds `input::Kind.TEXT` and a distinct `Scalar` value. The private native
packet now has 40 bytes and the owned batch 5156 bytes; 50 independent ABI/constant
facts cover this boundary. Strict normalization rejects surrogate/non-Unicode
scalar values and mismatched scalar payloads before exposing a typed batch.
`input::encode` writes checked UTF8 into a caller-owned slice.

The Win32 adapter assembles `WM_CHAR` UTF16 surrogate pairs and accepts `WM_UNICHAR`
UTF32 scalars. Malformed units yield U+FFFD. Pending high surrogates clear on
focus/cancel/resize/Escape boundaries. ASCII keyboard control characters use key
events rather than text packets. Text input is distinct from IME composition.

The mapped key subset now includes Left/Right/Home/End/Backspace/Delete and A/Z/Y/C/X/V,
in addition to the original activation keys. `History.dispatch(buffer, event,
active)` handles selection/navigation/delete, Ctrl+A, Ctrl+Z, Ctrl+Shift+Z and
Ctrl+Y. The application must supply current focus eligibility; inactive dispatch
cannot mutate the buffer. Invalid packets still reject. Text packets and editing
navigation cannot activate ordinary buttons. A text-field widget and automatic
focus binding remain follow-up work.

The native decoder has a value-only headless regression. The real Win32 message
pump regression contains text/focus cases but has only been compiled since the
user reserved the computer; live execution and typing review remain pending.

### Text geometry

`Atlas.caret(text, size, byte_offset)`, `hit_text(text, size, x, y)` and
`selection_regions(text, size, start, end)` return copied C3 geometry. Coordinates
are relative to the text layout origin. The Windows backend calls DirectWrite's
text-position, point and range hit tests. Bidi selections can produce multiple
rectangles; results are bounded to 64 regions. Empty text retains a font-height
caret. Callers must use the same text/font size as their rendered label.

Positions use UTF8 bytes throughout the public API. Checked conversion to/from
native UTF16 rejects offsets inside an encoded scalar or surrogate pair. No COM
object escapes a query. Queries validate atlas thread ownership, finite geometry
and input bounds. SDK verification now checks 22 layout/offset/constant facts.

This provides geometry for a widget; it does not itself render a caret, move by
grapheme/visual-bidi position, retain an editing focus binding or perform IME work.

### Editable elements and controller

`box(...).text_field(action, utf8, pixel_size, selection, color)` describes a
single-line editable element. It opts into focus and clipping. The application
retains its `Buffer` separately and copies its current value/selection into each
description. `Tree.edit_action()` identifies the focused, visible, enabled text
target; Enter/Space do not arm button activation on that target.

Focused fields paint a static caret and shaped selection regions through the same
content clip as their glyphs. Keyed horizontal reveal keeps the caret visible.
Long content is measured without allocating a full-line bitmap; only visible
bounded atlas tiles are rasterized. Adjacent chunks use separate clip intervals,
and tile cache entries reuse their copied source bytes. The 2048-byte editor
capacity therefore works even when its line is wider than the atlas.

`Tree.text_hit(id, x, y)` queries copied committed text/font/origin data and returns
a UTF8 byte position. `text_value(id)` borrows those committed bytes until commit
or close. Aborted work preserves both data and horizontal offsets. Queries reject
active/stale-layout scopes, expired IDs and noneditable targets.

`ui::text_input::Controller` is caller-owned value state containing bounded
history and drag identity. Dispatch the event through `Tree` first, then through
the controller with the expected field ID and model. It gates input on current
focus, uses shape hit testing for click/drag selection and routes typing/shortcuts
to history. It rejects model text that differs from committed hit geometry;
rebuild between ordered events. A replaced keyed generation resets drag/history.

The example stages a copy of both controller and entity buffer before dispatch.
It publishes controller history only after `Context.set` admits/commits the buffer,
so notification-capacity failure cannot advance history past entity state. Large
stores/controllers are explicitly heap allocated, closed/freed in reverse order.

The counter example now includes a field with click/drag selection, basic typing,
navigation and Ctrl+A/Z/Y. Headless component checks have run; live typing and
visual review remain pending computer availability. Caret blinking,
word/visual-bidi movement, multiline editing, IME and accessibility are
not part of this slice.

### Text clipboard service

`platform::clipboard::Service` provides C3 callbacks for `read(output_slice)` and
`write(utf8)`, with an ordinary runtime owner-thread check. `system()` selects the
backend. No native memory handle enters the public interface; returned bytes
belong to the caller's supplied slice. The initial service has an 8192-byte UTF8
limit. The editor uses its own smaller 2048-byte capacity.

The Windows backend uses CF_UNICODETEXT with strict UTF16/UTF8 conversion. It
validates termination within the native allocation and checks capacity before
copying into caller output. Clipboard and movable-memory locks are scoped. A
write allocates/converts before opening and emptying the clipboard; ownership
transfers to Windows only after successful `SetClipboardData`. Failure releases
untransferred memory. It uses the current thread's active application window,
and returns unavailable if that window or clipboard access is absent.

The controller accepts an injected service and routes Ctrl+C/X/V only for its
eligible focused field. Copy uses exactly the directional selection bytes. Cut
admits a candidate edit, writes the clipboard, then records deletion; failed copy
cannot delete text. Paste passes through the same UTF8/capacity/single-line policy
as typing and participates in undo. Multiline/control paste is rejected without
changing the model. System clipboard writes and entity writes are separate
effects; a later entity admission failure does not undo a completed clipboard copy.

Native cleanup tests replace the private OS table with fake clipboard/memory
operations. Model/controller tests inject a fake service. They check failure paths
without reading or changing the user's clipboard. Eight independent SDK facts
verify constants/native widths. Real clipboard interoperability remains pending.

This is a synchronous text subset. Future platforms with asynchronous clipboard
offers will need typed asynchronous completion support; no Wayland/X11 clipboard
implementation is implied by this service. References:
[clipboard ownership](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setclipboarddata),
[strict UTF16 conversion](https://learn.microsoft.com/en-us/windows/win32/api/stringapiset/nf-stringapiset-widechartomultibyte).

### Extended grapheme boundaries

Editing now uses the extended variant of Unicode 17.0.0 UAX #29 revision 47.
Portable generated property tables cover Grapheme_Cluster_Break,
Extended_Pictographic and Indic_Conjunct_Break. The C3 algorithm implements the
ordered control, Hangul/conjoining, extension, Indic, emoji-ZWJ and RI-pair rules.
All 766 official GraphemeBreakTest cases execute in the portable checks.

The model rejects selections inside a cluster and moves/deletes complete clusters.
Native hit-test byte offsets snap to a leading/trailing grapheme boundary. An
insertion can merge old neighbors (for example, adding a base before a combining
mark or a ZWJ between emoji); candidate text and its snapped caret are validated
before publishing the buffer/history state. Undo restores the prior text and
selection with its new content revision.

`tools/bindings/unicode.py --fetch` explicitly retrieves hash-pinned development
inputs under `.local`. Normal generation/checking is offline, and the application
uses committed tables. Source identities and the complete Unicode license are
retained. This pins one boundary algorithm/data version; visual bidi navigation,
word tailoring, font coverage and IME remain separate work.
Reference: [UAX #29 revision 47](https://www.unicode.org/reports/tr29/tr29-47.html).

### Portable composition model

`text::composition::Session` is a copied value holding a captured editing buffer
and provisional UTF8 bytes. `begin(current)` captures content, revision and the
directional selection. `update(current, preedit, anchor, caret)` replaces only
provisional data; the live buffer and undo history stay unchanged. Updates are
bounded by the available capacity after replacing the captured selection.
Provisional selection offsets must be scalar boundaries; an input method may
place its provisional caret inside an extended grapheme. Platform-specific cursor
unit conversion belongs in the future native adapter.

`preview(current)` returns independent presentation storage with the composed
text, marked byte range and provisional selection. It is distinct from an editing
buffer because provisional marks/carets need not be grapheme boundaries. Returned
`value()`/`preedit()` strings borrow their receiver's storage. Keep that receiver
alive and unchanged while using the slice.

`commit(current, history, final_text)` replaces the captured selection through
the existing history transaction and then clears the session. The final result
can differ from preedit; all updates produce one content edit when the result
changes text. An explicit empty result deletes the selection. `cancel()` simply
discards provisional state. Malformed/over-capacity results, exhausted revisions
or history rejection preserve the session and live model. Any external text,
revision or selection change rejects further update/preview/commit until the
caller cancels and starts a new session. Copied sessions are independent values;
they do not coordinate finalization authority with each other.

When integrating with entity admission, stage the session and history together
with the buffer, and publish those values only after the entity write succeeds.
Owned `input::CompositionText` packets now connect Windows IMM messages to the
controller. Allocate the large input batch explicitly; every event owns its
payload, and batch normalization publishes only after validating every event.
Only an explicit start for the eligible keyed target opens composition authority.
Final results and updates arriving after cancellation are ignored until a new
start. Ordinary edit keys belong to the composition until it ends; Escape, Tab,
blur, resize, target changes and clicks cancel it. A click on provisional text
maps its presentation hit back to the captured committed replacement range.

Render the active session's copied `Preview` using `text_field` followed by
`marked_text(preview.marked)`. Keep the preview alive through frame admission.
Provisional scalar caret offsets are accepted only inside the marked range;
ordinary fields still require grapheme boundaries. The marked underline, caret,
selection and visible glyph tiles share clipping and horizontal reveal. Rebuild
after each ordered event. `Tree.text_input(composing)` now copies the eligible
target and clipped committed caret rectangle. Pass it to
`gpu::text_input(renderer, settings)` after each event/rebuild, including focus
changes. Windows cancels old composition, changes context association and positions
its first candidate list. The returned boolean reports candidate availability;
an absent input method does not prevent ordinary editing. No native input context
escapes the adapter. Actual IME/language interaction remains pending.
See [T23](validation-history.md#validation-t23), [T20](validation-history.md#validation-t20),
[T21](validation-history.md#validation-t21) and [T22 validation](validation-history.md#validation-t22).

### Rendering color values

`ui::Color` aliases the portable `render::color::Linear` value. Direct floating
RGB components are linear intensities; alpha is unencoded. `ui::rgb(0xRRGGBB)`
decodes packed sRGB bytes to those intensities exactly once. The renderer blends
linear colors/coverage into an explicitly selected sRGB surface, whose output
transfer encodes RGB. Do not pre-encode floating RGB or apply a transfer to alpha
or grayscale glyph coverage. An incompatible output-format list fails explicitly.
Wide-gamut/HDR and other output transfers are separate future capabilities.
See [T24 validation](validation-history.md#validation-t24).

### Named keyboard values

`input::Key` represents named keys independently of Unicode text/composition.
Letters, digits, F1-F24 and common navigation/lock keys are admitted. Modifiers
include Shift, Control, Alt and Super; all unknown bits reject. The Windows
adapter translates virtual keys privately and preserves system Alt context and
repeat. Standard system close/menu shortcuts continue through the default window
procedure. Existing editing commands ignore Super-modified keys; text scalars
remain the OS's separate delivery path. This is a broader named subset, not a
keyboard-layout/scancode/numpad API. See [T25 validation](validation-history.md#validation-t25).

### Committed action delivery

`Element.capture_action(action)` and `on_action(action)` register value listeners,
with at most eight action/phase pairs per description. Duplicate pairs and excess
capacity reject frame admission. Disabled listener nodes are omitted. Listener
publication is transactional with the rest of the frame.

`Tree.action_route(action, optional_origin)` returns a copied route for the focused
element, or root when none is focused, unless an explicit origin is supplied.
`Tree.next_action(&route)` returns a copied handler/action/phase step or a step
with `present == false`. Capture visits ancestors from root downward; bubble
visits them upward. A bubble delivery blocks further steps unless the application
calls `route.propagate()`. `route.stop()` stops permanently. The application runs
its typed handler/context code between steps; no callback userdata is retained.

The route captures its origin and committed frame epoch. Focus movement alone
does not redirect it; committed rebuild/removal/close or foreign-tree use rejects
it before delivery. Aborted work does not change the committed epoch. Recreate a
route after intentionally committing a new frame. Copying a route copies its
cursor; it does not provide exclusive or exactly-once authority. Already committed
handler effects are not rolled back by a later error. See
[T26 validation](validation-history.md#validation-t26).

### Contextual command bindings

`input::bindings::Keymap` is a copied value with at most 64 bindings. `bind`,
`unbind` and `clear` validate before mutation and advance a checked revision only
when values change. A binding contains an exact `Stroke`, typed context ID,
`gpui::action::Id` and repeat policy. Context zero is global; duplicate registration
replaces the same stroke/context. `Element.key_context(tag)` adds a committed
ancestor scope. The closest matching scope wins before global fallback.

Before default tree/editor dispatch, call `Tree.key_binding(&map, event, composing)`.
A consumed repeat may have no action when repetition is disabled. For a nonzero
matched action, `Tree.binding_route(&map, match, composing)` checks the current
focus/frame/map again and returns the T26 route. A changed frame, origin, map or
composition eligibility rejects stale delivery. Consumed commands cancel held
tree activation; call `Controller.cancel_pointer()` when bypassing default text
controller dispatch. Rebuild between ordered events as usual.

The legacy single-key consumer avoids possible text-producing strokes, including
unmodified letters/digits/Space and AltGr combinations. Use the chord consumer
below for native-preview-backed printable shortcuts. Both consumers bypass
character-preferred input. Context predicates remain separate work. See
[T27 validation](validation-history.md#validation-t27).

### Explicit flex shrinking

`Element.shrink(weight = 1)` opts a child into main-axis deficit distribution in
its row/column. Weight defaults to zero until requested. Each share scales the
declared weight by the resolved main-axis base; min/zero floors freeze items and
redistribute the remainder. Nonshrinking items and fixed gaps retain their sizes.
If minimums/gaps still exceed available space, overflow remains explicit.

Shrinking affects the box, not the font or glyph layout. Apply clipping/reveal as
appropriate; editable fields already do so. Percentage/content bases retain their
existing resolution rules. This does not implement CSS automatic minimum sizing
or wrapping. See [T28 validation](validation-history.md#validation-t28).

### Per-item cross alignment

`Element.align_self(Align.START/CENTER/END/STRETCH/FLEX_START/FLEX_END)` overrides the parent's
`align` for that item. Without an override the item inherits the parent setting.
This affects the cross axis: height in a row, width in a column. Main-axis flex,
gaps and sibling order retain their existing rules.

Stretch expands only content-sized cross dimensions, honoring their min/max
constraints. Explicit pixel/percentage dimensions retain their resolved sizes.
Center/end use nonnegative remaining space; oversized children start at the
content origin. Wrapped items align inside their own line extent, natural by default or
expanded by opt-in align_content(STRETCH), rather than the whole viewport. A content-sized row with `align_self(START)` can keep a
control's natural label/icon width inside a stretching column. Absolute children
continue to use their explicit edge positioning. See [T37 validation](validation-history.md#validation-t37).

### First Kit Button/theme values

`kit::button(key, label, action).sized(kit::Size.MEDIUM)` creates a value builder.
Use `styled`, `selected` and `disabled`, then `element(theme)` to obtain one
checked `ui::elements::Element`. Admit it through the normal `Frame.add`. An
application can refine the returned width/grow/shrink/alignment or register
action listeners using the existing element methods. `selected` is controlled
presentation; activation returns the action and does not toggle application state.

`kit::theme::dark()` and `light()` return copied palettes, font size, radius and
border/focus values. Applications can edit a copy before rendering; there is no
hidden global registry or system-appearance observer yet. Button conversion
validates the theme, nonzero key/action and nonempty single-line UTF8 label.
The label slice borrows the caller until `Frame.add` copies it into the frame.
The builder owns no disposable resources and needs no release operation.

Default/primary/secondary/danger/ghost variants and four sizes are implemented.
Disabled colors override selection and remove pointer/keyboard eligibility via
the core element contract. Selected buttons use a stable pressed presentation.
Buttons use native shaped labels, centered within their final padded width, and
natural content width unless the caller overrides it. Static `text_align` is also
available directly on ordinary elements; text fields reject non-start alignment
to preserve caret/reveal geometry. Oversized labels keep the start origin and
the control's rectangular clip bounds the visible output.

Icons, custom children, other variants, outlines, loading, tooltips, groups,
dropdowns, accessibility integration and the broader upstream theme system remain.
See [T38 validation](validation-history.md#validation-t38) and [the source mapping](port-map.md#t38-kit-button-and-theme-references).

### Copied key sequences and resolver

`Keymap.bind_sequence(strokes, action, context, repeatable)` copies one to four
strokes. `unbind_sequence` removes exactly that sequence/context; `bind` and
`unbind` keep their single-stroke behavior. `sequence(slice)` creates a checked
copied `Sequence`. `match_sequence` returns an exact match. `prefix` also reports
whether more strokes can complete a binding. The closest context with any
matching prefix owns that prefix; a pending local chord cannot complete a global
binding instead. Legacy `match(stroke)` remains exact-only.

`input::bindings::resolver(timeout_ms = 1000)` constructs a copied `Resolver`,
with an explicit timeout from 1 to 60000 ms. Call `step(&map, stroke, contexts,
now_ms, repeat)` for key-down input and `expire(&map, contexts, now_ms)` when its
deadline is reached. Both return ordered `Resolution.storage[:count]` deliveries.
Dispatch `COMMAND.command.action`, or replay `REPLAY.stroke` once through normal
input handling, in order. Never feed replayed strokes back through the resolver.
`pending` reports whether a prefix remains. Nothing invokes application callbacks.

An exact binding that is also a longer binding's prefix waits. Completing the
longer sequence dispatches it; mismatch/timeout dispatches the longest buffered
exact fallback, then returns any unmatched buffered suffix before considering
the new stroke afresh. Without a fallback the buffered input replays in order.
Repeated key-downs cannot advance a pending sequence or extend its deadline.
Fresh single-key commands retain their explicit repeat policy.

The caller supplies a monotonic clock. Backward time, invalid input/map/contexts
and overflowing deadline arithmetic reject before publishing resolver changes.
Pending state captures the map's exact used values and context path; changes
cancel the old prefix before processing new input or timeout. The `cancel`
operation discards pending input without dispatch. Copies are independent values,
not exclusive or exactly-once authority across copied resolvers.

This shared resolver is now connected to the tree/native consumer below.
The tree consumer below connects printable shortcuts to native key/text
correlation. Context predicates, keybinding string parsing, source precedence/disabled bindings and
full upstream keymap compatibility also remain. See [T39 validation](validation-history.md#validation-t39).

### Native deadline waits

`gpu::poll(renderer, &batch, wait = true, timeout_ms = uint::max)` accepts an
optional millisecond wait interval. `uint::max` preserves indefinite waiting;
zero returns immediately. `wait = false` stays nonblocking regardless of the
interval. Queued/dirty input bypasses waiting. A timeout still returns a live
window and a normalized batch, which may contain no events. Recheck application
deadlines after each return; system activity can wake the queue early.

`Resolver.wait_ms(now)` returns the remaining finite interval, zero for a due
deadline or `uint::max` when no prefix is pending. The query validates the same
monotonic clock but does not advance or resolve the state. Call `expire` when due
and dispatch its returned values before waiting again. Compute intervals from one
clock snapshot to avoid unsigned subtraction crossing a deadline.

The Windows implementation uses a private input-available message wait so input
already inspected without removal can still wake the poll. A wait failure becomes
a platform error. No raw wait handle, event loop or OS callback appears in the
public API. This primitive supplies deadline wakeup for the tree consumer below;
general task scheduling remains separate. See [T40 validation](validation-history.md#validation-t40) and
[Microsoft's wait contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).

### Committed tree chord transport

Allocate a reusable `ChordResult` explicitly, preferably on the heap, and call
`Tree.key_chords(&map, event, now_ms, output, composing)` before ordinary dispatch.
The method fills caller-owned output only on success; null output rejects before
mutation. Large pending/result buffers are staged on the heap instead of returned
by value through nested dispatch calls. Drain `output.storage[:output.count]`
synchronously in order: a `COMMAND` uses `Tree.binding_route(&map, item.command, composing)` and
the existing action handler loop; an `INPUT` uses `item.key.event()` through the
ordinary tree/editor pipeline. Replayed input never re-enters shortcut matching.
Rebuild CPU geometry and update native text-input settings between deliveries.
When replay precedes an original `COMPOSITION_START`, defer publishing native
text-input settings until that start reaches the controller; otherwise the
intermediate composing=false value can cancel the newly started native session.

If `consumed` is false, dispatch the original event normally. If `retry` is true,
finish all returned deliveries, then call `key_chords` again with the same original
event and current focus/map/composition state. The original event has not been
dispatched yet. This ordering allows a replayed Tab or action to change focus
before the new event is matched. A result has at most one command followed by
unmatched input packets, so a command can publish its effects before the suffix.

The tree buffers up to 128 key-down/up/repeat packets while a prefix is pending.
Release order and modifiers are copied, including overlapping held keys. Matched
commands discard only the consumed prefix packets; failed suffixes retain their
original event order. Repeats do not advance a chord, and modifier changes cannot
turn a text-producing repeat into a consumed command packet. Overflow is an
explicit fault and preserves the previously admitted queue.

Call `Tree.expire_chords(&map, now, output, composing)` after native polling even when no
events arrive, and drain its deliveries the same way. `Tree.chord_wait(now)` gives
the next interval for `gpu::poll`; no pending prefix permits indefinite waiting.
`Tree.cancel_chords()` explicitly retires pending input without dispatch.

Committed redraws preserve a prefix only while its keyed target and context path
remain the same. Focus changes, blur/refocus, pointer press/cancel, scrolling,
layout invalidation and active composition retire it. Independent text, dead-key
boundaries, character-preferred input and composition start resolve buffered
literals first and request retry of the original input. A prefix without literal
text is retired on those boundaries. Map changes cancel at the next consumer call. Matched commands carry frame and lifecycle
generation values: focus out/back or blur/refocus cannot revive a delayed match.
Generation exhaustion latches rather than wrapping. A successful legacy
single-key consumer also retires any pending chord before admitting its match.

A possibly text-producing stroke can enter a pending sequence only when that
actual event has a copied `PREVIEW` and native decision ticket. Each matched
sequence carries a bit mask of this per-stroke evidence, checked again during
route admission. A future printable stroke does not prevent an earlier nontext
prefix from waiting; it must supply its own evidence to extend the sequence.
Character-preferred input always stays on its native path, including default
selection/history, clipboard and button activation handlers.

Buffered packets copy up to 256 UTF8 bytes each. `item.key.event()` marks replayed
key-downs `REPLAY`, strips native tickets and carries the owned literal. The editor
inserts a nonempty replay literal as one history edit, before interpreting its
modifiers as commands. Original preview metadata is never inserted: unbound input
passes its ticket for normal native text delivery. A matched command suppresses
only its own packets, while an unmatched suffix replays in order. Replay bypasses
shortcut matching, so it cannot recursively start a chord.

The demo adds g h for Swap, with unmatched g replaying after one second. It also
retains Ctrl+K Ctrl+R for Reset and Ctrl+K's timed Swap fallback. Returned packets
are caller-owned values for synchronous dispatch, not exclusive capabilities.
Copying a packet/result does not provide exactly-once authority across copies.
Output remains valid until the caller overwrites/reuses its buffer; dispatch it
before the next fill. See [T41 validation](validation-history.md#validation-t41) and
[T43 validation](validation-history.md#validation-t43).

### Native key preview and acknowledgement

A real Windows keydown now carries `Event.key_ticket`, a `KeyTicket` with opaque
window/sequence identity. Native polling returns after that key and leaves its
Windows message untranslated. After processing the event, call
`gpu::key_decision(renderer, event.key_ticket, consumed)` exactly once. A consumed
key is not translated; an unconsumed key runs normal native translation once and
its WM_CHAR text arrives through the existing text path. A second poll before the
decision returns `input::KEY_PENDING`. Foreign, stale and duplicate decisions
return `input::STALE_KEY`. Renderer lease and window thread checks still apply.

Ticket copies alias the same decision; they do not retain the renderer/window or
create another decision. Do not release a ticket or treat copying as cloning.
On an application error/quit path, explicitly consume/drop an unresolved key
before unwinding its owner scope, or close the owning renderer/window. The demo
uses deferred cleanup for this normal-error case. Raw MSG storage stays private.

`Event.key_text` is copied UTF8, at most 256 bytes. `PREVIEW` contains the key's
prospective printable text; it is metadata and is not inserted by the editor.
`PREFER_CHARACTER` marks dead-key or character-producing modifier behavior that
must stay on the native character path. Both command consumers currently bypass
it. `NONE` carries no preview; `REPLAY` is reserved for native-independent replay
values and cannot retain a native ticket. Native input normalization rejects a
forged replay mode, malformed UTF8, invalid placement and partial ticket identity.

The preview uses `ToUnicodeEx` flag 4 without changing native dead-key state. The
backend checks the Windows 10 1607+ contract before using it and exposes
`platform::capabilities().key_text_preview`; an unavailable probe leaves previews
absent. Dead-character/layout messages produce a text boundary for pending-key
cancellation. Unrelated WM_CHAR/WM_UNICHAR and IMM packets keep their separate
delivery paths. [Microsoft's translation contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-tounicodeex)
describes the nonmutating flag; [TranslateMessage](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-translatemessage)
describes native character delivery after a pass decision.

The chord consumer uses this protocol for printable binding admission and owned
literal replay; the legacy exact consumer remains conservative. Nontext shortcuts
and ordinary typing also use the decision API.
Real dead-key layouts, AltGr, IME/language and broad keyboard qualification remain
unverified. See [T42 validation](validation-history.md#validation-t42).

### Named key context and predicate values

`input::context` provides copied `KeyContext` flags and key/value entries. Create
them with `parse_context("Editor mode=insert")`, or use `add("Editor")` and
`set("mode", "insert")`. First declaration of each key wins; duplicate additions
are no-ops. Construct a new value to change a condition. `contains` distinguishes
key presence; `get` returns a copied `Value {word, present}`, with `present` true
only for a key/value entry. `Word.value()` borrows the receiving word's bytes;
keep that word value alive while using its returned slice. Ordinary assignments
copy these bounded values and do not retain resources.

`parse_predicate("Workspace > Editor && mode == insert")` creates a copied
`Predicate`. It supports identifiers, `==`, `!=`, `!`, `&&`, `||`, parentheses
and strict descendant `>`. Precedence, strongest first, is negation, equality,
conjunction, disjunction, descendant; operators at equal precedence associate
left. Separate infix `>` from adjacent names with spaces: the upstream predicate
lexer permits Vim operator characters inside identifier tokens. Standalone Vim
operator values are also accepted, for example `operator == >`.

`predicate.eval(contexts)` tests the last context of a root-to-target stack.
Equality is local to that context; inequality is true for an absent value.
Negation rejects if its operand matches anywhere in the active scope. Descendant
matching excludes the same node, scans ancestors from the root, and evaluates its
child in the suffix below the first matching parent. That child starts a fresh
negation scope. `depth_of(contexts)` returns `Depth {depth, matched}` for the
deepest matching prefix, keeping the full original scope visible to negation.
An empty stack never matches, including a negated predicate.

Limits are 16 context entries, 64 bytes per word, 512 source bytes, 64 AST nodes,
32 parser nesting levels and 16 contexts per evaluated path. Words use pinned
Unicode17 Alphabetic/Number characters plus underscore, hyphen and the selected
Vim tokens; whitespace uses Unicode White_Space. Malformed/forged values reject
through ordinary runtime checks in both safety modes. AST edges must reference
earlier nodes, so recursive evaluation is bounded. A temporary heap memo cache
shares repeated scope queries instead of expanding nested negation exponentially;
it is freed before returning. These APIs retain no input slices or native state.

T44 supplies the value engine; T45 connects it to committed dispatch below.
Predicate formatting, superset analysis for disabled/source precedence and broader
upstream API parity remain separate work. See [T44 validation](validation-history.md#validation-t44).

### Committed named conditions

Call `frame.named_context(node, &context)` during BUILD to copy a `KeyContext`
into the staging tree. This keeps large context values out of `Element` builder
copies. A second successful call for that node replaces its staged context.
Invalid/null contexts, foreign/stale nodes and calls after layout reject before
mutation. Named-only ancestors participate even without numeric tags/listeners.
Disabled nodes do not contribute a context. Publication happens with actions and
geometry at commit; aborted or failed frames preserve the prior named state.

Use a caller-owned `input::bindings::NamedKeymap`, preferably on the heap. It
stores up to 64 copied rules with parsed conditions. `bind_when(stroke, action,
condition, repeatable)` and `bind_sequence_when(strokes, action, condition,
repeatable)` copy their source through the predicate parser. The `unbind_when`
and `unbind_sequence_when` counterparts compare AST structure and token values,
so whitespace and redundant parentheses do not change registration identity.
The existing `bind`/`bind_sequence` and numeric removal methods are also available
for explicit legacy numeric scopes/global fallback.

`NamedKeymap.resolve(&scopes, output)` fills caller-owned `ResolvedKeymap` storage
with a compact `Keymap` and numeric depth path. `ScopePath` holds up to 16 copied
`ScopeFrame {numeric, named, has_named}` values in root-to-target order. A frame
with both forms contributes once; a numeric-only frame contributes an empty named
context at that depth. Predicate rules select their deepest matching depth, and
numeric tags select their deepest occurrence. Greater depth wins; the most recent
registration wins ties for an identical sequence/depth. Replacing a rule moves it
to the latest position; an identical no-op preserves order/revision. `clear` and
changed registration/removal advance a checked revision. Full maps still permit
replacement, and admission/resolution failures preserve prior values/output.

`Tree.key_scopes(target, output)` copies the committed scope path into caller
storage. For normal dispatch, use `Tree.key_chords_when(&map, event, now, output,
composing)` and `Tree.expire_chords_when(&map, now, output, composing)`. They resolve
the named map against current committed focus/ancestry before using the existing
chord transport. Drain command/input packets and honor `retry` exactly as with
numeric chords. Deliver a named command through `Tree.binding_route_when(&map,
match, composing)`. Numeric and named delivery APIs reject each other's matches;
switching consumers retires the previous domain's pending chord.

Pending named chords keep copied full-map and scope snapshots in heap-owned tree
storage. A committed context change retires pending input even if its predicate
still matches. Reordering equivalent entries retains it. Equal-revision map
replacement still cancels when inactive rules differ; comparing only the filtered
map would miss that change. Frame/focus/map/route checks and owned literal replay
remain in force. No caller context, map or string pointer is retained.

The demo combines numeric application commands with named Editor/F5 and Demo/g h
bindings. It builds headlessly; live/GPU review of this increment remains pending.
The numeric `bind` overload retains this project's global-fallback semantics;
it is not upstream's deepest-depth unconditional registration. Layered source
metadata, no-action/targeted unbind and exact/pending precedence compatibility are
implemented by the layered API below. Scope-pinned prototype chords remain an
explicit legacy policy. See [T45 validation](validation-history.md#validation-t45).

### Layered runtime bindings and candidate fallback

`NamedKeymap.add_binding(strokes, BindingSpec)` appends a copied registration and
returns its current index. `BindingSpec` carries `action`, borrowed input
`condition`, `kind`, `source` and `repeatable`. The condition is parsed/copied
before return; an empty condition means unconditional at the deepest active
scope. `RuleKind.ACTION` requires a nonzero action; `NO_ACTION` requires zero;
`UNBIND` requires the nonzero action to disable. Controls cannot be repeatable.
`remove_at(index)` removes a registration; indices shift and are not stable
handles. Admission/removal checks capacity/revision before mutation.

Adding a layered registration selects ordered resolution for that named map,
including when that rule is currently inactive. Existing replacement-style
`bind`/numeric-context calls may coexist with it. Maps containing only those
earlier APIs retain their prototype behavior. The original compact `Keymap`
remains a legacy value map; an ordered map produced by named resolution rejects
its replacement-style `bind`/`unbind` methods. Change the original named map and
resolve again.

`Keymap.candidates(sequence, contexts, repeat)` returns a copied bounded
`Candidates {storage, count, pending}`. Ordered exact candidates rank by deepest
context, then latest registration. Ancestor alternatives remain available. Source
indices affect disabling, not the sort of ordinary actions: zero is strongest,
and larger values are weaker. A no-action control suppresses only lower-ranked
rules from equal/weaker sources. A surviving targeted unbind removes lower-ranked
occurrences of its action, leaving other actions available. Inactive conditions
have no effect.

Pending sequence precedence is evaluated separately, in registration order. A
newer surviving exact action excludes older pending registrations. A later
no-action or targeted unbind removes its complete pending sequence; a subsequent
action can restore it. This pending removal follows the pinned upstream sequence
policy, rather than exact-action/source filtering. Ordered chords re-evaluate the
full captured context path at each stroke and may finish in another context;
prototype maps continue to pin their original scope. Explicit deadline/replay
contracts remain unchanged.

A command initially selects candidate zero. Use `binding_route_when` to dispatch
it, then `Tree.next_binding_when(map, &match, composing)` only if unhandled or
deliberately propagated. It revalidates the current route before advancing the
copied cursor; stale frames/focus/maps and forged indices fault without mutation.
Exhaustion returns false and leaves the cursor unchanged. A successful action
stops this loop; do not run all candidates automatically.

If every candidate is unhandled, drain the command's copied
`ChordResult.unhandled_input[:unhandled_count]` through ordinary tree/editor
dispatch, bypassing shortcut matching. Rebuild between replayed packets. These
values include buffered prefix packets plus a completing key (up to 129), or the
consumed part of a timed fallback before its normal suffix deliveries. They strip
native tickets and use owned REPLAY text. The original native command key remains
consumed; replaying these values must not request another translation. A handled
command discards this fallback input. Disabled bindings produce no command and
leave the original key unconsumed for its normal native pass. Preview metadata is
never inserted as a substitute for native text.

The demo uses layered Editor/F5 registration, tries another binding for an
unhandled action, and supplies the owned default replay path. Its Ctrl+K fallback
is registered before Ctrl+K Ctrl+R so the later longer binding remains pending.
Headless checked/unchecked evidence is recorded in [T46 validation](validation-history.md#validation-t46).
Live/GPU review remains pending. T47 adds inspection/context coverage below.
Keystroke string parsing, layout equivalents, timer pause/modifier behavior and
broader API/language qualification remain open; this is not full keymap parity.

### Copied binding inspection

`Predicate.is_superset(other)` provides the pinned structural context-coverage
heuristic: equal expressions, a covering disjunction branch, a descendant's child
or a conjunction member can establish coverage. It is not a complete Boolean
implication solver; commuted conjunctions and some logically implied expressions
remain unproven. Malformed/null operands fault before bounded memoized recursion.

Allocate `input::bindings::BindingList` explicitly, preferably on the heap. Each
entry copies a `BindingInfo {rule, registration, depth, has_depth}`; its rule
includes owned predicate bytes and source/repeat metadata. `map_revision` records
the queried revision. Registration indices shift after removal and are not stable
handles. Results are informational snapshots, not dispatch authority or retained
references to the map. Ordinary copying does not retain any resource.

`NamedKeymap.all_bindings_for_input(strokes, output)` returns exact registrations
in reverse registration order without checking context or disabling; controls are
included. `bindings_for_action(action, output)` returns action registrations in
increasing registration order after static visibility filtering. A later no-action
or matching targeted unbind hides an earlier full sequence only if its context
covers the earlier condition. An unrestricted control covers all scopes; numeric
coverage requires the same numeric tag. A named expression does not prove coverage
of an independent numeric tag. Like the pinned static query, this filter does not
apply the runtime source threshold; static visibility and runtime stronger-source
survival can differ. Narrow controls leave broader registrations visible.

`bindings_for_action_in(action, scopes, output)` further requires the original
registration to be active and its action to equal the highest runtime candidate's
action for that sequence. This explicit eligibility check excludes an inactive
registration even if an active sibling uses the same action/key. Entries keep
registration order and report known matching depth. The
`highest_binding_for_action_in(action, scopes, info_output)` helper copies the
last visible entry; false leaves `info_output` unchanged. These queries do not
promise that an action handler exists—invoke through the usual checked route.

`possible_next(prefix, scopes, output)` accepts zero to four valid named strokes.
It returns strict extensions whose completed full sequence survives runtime
candidate resolution, sorted by depth and reverse registration. It preserves
runtime alternatives, not only the first action. Controls remain in resolution
but never appear as suggestions. This describes full-sequence visibility, not a
guarantee that a timer or shorter exact binding will wait through every prefix.

`Tree.bindings_for_action_when(map, action, output)` and
`Tree.possible_bindings_when(map, prefix, output)` use committed focused ancestry.
They reject during an active frame/stale layout and never mutate the map or pending
resolver/deadline. Later focus/frame changes do not alter already copied results.
`Candidates.indices` refer to entries in the compact queried `Keymap`;
`ResolvedKeymap.registrations` maps those indices to original named registrations.

Each list holds at most 64 copied entries. Queries stage large lists on the heap
and publish output only on success; malformed maps/prefixes/actions/scopes and null
outputs reject through ordinary checks in both safety modes. No native state or
borrowed caller strings escape. See [T47 validation](validation-history.md#validation-t47). Keystroke parsing,
layout equivalents, timer/modifier compatibility and full upstream API/platform
qualification remain open.

### Logical keystroke text and named-key conversion

`input::keystroke::parse(source)` returns a copied `Keystroke {modifiers, key,
input}`. `key` owns up to 64 UTF8 bytes; optional `input` owns up to 256 bytes of
simulation text. Logical names can include Unicode and punctuation without
assuming a native key position. `parse_with_os(source, os)` additionally resolves
`secondary-` to Super on macOS and Control on Windows/Linux. The OS argument is
format/parser policy and does not imply that its native backend is implemented.

Modifiers use case-insensitive `ctrl`, `alt`, `shift`, `fn`, `cmd`, `super` and
`win`, separated by hyphens. Duplicates are idempotent. A single uppercase ASCII
key adds Shift and becomes lowercase; longer names fold ASCII case without adding
Shift. Unicode case is preserved. Examples include `ctrl-A`, `fn-ctrl-tab`,
`cmd-shift-p`, `ctrl--` and `ctrl-a->é😀`. A bare `-` is the hyphen key. The optional
`->text` suffix copies simulation input, including hyphens, and never inserts it
into an editor. Modifier-only expressions select Shift, Control, Alt, Platform or
Function in that order, clearing the selected key's own modifier flag. Thus
`ctrl-shift` is the Shift key with Control held. This is a bounded C3 grammar;
empty keys, malformed separators and whitespace in a single logical key reject.

`parse_sequence` and `parse_sequence_with_os` accept one to four keystrokes split
on Unicode whitespace. Single-source and sequence-source bounds are 384 and 1536
bytes. All UTF8 and lengths are checked before publication. Values copy their key
and optional input bytes; `key.value()` and `input.value()` borrow the receiving
value's storage, so keep that value alive while using those slices.

`Keystroke.format(output, os, include_input = false)` writes canonical text into a
caller slice only after successful validation/capacity checks. Order is Function,
Control, Alt, platform modifier, Shift; platform spelling is `win`, `cmd` or
`super` for Windows/macOS/Linux. Default formatting omits simulation input, as in
the upstream binding serialization. Pass `include_input=true` to retain it.
`Sequence.format` uses single spaces and rejects whitespace-bearing simulation
suffixes when included, because those cannot round-trip as one sequence token.
The modifier-only grammar cannot represent certain manually constructed Shift
and Alt key/modifier combinations without changing identity; those formats return
`UNREPRESENTABLE` before touching output rather than dropping modifiers.

`Keystroke.to_named()` converts only supported canonical names into the existing
typed `input::bindings::Stroke`. Unsupported logical characters such as `@` fault;
there is no hard-coded US punctuation map. Optional simulation input also rejects
conversion until explicitly cleared with `without_input()`. `from_named(stroke)`
copies the canonical logical description of a supported named value.
`bindings::parse_keys(source, os)` converts a complete supported sequence, and
`NamedKeymap.add_binding_text(source, spec, os)` admits a layered registration only
after the entire sequence converts. Unsupported/malformed input leaves the map
unchanged. The demo uses this path for F5, Ctrl+K Ctrl+R and g h.

There are now 116 typed named-key values, preserving all prior numeric values.
Canonical additions include `oem1` through the selected OEM slots, `oemplus`,
`oemcomma`, `numpad0`–`numpad9`, `numpadmultiply`, `numpadadd`, `numpadseparator`,
`numpadsubtract`, `numpaddecimal`, `numpaddivide`, `numpadenter` and `menu`. OEM names
identify slots, not US characters. The Windows adapter maps the supported SDK
virtual keys privately and distinguishes Numpad Enter using the extended-key bit.
Num Lock/layout-dependent native behavior is not inferred from those identities.

OEM and printable numpad strokes require copied preview/ticket evidence before
shortcut admission. Numpad Enter has normal default button activation. Function
joins the known modifier mask, blocks default edit/clipboard/button/composition
commands, and does not block owned literal replay. The five modifier-key identities
are available as parsed/portable values; Windows still does not emit standalone
modifier key packets or claim capture of a hardware Fn key. Layout-aware logical
matching is T49; modifier-change/timer integration and real layout/IME qualification
remain open. See [T48 validation](validation-history.md#validation-t48).

## App globals and owned services

`gpui::globals{Type}` provides `has`, `get`, `try_get`, `ensure`, `set`, `remove`
and `erase` for one app-scoped typed payload. `get` copies an ordinary value;
`try_get(app, output)` leaves output unchanged when absent. `ensure` installs
only when absent. Types declaring `dispose` cannot use generic copying access.

```c3
import gpui::globals;
struct Preferences { uint scale; }
globals::set{Preferences}(&app, {100})!;
globals::@update{Preferences}(&app; globals::Context{Preferences} context)
{
    Preferences value = context.read()!;
    value.scale = 125;
    context.set(value)!;
}!;
```

`@read` permits simultaneous readers; `@update` excludes independent readers and
writers of that type. `Context.read/set/notify/revision/app` check app identity,
thread and scope generation. Copies of the context expire when its scope exits,
including fault exits. Successful writes remain committed if a later operation
faults. Notification capacity is admitted before value/revision publication.

Services declare synchronous non-fallible `dispose`. `adopt(app, &source)` moves
the value by explicit convention and clears source after admission; rejected
admission preserves it. `take(app)` returns ownership without disposal; `erase`
disposes. `Context.clone_owned()` requires an explicit `Type.clone` operation.
Assignment has no retain hook. Typed service adapters may use the private checked
payload accessor, following the same privileged adapter pattern as entities and
leases. Generic value APIs do not recursively discover ownership in fields.

`global_observation::observe{GlobalType, TargetType}(app, target, callback)`
returns an explicit cancellable Subscription. Delivery holds a temporary checked
target update scope and retains no target between callbacks. Type notifications
coalesce until `App.flush`; callback-generated changes wait another flush.
Observer generation snapshots prevent registrations/reused slots from joining a
flush already in progress. Before flush, registration can observe a queued change.

`App.clear_globals()` disposes in reverse last-publication order and normally
notifies changes. `clear_globals(false)` skips new notifications and retains
existing ones. Replacement first installs the new payload, then disposes the old
one. Cleanup may read surviving globals; global mutation, flush and recursive
close reject. App close checks external scopes/entities/stores/resources before
teardown. Explicit clear allows services to release such dependencies first.
Storage, pending type notifications and global scopes are each bounded at 64;
global and entity observers share the existing 64-subscription table.

These are checked explicit ownership conventions, not Rust lifetime guarantees
or deep memory safety. Native services, executor scheduling and broader app
context parity remain separate work. See [T51 validation](validation-history.md#validation-t51).

## Typed entity events and ordered effects

`emission::emit{SourceType, EventType}(context, value)` copies an ordinary event
from a live writable entity context. Each success queues one distinct payload;
events do not coalesce. `emission::adopt` explicitly transfers a payload from a
pointer and clears that source after admission. Types declaring `dispose` require
adoption or a typed adapter. No assignment retains a resource. The explicit
source/event generic pairing is the C3 declaration of event type; there is no
Rust `EventEmitter` trait bound.

`event_subscription::subscribe{SourceType, EventType, TargetType}` takes the app,
source entity, target entity and a C3 callback. It returns the existing explicit
Subscription, which aliases its registration on assignment. The callback receives
a weak source, `event_values::View{EventType}` and a checked target update Context.
The framework temporarily pins endpoints during that callback. Self subscriptions
use the supplied target context to read/update the source without a second borrow.

`View.read()` copies an ordinary payload. Resource payloads require explicit
`clone_owned()` and a declared clone operation, or a privileged typed adapter.
The view is read-only through this facade and expires after its event dispatch,
before disposal. Copies cannot extend its scope. Deep ownership of fields and
borrowed slices remains the caller's explicit convention, as with globals.

Subscriptions skip events emitted before registration. Flush snapshots observer
generations and monotonic registration order; newly installed/reused callbacks
cannot join the current batch. Cancellation or retirement of either weak endpoint
stops later delivery. An explicit payload may itself own another entity/resource;
that ownership is independent of the weak subscription.

Entity/global notifications and events now share first-enqueue FIFO order.
Notifications still coalesce; events remain distinct. Callback-generated work
waits for the next flush. A callback fault is returned after the rest of the
snapshotted batch has been processed and owned payloads disposed. Already committed
state changes or emissions survive later faults; multiple separate operations are
not an atomic transaction.

`App.discard_events()` disposes pending event payloads and preserves the order of
other effects. App close checks external lifetimes, cancels deferred captures,
discards remaining events, then clears globals. Explicitly discard payloads that own app-dependent resources
before closing their stores. Queue/disposal operations reject recursive flush,
active borrows and reentrant mutation during owned cleanup as appropriate.

There are up to 64 pending events alongside the 64 entity and 64 global changes.
T55 adds 64 deferred registrations; T57 adds 64 task records, expanding the shared
journal to 320 ordered effect references. A flush batch can coexist with newly queued
work. The 64-subscription table is shared across all observer kinds. Capacity,
emission serial, delivery generation and registration-order exhaustion are
ordinary checked failures. This extends the selected app behavior; window-bound
callbacks, generic closure captures and executor parity remain open.
See [T52 validation](validation-history.md#validation-t52).

## Deferred app and entity work

`deferred_app::schedule{Payload}(app, value, callback)` queues a one-shot C3
callback with a copied capture. `deferred::schedule{Target, Payload}` additionally
takes a typed target entity; that registration keeps only its weak identity.
Their `adopt` variants transfer a declared disposable capture from an explicit
source pointer and clear source after admission. Copying schedule/read rejects
types declaring `dispose`; captured resources use explicit clone_owned or typed
operations. Capture fields still follow the project's shallow-value conventions.

App callbacks receive `deferred_values::View{Payload}` and App*. Entity callbacks
receive the same capture view and a checked target update Context, with temporary
endpoint/scope pins. Views validate app/type/registration generation and are only
usable while delivery runs. They expire before capture cleanup. Typed callbacks
are C3 function pointers with explicit payloads rather than arbitrary Rust closure
captures. Successful writes/scheduling survive a later callback fault.

The returned Deferred handle aliases its registration on assignment. `status()`
returns copied PENDING, RUNNING, COMPLETE, CANCELLED or FAILED state plus an error.
Terminal status is available until that bounded slot is reused, after which old
status/view queries reject. `cancel()` clears the caller handle, cancels matching
pending work and safely skips stale generations without affecting a replacement.
Cancelling running work keeps its payload alive until return and does not undo
effects. A callback fault records FAILED even if cancellation was also requested.
`take()` clears a handle by explicit transfer; `detach()` clears it without cancel.
No handle destructor cancels automatically.

Deferred work runs in the shared FIFO effect order when App.flush is outside
access/construction scopes. Callback-generated work waits another explicit flush.
Callback faults clean guards/captures and allow the rest of the batch to execute.
Weak target retirement cancels queued captures; a cancelled future entity also
records cancellation without entering its callback. A still-pending uninitialized
target rejects normal update-scope access.

There are 64 deferred slots shared by pending and running/batched registrations.
Cancelled queue entries hold their slot until flushed/discarded, preventing early
reuse through an old journal reference. Owned capture cleanup occurs immediately
on pending cancellation and after return for running work. Cleanup blocks new
app-bound work and permits releasing owned dependencies.

`App.discard_deferred()` cancels and disposes pending captures while retaining
other effect order. Explicitly discard captures owning entities/resources before
their dependent stores close. App shutdown preserves external-lifetime admission,
then cancels deferred work before discarding events/clearing globals. All tokens
require app memory to remain alive and stable on its owning thread.

This is synchronous main-thread deferred scheduling. T56 adds the timer/wait
operations below; full task executors, futures and cross-thread app handoff remain
separate work. See [T55 validation](validation-history.md#validation-t55).

## Foreground deadlines and delays

`deferred_app::at{Payload}(app, deadline_ms, value, callback)` and `after(app,
delay_ms, value, callback)` return the same checked Deferred handle. The typed
entity variants additionally take the target after app. `adopt_at/adopt_after`
take an explicit capture source pointer in place of the value. Disposable capture
copying remains a compile-time rejection; capture views/clone and weak target
lifetime follow the deferred API.

Future work has WAITING status and a copied `has_deadline/deadline_ms`. Waiting
registrations use the existing 64-slot deferred bound but do not enter the effect
journal or invalidate redraw by themselves. `reschedule_at/reschedule_after`
reset a waiting deadline without cloning/replacing its capture or handle. Reset
takes a new registration order for equal deadlines. Ready/running/terminal work
rejects reset, and stale generations cannot change reused slots.

`App.flush` samples the clock and appends due timers after existing ready effects,
ordered by deadline then registration. It never executes before a deadline;
late pumping can execute later. Zero/past deadlines become eligible on the next
flush, without inline callbacks. Callback-generated zero timers wait another batch.
Due admission checks journal/capacity and timing before changing waiting metadata.
Previously queued work/captures remain intact when preflight fails.

`App.timer_wait()` reports zero for due timers, an unsigned finite millisecond
interval for future work, or `uint::max` when no timer is waiting. Long finite
intervals clamp to `uint::max - 1`, preserving the native indefinite sentinel.
It never promotes or invokes callbacks. `App.wait_ms(external_wait = uint::max)`
returns zero for immediate app work, otherwise the minimum timer/external bound.
The demo passes this minimum with its chord timeout to the existing native poll.
Its real deadline wakeup path is compiled but has not received live review.

Scheduling/reset/promotion use the app's injected Clock in monotonic milliseconds,
with the default platform clock also used by gpu::ticks. Clock providers are
synchronous time sources and must not re-enter app operations. Backward clock,
delay overflow and registration-order exhaustion reject before owned-source or
deadline publication. Timer cancellation and explicit discard still permit
cleanup after a clock fault.

Waiting cancellation disposes its capture and immediately returns slot capacity;
queued cancellation retains its marker until drain. App.discard_deferred also
cancels waiting timers, and app shutdown follows the existing capture ownership
preconditions. These are foreground callbacks, not periodic timers,
background threads or a native timer service. T57 uses them for cooperative task
wakeups. Repeating behavior can explicitly
schedule another callback; drift/precision and platform qualification are open.
See [T56 validation](validation-history.md#validation-t56).

## Cooperative foreground tasks

`future::spawn{State, Result}(app, state, poll)` queues a C3 poll function with
copied ordinary state. `future::adopt` explicitly transfers declared disposable
state from a source pointer. The function receives a checked Context and returns
`TaskPoll.PENDING` or READY. It must install exactly one result before READY and
none before PENDING; invalid combinations become retained INVALID_POLL failures.
These are explicit C3 state machines rather than compiler-generated Rust async.

Context provides copied read/set for ordinary state, explicit adopt_state,
take_state/clone_owned for resource wrappers, app(), waker(), cancelled(),
complete(value) and complete_adopt(&source). Copy operations reject declared
disposable types. Context authority expires after each poll, including faults.
State mutation is local to the future; app/entity changes still use their normal
checked APIs. Ordinary effects performed before a task error are not rolled back.

`tasks::Task{Result}` is an owning lease. Assignment aliases it; clone creates a
new lease, take clears its source, and release consumes a lease. Last release of
nondetached pending work cancels it. detach consumes one lease and explicitly
permits continuation after all owners are gone; unclaimed detached results are
disposed at completion. No language destructor performs these actions.
cancel() stops the shared task without consuming its handle, retaining observable
terminal status until owners release. Already ready results are preserved.

Task.status() returns PENDING, RUNNING, READY, FAILED, CANCELLED or TAKEN plus an
error and detached flag. Task.is_finished includes all terminal states. Poll
faults become task failure rather than aborting the app flush. Running cancellation
retains input/staged output until poll return, then disposes both; cancellation
takes priority over a concurrently returned result/fault in this main-thread model.
Disposers are non-fallible explicit conventions.

read_result/try_read copy ordinary results; try_read preserves output while
pending or on failure. Task.@read_result exposes a checked ResultContext, whose
read/clone_owned methods expire on scope exit. Borrowing takes an independent
task lease and shares the existing entity scope table. take_result rejects live
readers, transfers the one result and changes status to TAKEN. clone_result invokes
an explicit resource clone under that pin. Result access returns retained task
errors or explicit pending/cancelled/taken faults. `tasks::ready/ready_adopt` create
already completed tasks without scheduling a poll.

Wakers are copied weak identity values. wake() coalesces runnable work, rejects
wrong-thread/closed app access, and returns false for stale/terminal task identity.
Wakes requested during a poll queue another batch after it returns PENDING.
sleep_for/sleep_until install a timer wake without blocking; a failed replacement
preserves the previous timer. register_waker on a task registers another task's
waker for its completion/cancellation. Registrations coalesce, reject self waits
and foreign apps, and reject finished recipients without occupying capacity.
Source completion wakes dependents for a later foreground batch.

The lazy app-owned registry holds 64 records, 256 leases and 64 dependencies.
Task effects join the existing queues in a 320-entry FIFO journal. A task may
remain dormant after PENDING until explicitly woken. App.cancel_tasks cancels
unfinished work, retires timers/dependency markers and preserves completed owned
results. Task leases must be released before app closure. Explicit cancellation
can release future state owning app-dependent resources before their stores close.

App memory must remain alive and address-stable for tasks/wakers. State/result
wrappers follow the same shallow-copy and empty/dispose conventions as entities;
arbitrary borrowed fields are not recursively retained or made memory-safe.
Polling is synchronous on the app thread. T58 adds background CPU work and
checked delivery below. Idle/priority scheduling, complete Context/Task facade
parity and native message-loop wakeup qualification remain separate work. See
[T57 validation](validation-history.md#validation-t57).

## Background CPU jobs

T58 adds `gpui::background{Input,Result}`. `spawn` copies plain input;
`adopt` explicitly transfers input with a declared `dispose` method. Both return
a normal foreground `tasks::Task{Result}`. Worker callbacks receive a checked
`background::Context` supporting `read`, `clone_owned`, `take_input`,
`cancelled`, `complete` and `complete_adopt`. Generic read/completion reject
declared disposable values. A trusted typed adapter can access checked payload
data without turning the worker context into an app context.

```c3
fn void? compute(gpui::background::Context{uint,uint} job)
{
    job.complete(job.read()! * 2)!;
}
// app is an initialized, stable App on its owning thread.
gpui::tasks::Task{uint} task = gpui::background::spawn{uint,uint}(&app, 21, &compute)!;
defer task.release()!!;
// Headless callers may wait for a completion, then flush on the app thread.
while (!task.is_finished()!)
{
    (void)app.wait_background(5000)!;
    app.flush()!;
}
uint value = task.take_result()!;
```

Foreground futures can instead register their checked waker on the returned
task and suspend until its result is delivered. Desktop applications use
`gpui::desktop.poll` with their typed renderer, input batch and existing wait
interval, which includes the app's private completion signal beside native input.
Other event loops must integrate app completion explicitly. A completion makes
`App.needs_work` true; running work alone does not request continuous polling.

Engine-owned input and result cleanup runs on the app thread. Cancelling a task
requests cooperative cancellation and retires its receiver; it does not free
data still used by the worker. `App.shutdown_background` cancels queued/running
jobs and joins every worker before freeing the engine. Running callbacks must
return or observe cancellation. Call explicit shutdown before closing services
required by retained payload cleanup. App close retains its external-owner checks.

Input must be transferred CPU data with suitable thread behavior. C3 supplies no
Send proof, deep pointer inspection or implicit retain. Arbitrary captured app
pointers and shared data are not made thread safe. Worker contexts expose no app
API and expire after their callback. T59 below adds resumable future polls;
background timers, priorities and dedicated sessions remain separate work. See
[T58 validation](validation-history.md#validation-t58).

## Resumable background futures

`background::spawn_future{State,Result}` copies plain CPU state and
`adopt_future` explicitly consumes disposable state. They return the same
main-thread Task/result API as CPU callbacks. Their poll callback receives the
checked background Context and returns TaskPoll.PENDING or READY. Pending must
have no staged result; Ready must have exactly one. Callback faults and invalid
poll/output combinations become retained task failures.

State access is valid only inside the current poll, even when the next poll
runs on the same worker. `set` copies plain state, `adopt_input` explicitly
replaces owned CPU state, and `clone_owned` invokes its explicit clone method.
Old-state disposal and clone run on the worker and exclude reentrant take/set/
adopt/result publication; ordinary/fault return releases this guard. State
replacement therefore requires worker-valid cleanup. Engine-retained state and
unclaimed output still dispose on the app thread. No deep thread/ownership proof
is supplied for arbitrary payload fields.

`Context.waker` returns a copied weak BackgroundWaker. Its fallible `wake`
method may be called from any thread, without an App scope. A dormant future is
enqueued on the pool directly; it does not require app flush to resume. Wakes
during a poll coalesce into one later poll, with no inline or overlapping poll.
The handle retains nothing and needs no release. Ready/cancelled/reused jobs,
closed engines and invalid indices return false. Stale wake attempts remain
checked after app memory has been freed because handles contain only indices/
generations into stable process-lifetime directory storage.

An external scheduling fault leaves the future dormant and retryable. Failure
to schedule an accepted in-poll wake ends that future with an observable task
error and signals app delivery. Cancellation disposes dormant state immediately;
running state remains alive until its callback returns. Shutdown retires weak
directory authority before joining every worker, including ownerless detached
futures. Captured CPU state may move between worker threads; it must satisfy its
own thread requirements. C3 supplies no Send/Arc or enforced-move guarantees.

T60 below adds timers. Priorities/dedicated sessions and full scheduler
compatibility remain incomplete. See [T59 validation](validation-history.md#validation-t59).

## Background timer wakes

Background Context adds `now`, `sleep_for`, `sleep_until`, `sleep_status` and
`cancel_sleep`. Time values are monotonic milliseconds in the background clock's
epoch; use Context.now for absolute deadlines rather than App.now or wall time.
Each future has one replaceable pending timer. Delay overflow, clock errors and
registration-order exhaustion reject before replacing the current deadline.
sleep_status returns copied waiting/deadline values inside the checked poll.

After registering a sleep, return Pending. A separate lazy timer dispatcher
waits for the nearest deadline and wakes the future on the pool without app
flush. Zero/past deadlines also schedule a later poll rather than calling it
inline. Pending timers occupy no pool worker and do not keep App.needs_work
true. Another explicit wake can resume the poll earlier; inspect status/now and
remain Pending if it still needs that deadline. cancel_sleep removes a pending
timer but does not retract an already accepted poll wake.

Completion/cancellation retire the timer before freeing its job. Timer errors
become task failures; queued/running state is retained until dispatch/return.
Engine shutdown interrupts and joins the dispatcher before joining workers and
freeing signals/condition variables/mutexes. Arbitrary running callbacks still
require cooperative return. First work admission starts both configured pool
workers; constructing an empty engine remains lazy.

This provides wake scheduling, with no precision/upper-latency guarantee or
preemption. See [T60 validation](validation-history.md#validation-t60). T61 below adds priorities;
dedicated sessions and broader scheduler/context APIs remain open.

## Background work priorities

`BackgroundPriority.HIGH`, `MEDIUM` and `LOW` can be passed as the final optional
argument to background spawn/adopt/spawn_future/adopt_future. MEDIUM preserves
existing calls. Checked Context.priority reads the job's immutable priority;
self/external/timer wakes retain it. Invalid values reject before caller state
is consumed. Priority affects queued callback selection, not native OS thread
priority or a callback already running.

The engine selects from three FIFO lanes using deterministic weighted turns:
six HIGH, three MEDIUM and one LOW opportunity per ten turns when all lanes
remain ready. Empty lanes are skipped. Low work therefore continues to receive
selection opportunities under high load. Actual wall-clock latency still depends
on callbacks returning, OS scheduling and available workers, and two callbacks
can execute/finish in another order. Realtime audio/dedicated sessions are not
represented as a weighted priority.

Two drain callbacks on the standard-library pool select checked job indices/
generations under the engine lock. A claimed job remains protected until worker
entry. Cancellation leaves queued markers to run their skip/retirement path;
retained owned input is collected on the app thread after that entry returns.
Ready count is bounded by the 64 engine records. Invalid queue metadata rejects
before claim rather than redirecting a marker to a reused job slot.

See [T61 validation](validation-history.md#validation-t61) for live weighted selection, priority
inheritance, failure and ownership evidence. This is an explicit C3 scheduling
policy, with no exact upstream random-selection, preemption or full scheduler
compatibility claim.

## Dedicated execution sessions

`gpui::open_dedicated(App*)` returns a checked main-thread Dedicated handle.
It starts one native thread with a FIFO queue, separate from the shared pool.
background spawn_on/adopt_on/spawn_future_on/adopt_future_on take that handle
instead of an App pointer; the returned Task uses the normal main-thread result
API. The same checked background Context is used inside callbacks. Its
dedicated query is true, and self/external/timer wakes retain the session route.
Session jobs use MEDIUM metadata and FIFO ordering rather than weighted lanes.

Repeated calls on a session share native thread identity and thread-local state.
Different sessions have separate threads. The engine permits eight sessions,
64 explicit session owner leases and 64 total background job records. Dedicated
work does not prepare or occupy the shared pool.

Assignment aliases a session lease. clone allocates an independent lease, take
clears its source without retaining, and release consumes a lease. Last release
cancels pending session jobs and joins its thread. cancel closes the shared
session immediately but retains handle ownership and observable CLOSED status;
later admissions reject without consuming caller input. Already delivered task
results remain usable after session closure. A task does not implicitly retain
the session; retain an explicit session owner for its intended lifetime.

status returns copied STARTING/RUNNING/STOPPING/CLOSED phase, thread ID and owner/
job counts. Session handles are main-thread values; worker use rejects. Session
storage remains pinned by uncollected jobs while closing, so an owned input can
release the last session lease from its disposer without reclaiming that record
before job cleanup finishes. Retained input/unclaimed result disposal remains on
the app thread; worker state cloning/replacement follows the existing CPU-data
contract. App/background close rejects live session owner leases before teardown.

Explicit worker callbacks may manage their own thread-local values; standard-
library temporary allocation is initialized and retired with the native thread.
There is no automatic initialization/destruction of arbitrary thread-bound user
resources through raw dedicated open. T63 below adds explicit managed setup.
Callbacks must return or observe cancellation for join to finish.
App memory must outlive every session handle, including aliases. No implicit
destructors, compiler-enforced moves, Send/Arc, realtime guarantees or general
thread safety are inferred. See [T62 validation](validation-history.md#validation-t62).

## Managed session-local resources

`session_local::open{Seed,Local}` copies plain CPU seed data and
`session_local::adopt` explicitly accepts disposable seed data. Both take an
initializer callback and return the normal Dedicated owner. Managed open waits
for that callback to run on the new native worker before returning. The
initializer's checked Initializer context supports seed/clone_seed and local
read/set/adopt; disposable values require explicit ownership operations.

The initializer constructs the local value on the destination thread and must
install it before successful return. A fault or missing value fails open. Any
installed partial local state is disposed and the worker joined before failure
returns; an adopted caller seed remains caller-owned. On success the source is
cleared and its accepted seed remains owned by session capture storage. Callback
side effects and deep aliases are the caller's responsibility, not rolled-back
transactions.

Inside a background callback targeting that session, call
`session_state::current{Local}(worker.token)` to obtain a checked local Context.
It expires at the job/poll boundary. read/set copy plain values; clone_owned
invokes an explicit clone; take returns ownership and leaves local state
uninitialized; adopt restores/replaces it and clears its source. Disposable
copies reject at compile time. Type mismatch, unmanaged/shared jobs, wrong
thread and expired startup/job scopes reject before payload access.

Local clone/replacement cleanup excludes reentrant local/input/result/timer
mutation, with ordinary/fault-exit guard reset. Initializer seed cloning and
replacement have the same local mutation exclusion. Explicit local clones/taken
resources must be disposed or re-adopted on a suitable thread. Do not export a
thread-bound value into an app-thread task result unless that value has a valid
transfer contract; C3 supplies no Send or deep ownership proof.

Cancellation/last session release still waits for running work to return and
skips cancelled queued callbacks. Retained local state then disposes on its
native thread before thread exit; accepted seed storage disposes on the app
thread after join. Existing ready task results remain independent. Initializers
must return too; there is no forced cancellation, finite startup/close promise
or panic-unwinding cleanup guarantee. See [T63 validation](validation-history.md#validation-t63).


## Delayed task rendezvous

`task_rendezvous::create{Result}(&app)` returns a Pair containing a normal Task
and a typed Sender. The Task initially waits without owning a source. Sender
supports explicit clone/take/release/status and one `deliver(&source_task)`.
Successful delivery clears the caller's Task value; duplicate/foreign-app
failure preserves it. Assignment aliases the existing lease without retaining.

Sender methods may run on a producer thread. They synchronize transport and
transfer an opaque token only; ordinary Task APIs remain app-thread operations.
The caller must provide exclusive ownership of the transferred Task value and
keep its App alive. Do not use copied aliases after transferring responsibility.
The app pump validates actual lease/result type before accessing the result;
invalid same-app tokens fail the receiver there, rather than being fully checked
on the producer thread. The existing wait_background signal includes delivery.

A delivered pending Task registers a dependency; completion schedules receiver
polling in a later app batch. The receiver takes the result once, forwarding
failure/cancellation/already-taken faults. Self or cyclic rendezvous relays fail.
This does not detect every user-defined future dependency cycle.

Last receiver release releases its source lease, cancelling unfinished work if
that was the child's last owner. Ownerless receiver detach detaches the source.
Either disposition is remembered if delivery comes later; app pumping performs
late cleanup on the app thread. Last sender release without delivery fails a
waiting receiver with RENDEZVOUS_ABANDONED. A delivered sender remains one-shot
until explicitly released, even after consumption or receiver cancellation.

There are 64 cells and 128 producer leases per engine. Active Sender owners
prevent app/engine teardown, including after receiver completion. Release every
owner explicitly. cancel_tasks drains cancelled internal deliveries;
shutdown_background requires producers released and cancels remaining receivers
before freeing transport. A stale Sender lookup after engine shutdown rejects
through the process-lifetime directory. This is no Send/Arc, implicit destructor,
compiler-enforced move or general thread-safe Task claim. See
[T64 validation](validation-history.md#validation-t64).


## Reversed flex direction and signed scrolling

Containers accept `.row(padding,gap).reverse()` or
`.column(padding,gap).reverse()`, with row_reverse/column_reverse convenience
methods. reverse(false) restores forward flow. Selecting normal row/column also
clears reversal, so call reverse after axis selection. A reversed noncontainer
fails admission.

Children are sized and grouped into wrapped lines in declaration order, then
placed from the main-axis end. Justify.START/END mean flow-relative start/end in
this API, corresponding to the flex-relative upstream choices; center and
space-between retain their free-space rules. Cross alignment/line stacking do
not reverse. Relative offsets apply after placement; absolute children retain
physical edge insets and remain outside flow sizing. Reverse leaves declaration
paint/hit precedence, Tab order and keyed paths intact. It does not set RTL or
wrap-reverse.

`scroll_info(id)` now returns ScrollInfo { offset, limit, minimum }. Forward
containers retain minimum zero. Reversed columns can overflow above their
initial edge, giving a negative minimum; initial offset remains zero. Physical
positive distance moves content up, negative distance moves it down, clamped to
[minimum,limit]. Deepest scroll routing preserves same-sign residuals. Rebuilds
retain keyed signed offsets and clamp candidate state when content/direction
changes; abort or failure publishes neither clamp nor new output. Horizontal support is described below under two-axis scrolling. See [T65 validation](validation-history.md#validation-t65).


## Reversed wrap lines and cross alignment

`.wrap_reverse(line_gap)` enables source-order line formation with lines placed
from the cross end toward the cross start. It composes independently with
`.reverse()` on rows or columns. `.wrap(line_gap)` restores forward cross
placement. `.no_wrap()` clears both wrap flags and the line gap. These operations
copy values; frame admission still checks container/flag consistency and finite
nonnegative gaps.

Align.START/END retain physical cross-edge meaning. New FLEX_START/FLEX_END
follow wrap direction. CENTER is unchanged. STRETCH retains content-only sizing
within min/max constraints; any leftover space falls back to flex start. Thus a
fixed or maximum-clamped small child sits at the far edge of a reversed line
unless an explicit physical or flex-relative override says otherwise.
Main-axis Justify.START/END remain flow-relative.

Line sizing/membership, intrinsic reconciliation, absolute physical insets,
declaration paint/hit precedence, Tab order and keyed paths remain intact.
Relative offsets apply after line placement. Row wrap-reverse can overflow above
its content box; scroll_info.minimum then becomes negative under the same signed
physical scroll, nested residual and transactional clamp rules as reversed
columns. RTL and full CSS/Taffy behavior remain open; line distribution and horizontal
scroll support are described below. See [T66 validation](validation-history.md#validation-t66).


## Wrapped-line distribution

`.align_content(LineAlign)` controls free cross space between/around wrapped
lines. Values are FLEX_START (default), FLEX_END, CENTER, STRETCH, SPACE_BETWEEN,
SPACE_AROUND, SPACE_EVENLY, START and END. START/END use physical cross edges;
FLEX_START/FLEX_END follow wrap direction. Main-axis reverse/justification,
source-order line membership and declaration paint/focus order are unchanged.
No-wrap ignores this setting.

Natural line cross extents and explicit line gaps are resolved first. Remaining
nonnegative cross space supplies an offset and/or additional inter-line gaps.
SPACE_BETWEEN has no outer spacing; SPACE_AROUND gives half an inter-line share
at each edge; SPACE_EVENLY gives equal edge/inter-line shares. Single-line around/
evenly center; single-line between uses flex start. Empty wrapping has no effect.
Cross overflow retains explicit gaps and zero distributable space under this
engine's bounded policy.

STRETCH allocates equal extra space to line boxes before item cross stretching.
Only content-sized items stretch, within constraints; explicit pixel/percentage
sizes stay fixed. Item alignment uses the final line extent, including reverse
flex-start fallback after max constraints. Intrinsic wrap measurement excludes
allocated cross free space, so content-sized ancestors retain their natural
extent. Existing responsive reconciliation, relative/absolute positioning,
signed scroll ranges and transactional publication remain in force. See
[T67 validation](validation-history.md#validation-t67).


## Physical margin values

`margin_px(value)`, `margin_percent(fraction)` and `margin_auto()` create copied
Margin values. `.margin(value)` sets all edges; `.margins(Margins)` accepts
left/top/right/bottom values; `.margin_x/y` and `.margin_left/top/right/bottom`
refine them. Pixel/percentage values may be negative and must be finite. Physical
edges do not swap under main/wrap reversal. All percentage edges resolve against
the direct parent's content width; intrinsic percentage/auto contributions are
zero. Root viewport geometry ignores its own margins.

Margins add without collapsing. Outer sizes determine intrinsic contributions,
wrap membership, flex free space and line cross extent. Border dimensions keep
their existing size/min/max contract and shrink weighting; numeric margins do
not shrink. Negative margins can reduce reserved space and create overlap.

Main-axis auto margins share positive free space after flexing and before
justification. Cross auto margins override alignment/stretch and distribute
space within the final line; overflowing items retain physical leading
readability. Numeric cross margins are subtracted before constrained item
stretch. Auto margins remain zero during intrinsic/flex base sizing.

Relative offsets shift the final margin box after flow. Absolute opposing
insets stretch border size inside numeric margins. When both anchors are
present, auto margins absorb remaining space; otherwise absolute auto edges
remain zero. The containing block remains the direct parent's content box.
No broader CSS static-position/containing-block claim is introduced.

Margin space is not painted or hit-tested, and does not enlarge focus outlines
or content boxes. Both border and outer margin edges contribute to vertical
scroll envelopes, including trailing space and supported reversed leading
overflow. Keyed offsets/ranges, focus/identity and output retain existing
transactional publication/rollback rules. See [T68 validation](validation-history.md#validation-t68).


## Two-axis scrolling and wheel values

`.scroll_x()`, `.scroll_y()` and `.scroll_xy()` opt containers into independent
horizontal, vertical or both axes with rectangular clipping. Existing
`scroll_info(id)` remains vertical; `scroll_info_x(id)` returns horizontal
ScrollInfo { offset, limit, minimum }. Querying a disabled axis returns
NOT_SCROLLABLE. Reversed rows and reversed wrapped columns may have negative
horizontal minima, alongside existing reversed vertical cases.

`scroll(x,y,delta)` retains its scalar vertical contract.
`scroll_horizontal(x,y,delta)` is its horizontal counterpart.
`scroll_by(x,y,ScrollDelta{x,y})` accepts a diagonal pixel request and returns
ScrollResult2D { consumed, remaining }, each a copied ScrollDelta. Positive x/y
moves content left/up. The deepest visible scroll region consumes each enabled
component within its own bounds; remaining components bubble to eligible
ancestors. Disabled axes pass their residual unchanged.

The whole vector request stages offsets before publication. Invalid coordinates/
components or malformed ancestor identity/chain preserve all offsets. Consumed
motion invalidates geometry and cancels held activation; subsequent geometry
input rejects until rebuild. Finite runtime guards remain active in optimized
unchecked builds. Quantized stored movement may differ by an ULP, but charged
input/residual never reverses component sign.

Keyed offsets survive rebuilds; shrink, direction change or axis disable clamps
candidate ranges/offsets only on commit. Cumulative x/y translation applies to
descendants before common clipping, text/image origins, caret/IME target values,
focus and hits. The scroller's own box stays in place. Border plus outer margins
supply direct-child scroll extents. Abort/failure retains prior committed output.

Input.Kind.WHEEL_HORIZONTAL appends to prior event IDs. Delta is a signed detent
value, independent of the pixel ScrollDelta API. Positive horizontal detents
scroll right; existing positive vertical detents scroll up. dispatch uses the
prototype 48-pixel sensitivity with axis-appropriate sign. Private Windows
conversion preserves signed screen/client coordinates and fractional detents;
raw WPARAM/LPARAM/handles remain private. Both wheel kinds participate in
modifier/chord cancellation; consumed motion cancels held activation. Native
line/page settings, gesture latching/momentum, touch/precision packets and
programmatic scroll handles/reveal remain. See [T69 validation](validation-history.md#validation-t69).


## Owned scroll handles and queued reveal

Initialize an address-stable ScrollRegistry with an App, then create ScrollHandle
owners through registry.create(). Use `.track_scroll(handle)` on a scrollable
container. The frame/binding retains an explicit internal owner; caller handles
still use clone/take/release and downgrade/checked upgrade. Assignment aliases a
lease and never retains. Close trees, release handles and close the registry
before closing the App; the registry attaches as an App resource. Registry and
App storage must outlive their handles.

Handles may exist before first layout. set_offset(ScrollDelta), scroll_to_top,
scroll_to_bottom, reveal_item(index,RevealOptions), scroll_to_item(index) and
scroll_to_top_of_item(index) queue one latest request. Requests apply during
prepaint against fresh geometry, clamp supported axes and consume only on
successful commit. Abort/failure preserves old output and the pending request.
A missing future child index remains pending. Top/bottom use physical signed
minimum/maximum on y; disabled axes remain zero.

RevealOptions selects NEAREST (default), START, CENTER or END independently on
x/y. Oversized nearest targets align physical start. Item indices address direct
children in current declaration order, including absolute children. reveal(id)
uses a generation-checked descendant identity and follows keyed reorder; stale
keys produce info.error at commit and do not redirect to reappearing generations.
Tree.reveal(id,options) validates and queues all tracked ancestors, returning
their count. Inner candidate scrolls settle before outer projection. Containers
that must adjust programmatically need their own tracked handle; unscrollable
clips and clamped/undersized viewports can still prevent complete visibility.

info returns copied offset/minimum/maximum, enabled axes, bound/pending status,
child count and error metadata. offset reflects current keyed state, including
wheel movement before rebuild. bounds and child_bounds(index) return copied
committed world geometry and reject stale layout. A handle retains logical
position across unbinding/rebinding with new range clamps; external owners can
retain a last snapshot after tree close. Detached stale geometry stays rejected
until republished.

A handle can reserve one active candidate and bind one tree at a time. Duplicate,
foreign-app/tree and stale admission rejects before publication. Request mutation
is blocked in relevant active frames, including one omitting the old tracker;
clone/release and committed-state reads remain available. Capacity is 64 objects/
256 leases per registry. No implicit destructor, enforced move, Arc or general
memory/thread-safety claim is made. Query/anchor extensions are described below;
fixed-height virtualization is described below; full upstream scroll facades remain. See [T70 validation](validation-history.md#validation-t70).


## Visible indices and logical scroll anchors

ScrollHandle.edge_item(ScrollAxis,ScrollEdge) and top_item/bottom_item/left_item/
right_item query physical viewport edges. Leading intervals include start and
exclude end; trailing intervals exclude start and include end. First declaration
index wins overlapping coverage. Gaps choose the closest physical following
child, or the furthest preceding edge when none follows. Empty content returns
zero. These scans support arbitrary declaration order and reverse layouts.

visible_items(uint[] output) returns a count and fills only that prefix with
strict positive-area border/viewport intersections in declaration order. A short
slice rejects before writes. It describes the full local rectangular viewport,
not ancestor clipping, occlusion or global visibility. Geometry queries reject
stale layout under the same checked handle/thread contract as bounds.

logical_position(axis=VERTICAL,edge=START), logical_scroll_top/bottom/left/right
return ScrollAnchor { index, offset }, where offset is the signed child edge
minus viewport edge. max_offset returns the retained maximum offset value.
restore_anchor(anchor,axis=VERTICAL,edge=START) queues restoration against fresh
layout on that axis only. Other axes remain unchanged; the usual range clamp,
missing-index wait and commit-only publication apply. An anchor follows current
index order; keyed reveal remains the identity-based operation. See
[T71 validation](validation-history.md#validation-t71).

## Fixed-height uniform lists

Frame.uniform_list(parent, description, UniformListSpec, ScrollHandle) admits a
vertical clipped container. UniformListSpec contains count, positive item_height,
overscan and flipped. The caller supplies the fixed row height; representative
measurement is described below, and variable-height lists remain separate work.
The description supplies the usual viewport size, padding, margins, background
and border. Rows fill the viewport width by default; optional unconstrained width
and horizontal scrolling are described below. Row gaps remain unimplemented.

```c3
tree.@frame(viewport, el::box((el::Key)1,0).column(0,0); el::Frame frame)
{
    el::Node list=frame.uniform_list(frame.root()!,
        el::box((el::Key)2,200),{1000000,20,1,false},scroll)!;
    frame.layout()!;
    frame.@uniform_rows(list; uint index, el::Node row)
    {
        // Read the model at index and add its elements beneath row.
        (void)frame.add(row,el::box((el::Key)7,20).label("Row",1,ui::rgb(0xffffff)))!;
    }!;
    frame.prepaint()!; frame.paint()!; frame.commit()!;
}!;
```

The callback runs once per materialized row in physical top-to-bottom order.
flipped maps this to descending logical indices. Each wrapper is a clipped column
with key (Key)index+1. Children use ordinary sibling keys beneath it. Identity
follows the logical index, not an application record identifier: shifted model
indices do not automatically track records. Retained indices keep their IDs;
omitted rows retire through the normal frame generation rules.

Flipped startup and direction changes also adjust the viewport using committed
handle history, as described below. An explicit queued physical offset/endpoint
can override that placement.

Call layout before @uniform_rows and materialize every list before prepaint.
The callback may add elements or named context inside its current row. It may
admit nested uniform lists, whose scopes run after the parent scope completes.
It cannot add siblings to an ancestor, enter layout/prepaint, or directly add
children to a list. A failed or early-exited scope cannot publish an incomplete
frame, even when its caller catches the fault. Use the surrounding @frame scope
for ordinary cleanup. finish is for frames that need no intermediate row scopes;
uniform lists use the explicit phases shown above.

The same owned ScrollHandle supplies logical children_count, child_bounds,
scroll_to_item/top_of_item, reveal_item, top/bottom edge queries, visible_items
and logical anchors across the full model. set_offset and physical top/bottom
requests select the next materialization. Missing future indices stay pending.
Keyed reveal addresses a currently retained ElementId, including descendants,
and supports tracked normal/virtual ancestors. A stale key reports the existing
checked diagnostic on commit. Requests and uniform metadata publish only on
commit; abort retains the previous output and pending request.

Descendant reveal reserves at least one guard row on either side of the coarse
row-aligned range, because exact alignment of an inset child can expose an
adjacent row. These rows count against the same frame capacity. Prepaint still
rejects a final viewport outside the materialized range, for example when a
target lies far outside its clipped fixed-height row. After layout, transient
row bounds use the nearby virtual base; use bounds after prepaint or committed
handle queries for translated world geometry.

uniform_info returns copied spec and the physical half-open rendered range
[first,end). Geometry queries reject stale layout. Visible indices exclude
overscan and preserve physical callback order, including descending logical
indices when flipped. They describe the full local viewport, not occlusion or
ancestor clipping. Horizontal edge queries use the first physical model row as
the tie winner because all rows span the same horizontal interval.

Only materialized rows occupy the prototype's 64-node/4096-byte text/16-level
frame budgets, including wrappers and descendants. Insufficient space rejects
the frame rather than omitting visible rows. Indices/ranges use bounded integer
arithmetic; range selection, model displacement and reveal use double
intermediates. Layout uses a nearby virtual base before float placement. Public
scroll offsets remain floats: admission rejects row spacing below the float step
at model extent, and layout rejects steps wider than a positive viewport. The
maximum rounds downward if needed to remain inside the exact range. These are
runtime checks in both optimized modes, not arbitrary-precision scrolling.
See [T72 validation](validation-history.md#validation-t72).

## Representative uniform-row measurement

Frame.measured_uniform_list(parent, description, UniformMeasureSpec, ScrollHandle)
uses one representative row's layout height for the whole model. Its spec has
count, measure_index, overscan and flipped. After initial layout, the scoped
@measured_uniform_rows operation first invokes the shared builder for the sample
in a temporary frame, then invokes it for each materialized actual row.

```c3
tree.@frame(viewport, el::box((el::Key)1,0).column(0,0); el::Frame source)
{
    el::Node list=source.measured_uniform_list(source.root()!,
        el::box((el::Key)2,200),{.count=1000000,.measure_index=2,.overscan=1},scroll)!;
    source.layout()!;
    source.@measured_uniform_rows(list; el::Frame frame, uint index, el::Node row)
    {
        // Read the model at index; build using the supplied frame in both passes.
        (void)frame.add(row,el::box((el::Key)7,0).height(el::content())
            .inset(4).shaped_label("Row",16,ui::rgb(0xffffff)))!;
    }!;
    source.prepaint()!; source.paint()!; source.commit()!;
}!;
```

The sample index clamps to count-1. An empty model invokes no builder and reports
zero sample width/height/index. A nonempty model requires a finite positive sample
height. The sample wrapper fills the assigned content width and obtains its
natural content height through the existing layout engine, including padding,
text/image intrinsic sizing and responsive wrapping. All actual wrappers then
use this uniform height. Choose a representative that fits the model's uniform
row contract; differing per-row heights are not a variable-height list.

Both callback passes permit construction only below their supplied row. Use the
supplied frame rather than a captured source frame. Callbacks may run for an
offscreen sample and again for that index if visible. They are not pure: explicit
application/model side effects are the caller's responsibility. Avoid treating a
builder invocation as a row becoming visible or as a one-time initialization.
Sample nodes/frames are temporary and never become retained element identities.

The sample has separate node/text/image capacity and cannot enter prepaint or
publish actions, hits, IDs or scroll bindings. Tracker descriptions still validate
App/lease identity, but acquire no frame/binding pins and consume no requests.
This lets the shared builder describe a nested scroller already bound to the
actual tree. The temporary tree detaches from the App on normal/fault scope exit.
The actual frame retains its ordinary capacity, ownership and abort rules.

For lists whose intrinsic sizes affect one another, use the separate operations:
initial layout, @measure_uniform(list; Frame frame,uint index,Node row) for each
measured list, then @uniform_rows(list; uint index,Node row) for each list. Reuse
the same application row-building function in those scopes. Measurement relayout
incorporates the full model height into existing intrinsic/min/max/flex sizing
when UniformSizing.INFER is selected. Auto uses its styled/parent-allocated box.
Final measured row width must stabilize; prepaint rejects any already materialized
viewport whose dimensions subsequently change. Aborting retains the prior scene
and queued requests. These checks report unsupported dependencies explicitly;
there is no automatic callback retry. Sizing modes are described below; full
Taffy sizing semantics remain unclaimed.

ScrollHandle.uniform_info().measurement contains enabled, index, width, height
and natural_width.
enabled distinguishes measured mode from explicit-height mode. Its index is the
actual clamped sample index; size is zero for an empty measured model. Metadata,
logical offsets and request consumption publish together only on commit. Row
measurement runs each frame; it does not imply a cross-frame layout cache or
performance qualification. Windows shaped text uses the selected DirectWrite
backend; the portable test adapter deliberately has no shaper. See
[T73 validation](validation-history.md#validation-t73).

## Uniform-list horizontal width modes

Both uniform_list and measured_uniform_list accept a final optional
UniformListOptions value with horizontal and content_width, plus sizing described
below. The default
UniformWidth.FIT_LIST retains the existing viewport-width layout and disables
horizontal scrolling. UniformWidth.UNCONSTRAINED enables a shared wider row
width and the existing horizontal scroll pipeline.

```c3
el::UniformListOptions options={.horizontal=el::UniformWidth.UNCONSTRAINED};
el::Node list=source.measured_uniform_list(source.root()!,
    el::box((el::Key)2,200),{.count=1000000,.measure_index=2},scroll,options)!;
```

In measured unconstrained mode, the selected sample first supplies its natural
intrinsic width. Nonzero percentage widths contribute intrinsic content width for this
isolated pass, so a row with width(percent(1)) can measure its child widths and
gaps. Zero percent retains definite zero sizing and its min/max constraints.
The sample then lays out at max(viewport width, natural width, content_width)
to determine height. Actual rows use that same shared width. During definite
sample/actual layout, percentage lengths follow the existing ordinary rules.
This is the prototype's selected intrinsic model, not full CSS/Taffy MaxContent.

content_width is an optional explicit minimum, in content pixels. It must be
finite/nonnegative and may be positive only in unconstrained mode. Explicit-height
uniform_list has no representative measurement, so this minimum supplies its
wider content width. In measured mode it can widen the natural result. Empty
models contribute no natural/minimum overflow; rows otherwise fill at least the
viewport. In Infer mode, natural width also contributes to a content-sized list's
own width, subject to the existing description constraints and parent layout.

uniform_info contains options and resolved content_width. Its measurement.width
reports natural width in unconstrained mode and assigned viewport width in fit-list
mode; measurement.height reports the actual sample layout height. These values,
offset/ranges and request consumption publish together only on commit. Width/mode
changes can alter wrapping and clamp x independently of y. Aborted changes retain
the previous geometry and pending requests; switching to fit-list clears x at commit.

Horizontal scroll_by/wheel input, set_offset, keyed nested reveal and anchors use
the existing two-axis rules. child_bounds(index) includes x translation and the
full row width, including omitted model rows. Horizontal edge indices choose the
first physical model row because all rows share the same x interval. Left/right
logical anchors describe that shared interval and restore on the selected axis
without changing y. Local visible indices retain the existing vertical range and
ancestor/occlusion limitations.

reveal_item aligns the full row on both enabled axes. Its nearest policy aligns
an oversized row to physical start, so scroll_to_item/top_of_item can reset x for
a wide row. Physical scroll_to_top/bottom change y only; one-axis anchor restore
also preserves the orthogonal offset. Keyed reveal can instead align a retained
child or end slot and resolves tracked ancestors from inside outward.

Typed mode/finite minimum validation occurs before admission. Both axes retain
runtime extent/precision guards, stale-layout rules and the materialized frame
budgets. No native ABI or input injection is added. Complete Infer/Auto sizing,
decorations, variable-height lists and live/performance qualification remain.
See [T74 validation](validation-history.md#validation-t74).

## Uniform-list Auto and Infer sizing

UniformListOptions.sizing selects UniformSizing.AUTO or UniformSizing.INFER.
Auto is the default, matching the pinned GPUI ListSizingBehavior. It supplies no
model-derived intrinsic box dimensions: explicit lengths, constraints, parent
cross stretch or flex growth determine the viewport. A column child with content
height and no growth can therefore have zero content height even for many rows.

Infer supplies the full model height as a preferred content size and representative
natural width as a preferred width. A content-sized height is capped to the
assigned containing box's available height after margins and unpaired absolute
insets. List padding contributes to preferred border height. Intrinsic measurement
does not impose that cap: a content-sized ancestor can carry the full preference
until its own constraints or parent allocation resolve it.

```c3
el::UniformListOptions options={.sizing=el::UniformSizing.INFER};
el::Node list=source.measured_uniform_list(source.root()!,
    el::box((el::Key)2,0).height(el::content()),{.count=1000000},scroll,options)!;
```

Explicit pixel/percentage heights retain their ordinary meaning in both modes.
Min/max constraints can override the content preference or available cap. Parent
cross stretch and paired absolute anchors can fill a larger box; nonstretch
alignment preserves a small inferred preference. Existing grow/shrink weights
still govern sharing space with siblings. For example, an inferred list can use
shrink() beside a header/footer, while an Auto list can use grow(). This engine's
flex weights are opt-in; selecting Infer does not implement Taffy's default flex
shrink or all available-space rules.

This changes the earlier prototype's implicit item-sized behavior. Content-sized
callers should select Infer explicitly. Existing fixed/percentage viewport styles
continue to work in Auto. Empty content still honors padding, constraints and
explicit allocation. Fixed caller-height lists know no representative width;
their Infer width can use an unconstrained explicit content minimum or a styled
width. Measured Infer lists obtain natural width in fit-list mode as well.

Representative construction still invokes the callback once. A bounded controller
can relayout that same sample graph and the source frame until assigned row width
and height agree. It does not retry the user builder. This handles responsive
feedback such as a wrapped parent changing the list's width after its height is
known. Unsupported cycles report LAYOUT_UNSTABLE. Lists that affect one another
should still be measured before any of them are materialized.

measurement.natural_width reports the intrinsic sample width when measured in
Infer or unconstrained horizontal mode; it is zero when that pass was unnecessary
or the model is empty. measurement.width retains the horizontal-mode meaning
described above. Sizing mode, natural width, final sample size and viewport/range
publish with the existing snapshot at commit. Abort and failed admission preserve
the previous scene, identities and pending scroll requests. Forged sizing values
are rejected through normal runtime guards in both optimized modes.

The frame budgets and local visibility rules remain. Selected Auto/Infer behavior
does not establish full Taffy/GPUI layout/facade parity, live scrolling or broad
performance qualification. See [T75 validation](validation-history.md#validation-t75).

## Uniform-list decorations

Frame.uniform_decoration(list, key) declares a keyed decoration root during BUILD,
before that list materializes. Build its ordinary element subtree with the scoped
@decorate_uniform operation after model prepaint, then prepaint again before
painting. The declaration returns a typed Node; no callback object is retained.

```c3
el::Node list=frame.uniform_list(frame.root()!,
    el::box((el::Key)2,200),{1000000,20,1,false},scroll)!;
el::Node guide=frame.uniform_decoration(list,(el::Key)50)!;
frame.layout()!;
frame.@uniform_rows(list; uint index, el::Node row)
{
    (void)frame.add(row,el::box((el::Key)7,20).label("row",1,ui::rgb(0xffffff)))!;
}!;
frame.prepaint()!;
frame.@decorate_uniform(guide; el::UniformDecoration context, el::Node overlay)
{
    for (uint index=context.first;index<context.end;index++)
    {
        ui::Rect row=context.row_bounds(index)!;
        (void)frame.add(overlay,el::box((el::Key)index+1,row.height)
            .absolute().left(el::px(4)).top(el::px(row.y)).width(el::px(1))
            .bg(ui::rgb(0x888888)))!;
    }
}!;
frame.prepaint()!;
frame.paint()!; frame.commit()!;
```

UniformDecoration contains first/end/count, item_height, content_width, viewport,
offset and flipped. first/end is the ascending logical half-open visible range,
excluding overscan. flipped changes row positions rather than that range order.
offset uses the existing positive scroll convention. viewport is local
{0,0,width,height}; the root fills the padded content viewport. row_bounds(index)
returns a full model row rectangle in those local coordinates, including horizontal
translation and partial rows. It subtracts model displacement with double
intermediates before float conversion. A missing index or invalid arithmetic
rejects through normal runtime guards.

Decorations paint and receive hits after rows, in declaration order regardless of
builder order, and clip to the content viewport. They do not contribute model
count, intrinsic size, extent or row measurement. An empty model skips the callback
and retires previous decoration children. For an empty-state widget, use ordinary
elements outside the list decoration mechanism.

Each scope can add only below its supplied overlay. It leaves the frame in LAYOUT;
call prepaint before another decoration scope or paint. Nested virtual lists may
be declared in the builder, materialized after it, then prepainted before their
own decoration scopes. Nested regular scroll handles retain the ordinary explicit
frame/binding pin contract. Every declared decoration must complete once. Failed
or early-exited scopes cannot reopen or publish partial children, even after a
caught error and another prepaint; abort the surrounding frame.

Incremental prepaint keeps existing row/root IDs stable. Old children beneath
pending declared roots reserve slots, then match their committed paths or retire
on omission. New keys receive fresh generations. Those reservations and internal
group/root nodes share the existing frame/path budgets; capacity failures reject
atomically. The reserved path is [list path, UNIFORM_DECORATIONS, decoration key],
with ordinary child keys underneath. Prefer keeping the declaration Node and
querying Frame.id after prepaint when assembling identity references.

Keyed reveal waits for an old decoration target while its declared subtree is
pending. After construction it validates the actual candidate target. The uniform
owner preserves its model scroll offset for a decoration; other tracked ancestors
and nested scrollers can reveal it using viewport-local geometry. Omitted targets
consume the request with the usual stale diagnostic. All identity/scene/snapshot/
request publication remains commit-only, and abort retains the previous frame.

GPUI's trait supplies a scrolled bounds origin. This C3 value API uses a viewport-
local root and row_bounds/positive offset to express scrolled decorations without
large-coordinate cancellation. It does not retain GPUI trait/entity callbacks or
claim full facade, variable-height, live or performance parity. See
[T76 validation](validation-history.md#validation-t76).

## Uniform-list vertical scroll strategies

ScrollHandle.scroll_uniform_to(index, UniformScrollOptions) queues a uniform-list
request. Options contain strategy, offset_rows and strict. The default strategy
is UniformScrollStrategy.NEAREST, with zero row offset and non-strict behavior.
Other strategies are TOP, CENTER and BOTTOM.

```c3
scroll.scroll_uniform_to(42,{
    .strategy=el::UniformScrollStrategy.TOP,
    .offset_rows=2,
    .strict=true,
})!;
```

This API requests only a vertical change. It preserves x when the current layout
still admits it; ordinary range/axis changes can still clamp x. It uses the fresh
measured row height and current keyed offset at the next frame, rather than stale
world geometry. Flipped lists map the logical target to its physical row first.

Let T be the physical item top, H its height, V the viewport height, S the current
positive scroll position and M=H*offset_rows. A non-strict request leaves the
position unchanged when T >= S+M and T+H <= S+V. Otherwise the selected target is
clamped to the actual list range:

| Strategy | Target vertical position |
|---|---|
| TOP | T-M |
| CENTER | T+H/2-(V+M)/2 |
| BOTTOM | T+H-V |
| NEAREST | TOP if above the leading threshold, otherwise BOTTOM if below the viewport; unchanged if neither applies |

strict applies the requested placement even when an item is already eligible.
NEAREST still leaves an eligible row in place under strict mode. Its leading
check wins when both edges are outside, including oversized-row cases. These are
the pinned uniform-list rules, distinct from generic reveal's unconditional
oversized-start policy. The pinned implementation uses row offset for leading
eligibility and top/center placement; BOTTOM itself uses the actual viewport end.

| Operation | Axis/placement behavior |
|---|---|
| scroll_uniform_to | Uniform-only vertical policy above, optional strict alignment and row offset |
| reveal_item / scroll_to_item | Existing generic full-row reveal on both enabled axes |
| scroll_to_top / scroll_to_bottom | Existing physical vertical range endpoints |
| restore_anchor | Restores the selected axis and preserves the other |

Requests may be queued before binding. An empty model or missing future index
retains the request until that model row exists; this follows the project's
existing future-index contract. A bound regular scroller rejects immediately with
NOT_UNIFORM_LIST. If an unknown prebind target later commits to a regular scroller,
the request is consumed with that fault in info().error rather than reinterpreted
as a generic child index.

The latest queued request replaces the previous kind. Queue validation checks
lease/App/thread, active-frame exclusion, revision and strategy before mutation.
Row-offset multiplication and placement use double intermediates. Failed/aborted
frames preserve the old scene, measured size, offset and request. Consumption and
snapshot publication happen only at commit, including frames with multiple
decoration prepaint passes. Existing clone/take/release and weak-upgrade rules
apply; no extra owner wrapper or implicit retain is introduced. See
[T77 validation](validation-history.md#validation-t77).

## Flipped uniform viewport transitions

The flipped field in UniformListSpec or UniformMeasureSpec supplies the desired
direction for each frame. With no previously committed uniform layout, flipped
starts at the fresh physical maximum, so low logical indices are visible. The
maximum is zero when content fits the viewport. Unflipped startup retains the
handle's normal clamped physical offset.

When direction differs from the last committed uniform layout, planning computes
new_y = old_content_height - old_content_viewport_height - current_y, then clamps
it to the new range. The current offset includes scroll input since the last
frame; the dimensions come from that previous committed uniform layout. If count,
row height or viewport also change, they determine the new clamp rather than
replacing the old dimensions in the reflection formula.

On unchanged representable geometry, this reverses the visible logical span while
retaining the same row keys, element IDs and focus. Partial edge intervals exchange
ends. It does not vertically mirror row contents. x is not reflected; ordinary
fresh range/axis changes can still clamp it.

Queued offset, endpoint, logical strategy and anchor/reveal requests evaluate after
this seed and can override it. A horizontal-only anchor leaves the reflected y
alone. A missing future index can remain pending while direction/viewport commit.
Decoration reveal preserves the model position, and decoration context observes
the final reflected/request-adjusted range. Incremental prepaint does not reflect
again.

This extends the earlier physical-order-only behavior. To explicitly start a
flipped list at its physical top, queue scroll_to_top or set_offset({x,0}) before
the frame. Normal request precedence applies to initial placement as well.

ScrollHandle.uniform_flipped() returns the last committed uniform direction,
defaulting to false before any uniform commit. It checks the owning lease/App/
thread but does not require fresh world geometry. It remains available after
omission, tree close or a regular scroller binding; it describes uniform history,
not whether the current binding is uniform. Use uniform_info for current uniform
geometry. That query still rejects a regular binding or stale layout.

History is independent handle-owned numeric state. A regular binding changes the
current base offset but retains the previous uniform dimensions for a later
reflection. The closed tree is not retained by this state. Failed/aborted frames
leave history, scene and pending requests unchanged. An empty uniform commit
records history too. Later growth or resize in the same direction retains/clamps
the physical offset rather than automatically following the tail; use an explicit
scroll request for that policy.

The previous model height is stored in double precision and the viewport height
as its actual float size. Reflection uses those dimensions, not the rounded
maximum offset. Nearby row geometry still uses the existing double subtraction
before float placement. Public offsets remain floats, so arbitrary pixel-perfect
reflection outside their representable range is not claimed. See
[T78 validation](validation-history.md#validation-t78).

## Variable-height measurement index

ui::list provides the variable-height measurement foundation independently of
transient frames. The element integration below consumes its known sizes/hints;
the uniform-list API remains available for uniform models.

```c3
import gpui, ui::list;
alias lists = module ui::list;
gpui::App app; app.init()!!;
defer app.close()!!;
lists::Registry registry; registry.init(&app)!!;
defer registry.close()!!;
lists::State state = registry.create(3)!!;
defer state.release()!!;
state.hint_uniform_height(20)!!;
lists::Size[3] sizes = {{100, 10}, {100, 35}, {80, 0}};
state.cache_measurements(0, sizes[..])!!;
lists::Position position = state.locate(15)!!; // item 1, offset 5
double prefix = state.prefix_height(2)!!;      // 45
state.splice(0, 0, 2)!!; // two unknown rows; existing IDs/sizes survive
```

Registry storage must stay at the same address and outlive handles. It attaches
to one App and prevents App shutdown until explicitly closed. State.clone creates
an independent lease; assignment aliases one lease. take clears its source;
release retires that lease. downgrade/Weak.upgrade check generation and App thread
without extending lifetime. Closed/foreign/moved/stale access rejects through
ordinary runtime branches in checked and unchecked builds. There are no implicit
destructors or compiler-enforced moves.

The index stores up to ITEM_LIMIT (4096) rows. Item contains a model-local ItemId,
Size with float width/height, and known/measured flags. Unknown means no size is
available; it contributes zero to the known-height sum and increments unknown.
A genuine measured or hinted zero-height row is known and does not increment
unknown. Summary contains count, measured, unknown, double height and maximum
known float width. Hints contribute geometry without claiming measurement.

| Operation | Behavior |
|---|---|
| summary / range_summary(first,end) | Copied total or half-open range aggregate |
| item(index) / copy_items(first,end,output) | Copied item metadata; short output rejects before writing |
| prefix_height(before) | Sum before index; unknown prefix rejects UNKNOWN_HEIGHT |
| locate(offset) | Half-open height lookup; exact boundary selects next positive-height row, skips zeros; total returns Position{count,0} |
| pixel_offset(Position) | Positive distance from item top plus prefix; validates item/sentinel and known prefix |
| cache_measurements(first,sizes,ready=true) | Copies dimensions; ready=false stores provisional hints |
| hint_uniform_height(height) | Fills unknown sizes with width 0/height; retains every known size and marks all rows unmeasured |
| remeasure_items(first,end) / remeasure | Marks selected/all rows unmeasured, preserving IDs and size hints |
| splice(first,end,count) | Replaces range with fresh unknown rows; surviving IDs/measurements remain |
| reset(count) / reset_with_uniform_height(count,height) | Replaces all rows and assigns fresh IDs; optional uniform hints |
| revision | Monotonic model publication revision |

Position.offset is a nonnegative distance into a row, unlike the existing
elements::ScrollAnchor signed edge displacement. locate requires all heights
known, accepts the closed interval [0,total], and returns the end sentinel for an
empty/all-zero list. pixel_offset accepts an item offset in [0,item height] or
the end sentinel with offset 0. These queries do not claim measured accuracy when
the cache contains hints. No world viewport bounds are implied.

Dimensions must be finite and nonnegative. The total's double spacing must not
exceed the smallest binary quantum in any positive cached height, so all cached
height sums remain exact. A row whose magnitude is large enough can still have an
unrepresentable fractional part; that edit rejects PRECISION. This check also
handles subnormal float heights. Index positions beyond float pixel precision do
not establish frame/scroll renderability.

Nonempty edits copy/rebuild private value storage and publish once and invalidate
the App. Validation, precision, capacity and serial/revision exhaustion preserve
old data, IDs and revision. Empty splice/measurement/remeasure ranges are no-ops;
reset always replaces the model, including an empty reset. Row IDs never wrap or
revive within a model. Queries are logarithmic; edits use bounded linear work and
an extra candidate allocation. No borrowed row slice escapes and generic lease
value reads reject the disposable allocation at compile time.

The index checks are recorded in [T79 validation](validation-history.md#validation-t79). Frame
integration adds a private candidate rather than publishing measurements during
layout; the details and remaining facade work follow.

## Variable-height row frames

Frame.variable_list(parent,description,model,scroll,options={}) captures a
ui::list::State for one frame. The measured builder can discover initially unknown
rows; callers may also populate dimensions with cache_measurements or supply
estimates with hint_uniform_height. The cached-only builder requires known sizes.

```c3
import ui, ui::list, ui::elements;
alias el = module ui::elements;
fn void? render_rows(el::Tree* tree, ui::list::State model, el::ScrollHandle scroll, bool ready=true)
{
    tree.@frame({0, 0, 320, 240}, el::box((el::Key)1, 0).column(0, 0); el::Frame source)
    {
        el::Node list = source.variable_list(source.root()!,
            el::box((el::Key)2, 240), model, scroll, {.overdraw = 32})!;
        source.layout()!;
        source.@measured_variable_rows(list; el::Frame frame, uint index, el::Node row)
        {
            frame.variable_row_ready(row, ready)!;
            (void)frame.add(row, el::box((el::Key)7, 10 + (float)(index % 3) * 5)
                .bg(ui::rgb(0x225588)).on_click((ui::Action)(index + 1)))!;
        }!;
        source.prepaint()!; source.paint()!; source.commit()!;
    }!;
}
```

The shared builder first receives an isolated sample Frame, then the actual
Frame for each selected row. Sample rows use content height at the assigned
width; their descendants determine actual height. Newly exposed rows are sampled
until coverage and width settle. Samples can run again if width changes; builders
must not depend on a callback executing once. Natural width is measured for
UNCONSTRAINED mode. Default VISIBLE mode permits 64 sample calls; explicit ALL
permits 8192, including width retries, followed by a readiness check. Exhaustion
rejects the frame. Sample trees do not consume the actual frame's node, text or
atlas storage and close on normal/fault exits.

For caller-maintained cached dimensions, use
source.@variable_rows(list; uint index,Node row). The callback uses source to add
descendants. It rejects UNKNOWN_HEIGHT if any model row is still unknown. Its
wrapper height comes directly from the model; it does not write measurements
back. Both builders clip rows, skip zero-height wrappers, enforce
subtree build scopes and reject a retry after an incomplete builder. The 64-node
frame budget includes root, list, one model namespace, row wrappers and children.
The model budget remains 4096. These bounds are prototype limits, not upstream
capacity or performance parity.

VariableListOptions contains nonnegative pixel overdraw, horizontal of type
ListWidth (FIT_LIST default / UNCONSTRAINED), content_width (unconstrained minimum
only), sizing of type ListSizing (AUTO default / INFER), and measuring of type
ListMeasuring (VISIBLE default / ALL). AUTO contributes no model intrinsic
size; INFER contributes cached model dimensions and caps content height to the
available space under existing style constraints. FIT_LIST uses viewport width.
UNCONSTRAINED takes the maximum viewport/cached natural/explicit minimum width and
enables horizontal scrolling. Measured width/mode changes invalidate offscreen
measurement flags while preserving size hints; visible rows are sampled afresh.
UniformWidth/UniformSizing remain aliases of the shared values.

Model edits are blocked with list::FRAME_BUSY while its capture exists. Duplicate
capture in another list/frame also rejects. The frame owns a cloned lease, so the
caller can explicitly release its own owner; the model remains alive through the
frame. Public queries still read committed cache values. A successful commit
publishes changed measurements in one revision together with scroll geometry and
the scene. Aborted paint or sample/visible/layout/capacity/precision failure leaves
the old cache and pending requests intact. This covers normal/fault exits, not
panic unwinding or memory safety. There are no implicit retains or destructors.

Rows use a model identity namespace and stable model-local IDs. A splice before
the visible row preserves its identity and positive intra-row scroll distance.
If the anchor is removed, the fallback starts after the nearest old predecessor
that survives, including replacement rows. Reset returns to the start. Explicit
queued requests take precedence. This retains currently materialized row IDs and
focus; retaining an offscreen focused item is still pending.

ScrollHandle children_count, child_bounds, visible_items, edge-item and signed
logical-anchor queries cover the full model rather than the materialized subset.
Queued physical offsets/endpoints, logical item/index anchors, keyed descendant
reveal and future indices reuse the existing request/commit rules. Nested
scrolling passes residual motion to ancestors. The geometry snapshot owns copied
values and can remain readable after the model's final lease/registry closes.
Stale world geometry after live scrolling rejects until a successful rebuild.
variable_info returns copied count, coarse first/end materialized range (which can
span skipped zeros or unknown gaps), content width, model revision, unknown count
and known_height, plus provisional for the current measurement pass.
ScrollSnapshot.estimated is true when any row lacks a completed
measurement, including unknown rows or supplied size hints. Its numeric range is
then based on currently known sizes, not a complete measured extent.

Double prefixes are rebased before float row placement. Positive row heights must
resolve at the aggregate float scale, and the maximum offset's spacing must fit
the viewport. A double index can therefore be valid while rendering rejects its
precision. Public scroll offsets remain floats. No arbitrary pixel-perfect
large-coordinate behavior is claimed.

The original frame integration checks are in [T80 validation](validation-history.md#validation-t80).

## Unknown-height discovery and measurement modes

The default measured builder visits the logical viewport and pixel overdraw by
index. It samples unknown rows instead of assigning a made-up uniform height,
walks backward to fill a viewport near the end, and discovers an adjacent positive
row at each frontier. Unvisited rows remain unknown in the committed model.
Logical item/anchor/end requests can jump directly to distant rows without
callbacks for the unknown prefix. Physical pixel requests must discover their
required prefix and can exceed the visible-only work budget; rejection preserves
the request and old model/frame.

Nearest requests sample the target before checking visibility. A known target
across an unknown inserted gap cannot be classified as already visible from a
collapsed prefix. Oversized nearest targets align at the start. Exact keyed
descendant alignment retains adjacent row materialization after discovery.

Use {.measuring = ListMeasuring.ALL} to measure every item before constructing
visible rows. It supports a complete measured extent without caller-supplied
hints, at the cost of callbacks for the entire bounded model and possible width
retries. At unchanged width it reuses completed offscreen measurements, retries
unmeasured/unfinished items and samples visible rows afresh. Width/mode changes,
reset, splice and explicit remeasurement invalidate compatible portions of the
cache. The actual frame node budget still applies only to materialized rows.

Unknown status remains distinct from an actual zero-height measurement. A zero
viewport skips lazy samples and retains unresolved requests. An Infer content
viewport with available width can bootstrap from its first unknown sample and
grow through normal capped layout. Real zero-height discovery can finish with no
row wrappers. Long runs of unknown zero heights can exhaust the default sample
budget; ALL provides an explicit bounded full-model path.

For partial models, child_bounds rejects UNKNOWN_HEIGHT for an unknown row or a
distance from the rendered interval through unknown rows. Bounds within a
contiguous known interval around the viewport remain available even when an
absolute model prefix is unknown. Public model prefix_height continues rejecting
unknown prefixes. Edge queries also reject a selected unknown row. Full logical
count remains available, and visible_items reports actual positive visible rows.

Until the model is complete, scroll offsets/ranges use the known-height coordinate
system. Physical wheel residuals/clamps follow that known range; discovering
frontier rows on a later frame extends it. Exact input/endpoint routing through
undiscovered content is not implemented. Use complete measurements when an exact
full-model pixel range is needed. No full gesture policy or upstream list parity
is implied by lazy discovery.

The discovery checks are in [T81 validation](validation-history.md#validation-t81).

## Measurement readiness and completed cache reuse

Inside a shared measured row builder, call Frame.variable_row_ready(row,ready) to
declare whether the measured dimensions are stable. The declaration defaults to
true and can be made once per row scope. A false sample stores known dimensions
with measured=false. These dimensions remain usable hints and the row retries
when selected in a later frame. Known zero-height unfinished rows remain eligible
for sampling, so a placeholder can eventually become ready or grow.

The declaration belongs to the current row wrapper, not its descendants, siblings
or the frame root. Wrong phase/provenance, expired authority, another App thread,
duplicate declaration and cached-only builders reject through runtime checks.
The actual builder may repeat the same declaration; if it declares a value that
disagrees with the accepted sample/cache readiness, LAYOUT_UNSTABLE rejects the
frame. An omitted actual declaration preserves the sample decision. A failed or
aborted frame leaves old cache, metadata, scene and request consumption intact.

variable_info().provisional means at least one latest fresh sample at the current
width declared not-ready during this pass. ALL can therefore report provisional
because of an offscreen retry. It differs from info().estimated, which covers the
entire model's incomplete measurement state. A cached-only frame can have
estimated=true and provisional=false because it made no fresh declarations.
Superseded-width samples do not poison final pass status after reconciliation.

At unchanged width ALL schedules missing/invalidated measurements, not every
completed offscreen row. Visible rows still receive fresh samples. For example,
the focused 96-item fixture performs 96 initial samples and three on the next
unchanged frame. Invalidating one offscreen item schedules it alongside those
three visible samples. A splice retains completed surviving sizes, and width or
horizontal-mode changes force incompatible dimensions to be measured again.
This is callback-count evidence, not broad performance qualification.

The per-frame sampled set prevents a not-ready result from being polled repeatedly
at the same width in one frame. When unfinished dimensions and readiness remain
unchanged, publishing another such frame does not itself invalidate the App again.
The consumer must request a frame when readiness or content changes; call
remeasure_items for changed offscreen content whose completed cache is invalid.

Readiness controls measurement hints/retry and metadata. T83 adds the provisional
logical-anchor and pending-end behavior below. A retained readiness
callback facade, proportional remeasurement anchors, bottom alignment/follow-tail,
offscreen focus, undiscovered-frontier input policy, scroll handlers/scrollbar
drag and full upstream facade remain. See [T82 validation](validation-history.md#validation-t82).

## Provisional logical positions

variable_info().pending is a copied VariablePending value with anchor/end flags,
logical index and double offset. An unfinished measured viewport can retain its
logical row and within-row position instead of pulling earlier rows into view
when temporary dimensions shrink. A zero-height hint keeps that model-local
identity even though physical pixel lookup may identify another visible row.
Once ready, the saved within distance clamps to the final row and normal backward
fill/range clamping resumes. The offset is a logical intent before physical
clamping; aligned requests can make it negative. Geometry queries continue to
describe actual committed bounds, not the pending intent.

To preserve a representable provisional position, the temporary maximum can
extend beyond max(known_height-viewport_height,0), bounded by known content height.
The model remains estimated; this is not native overscroll or complete gesture
policy. Pending logical distance can survive even when current hint bounds force
physical clamping. Compatible rebind and cached-only frames retain unfinished
intent. Caller-completed cached dimensions settle it. Removal/reset or a different
model cannot revive its old authority.

An unfinished end viewport fills using measured hints and keeps its end request
until required rows are ready. A provisional ALL sample outside that viewport does
not keep an otherwise settled end pending. This is a one-shot end request, not
automatic follow-tail. Other valid explicit vertical requests can also remain
queued while their viewport is provisional. Exact keyed child alignment waits,
then materializes enough neighboring height to cover its final placement.

Consumed live vertical motion retires old pending intent and cancels its retained
request only when the request revision still matches. Horizontal motion retains
vertical intent, and a newer explicit request is preserved. Affected tracked
leases are preflighted before input changes offsets or cancels intent. Faults or
aborted frames preserve the old pending metadata/cache/requests/scene. Runtime
App/thread/lease/frame guards remain active in unchecked builds. See
[T83 validation](validation-history.md#validation-t83).

## Font selectors

`text::Font` owns bounded copied UTF8 family bytes plus weight/slant/stretch.
`Element.font` captures the value before layout; Atlas shaping/geometry APIs accept
the same optional selector. Windows resolves installed primary families explicitly;
missing-family errors preserve committed state. Native collections/formats remain
private and scoped. See [font API](fonts.md) and [T96 evidence](validation-history.md#validation-t96).

`FontRegistry`/`FontFile` add immutable copied bundled fonts and family enumeration.
Explicit owners keep borrowed Font selectors live; selectors never retain on
assignment. Native layouts temporarily clone an owner, and source generations
separate atlas entries even for identical family names. Stale selectors reject
before cache hits. See [font ownership](fonts.md#bundled-font-files).

`ui::linear_gradient` creates copied two-stop sRGB/Oklab values. Scene.gradient,
Element.gradient and CustomContext.gradient share clipped rounded rendering.
Explicit solid hover/pressed states override the base gradient. See [gradients](gradients.md).

`ui::box_shadow` creates copied outer/inset shadow values. Scene.shadow and
CustomContext.shadow paint explicitly; Element.shadows borrows a slice until
Frame admission copies it. Source/arena errors preserve committed output. See
[shadow API](shadows.md) for bounds, ordering and lifetime requirements.

`ui::Corners` and `BorderWidths` are copied values. T101 shares their selected
shape with solids/gradients/images/shadows/focus and adds solid per-edge border
painting. These remain paint styles; layout/hit behavior stays rectangular. See
[corner/mask API](corners.md).

`BorderStyle.SOLID/DASHED` selects a copied border pattern independently of its
width/radius. Scene/custom/CPU coverage share the optional style argument; focus
rings remain solid. See [dash API](dashed-borders.md) for phase and range rules.

T103 adds a private opt-in GPU pixel diagnostic using the production renderer
path. It does not add a public screenshot/native-handle API. See
[pixel evidence](validation-history.md#validation-t103) for readback format, precision and scope.

`svg::Document` owns parsed static vector geometry through explicit checked leases.
Rasterizing at an exact size returns an independent existing image owner; COLOR
preserves colors, ALPHA supplies white coverage for tinting. Element.picture and
the PAINT-scoped CustomContext.sprite share existing image admission and clipping.
See [SVG assets](svg-assets.md) for lifetimes, supported subset and remaining facade.

`text::FontFeatures` copies ordered OpenType tag/parameter pairs. Font.with_features
returns a validated selector used consistently for shaping/raster and editor
geometry. Feature inspection preserves missing/explicit-zero distinctions and
the pinned calt-only disable helper. See [font features](font-features.md).

`text::FontRun` uses UTF8 byte lengths and copied selectors. Static labels accept
`.font_runs(spans)`; atlas preparation/measurement and geometry queries share the
same whole-line native layout. Frame and erased descriptions copy the borrowed
slice before later use. FontFile ownership stays explicit. See [run API](font-runs.md)
for bounds, single-color scope and remaining rich-text work.

`text::TextRun/TextRuns` adds copied foreground, optional background and solid
underline/strike to those font spans. `Atlas.prepare_styled` stages a StyledLine;
`Scene.styled_run` paints background/glyph/decoration layers, and static
`Element.styled_label` captures caller styles. Geometry uses the same whole-line
layout. See [styled text](styled-text.md) for bounds, cache lifetime and open work.

`text::LineOptions` supplies an optional final height/tracking argument to atlas
and geometry requests. Elements expose `line_height` and `letter_spacing`; fields
commit those copied settings with their text. Invalid options reject before
publication. Native spacing interfaces remain private; see [line options](line-options.md).

`text::Decoration.wavy` adds copied wave style, with checked canonicalization;
wave strike rejects. `Scene.underline` accepts bounded borrowed absolute exclusion
spans, and the PAINT CustomContext accepts local spans. Source-snapped geometry
and CPU coverage helpers use ordinary C3 values. Clips preserve original phase;
see [underlines](underlines.md) for selected 1x scope and remaining facade work.

`Atlas.shape`, `shape_runs` and `shape_styled` return copied `ShapedLine` values
with own UTF8 bytes, checked logical cluster coverage and a visual permutation.
`line_breaks` executes pinned ICU over strict UTF8; `ShapedLine.wrap_plan` filters
opportunities to cluster starts and returns bounded visual rows with explicit
clamp/capacity behavior. These geometry operations change no atlas state. Source
font admission stays checked and explicit; copied results survive native teardown.
See [wrap planning](wrap-planning.md) for bounds, semantics and integration gaps.

`Atlas.prepare_wrapped` and `prepare_wrapped_runs` return a copied WrappedRun
for the existing `Scene.shaped_run` paint path; matching measure variants change no
atlas state. Rows preserve original whole-line shaping and actual moved ink bounds.
Cache keys include width/clamp, copied font/runs and height/tracking. Results borrow
atlas pixels until reset; copying retains no owner. See [wrapped text](wrapped-text.md)
for bounds, clamp overflow and the still-open responsive/rich/paragraph work.

`Element.text_wrap()` opts static shaped mono/font-run labels into responsive
measurement and original-shape wrapped paint. Frame/erased descriptions copy the
flag. Unsupported rich/editable/bitmap/row-alignment combinations reject. Final
content width determines rows; measurements publish no raster entries. See
[responsive text](responsive-text.md) for constraints and remaining paragraph work.

`prepare_wrapped_styled`/`measure_wrapped_styled` return copied WrappedStyledLine
values, combining ordinary StyledLine paint and a WrapPlan. The optional final
TextAlignment also reaches mono/font-run wrapped requests. Static rich labels
accept text_wrap and per-row text_align; wrapped editing remains rejected. See
[rich wrapping](rich-wrapping.md) for signed offsets, partial-glyph styles, cache
and capacity semantics and remaining paragraph/truncation work.

Static shaped mono/font-run/rich labels now recognize LF paragraphs automatically.
Paragraph prepare/measure APIs return copied ParagraphRun or StyledParagraph plus
global row/source metadata; paragraph_runs/styles and clipped-span helpers retain
original UTF8 coverage including separators. Per-line original shaping, optional
soft wrapping/alignment and fractional raster phase share bounded atomic staging.
Results retain no source/pixel owners. See [paragraphs](paragraphs.md) for API
arguments, limits and remaining controls/truncation/editing work.

## Single-line truncation values (T117)

`Atlas.truncate`, `truncate_runs` and `truncate_styled` return copied UTF8 and
canonical spans without publishing pixels. Native shaped-fit admission precedes
pinned isolated-character Start/End/Middle decisions; custom affixes and exact
run-boundary inheritance are explicit. `TruncationPlan.apply/apply_fonts/apply_styles`
also support checked caller-provided scalar-width plans. Result views borrow
their copied container and font selectors remain checked weak identities.
See [API and limits](truncation.md) and [T117 evidence](validation-history.md#validation-t117).

## Wrapped truncation output (T118)

`truncate_wrapped/_runs/_styled` and `truncation_wrapped_plan` extend the copied
output path to strict LF paragraphs and source ICU/last-line/indent rules.
`apply_paragraph/_fonts/_styles` preserves canonical source spans. The copied
container admits LF through its explicit paragraph flag. Visible clamps and
responsive Element options remain separate; trailing whitespace-only lines can
return unchanged. See [API](truncation.md) and [T118 evidence](validation-history.md#validation-t118).

## Responsive overflow and global row limits (T119)

`text::text_overflow` creates copied bounded affix/direction values for
`Element.text_overflow`; `line_clamp` adds an explicit 0..64 row policy. Native
truncation starts from original captured source at each known/available probe and
final content width; probes do not rasterize. Paragraph preparation applies the
mapped styles and an original global hard-plus-soft row limit. Erased capture,
content clipping, cache keys and failure rollback use the existing staged Frame
boundary. See [API and source differences](responsive-overflow.md).
