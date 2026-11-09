# API design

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
`entity::Store{T}` owns stable cells for one plain value type. Initialize the app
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

`Entity.read(app)` and `Context.read()` return value copies. `@read` and `@update`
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

This initial entity API rejects `T.dispose` at construction. State must contain
copyable values; owning resources belong in typed resource adapters. Pointer fields
and shallow copies do not gain borrow protection. No raw state pointer is returned
by the normal entity API. Struct internals and C3's explicit privacy override are
implementation escape hatches, not a security boundary.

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
focus, general event bus or compiler-enforced lifetime guarantee in this slice.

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

The Win32 adapter preserves press and release arriving in one poll; capture loss
cancels a held button. Its flags still collapse multiple click sequences within
one poll and retain only the final pointer coordinates. Movement between targets
within one poll therefore lacks ordered edge positions; an ordered input queue
is still needed. Flex/intrinsic sizing, text wrapping/shaping, focus/IME, custom
element interfaces and accessibility remain future work.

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
Offsets are nonnegative: positive movement raises the content. They belong to
keyed element state, survive rebuilds/reordering and reset after identity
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
the requested offset and last committed limit; a non-scrollable identity returns
`NOT_SCROLLABLE`. Dispatching scroll inside an active frame returns `FRAME_BUSY`.

The demo processes one accumulated wheel snapshot, records pointer state, then
flushes entities and rebuilds. Native wheel deltas preserve signed fractional
detents and convert screen positions to client coordinates. The demo maps each
detent to 48 pixels with the opposite sign. This is a prototype sensitivity,
not an implementation of Windows line/page settings or touchpad physics. The
private input ABI is now 44 bytes; independent C size/offset facts are checked
before renderer startup and in the focused checks.

`Scene.@clip(rect) { ... }!` provides nested scoped clipping to low-level scene
code too. It intersects with the prior clip and restores it on regular/fault exit.
Both flat scene hits and quad geometry use that intersection. Solid rectangles
and individual bitmap glyph pixels are cropped before capacity is charged;
invisible output uses no quad/hit capacity. This leaves the renderer's quad-slice
interface unchanged. Textured primitives will need appropriate UV/mask support;
this is not a general GPU scissor, rounded mask or transformed clip system.

Storage remains bounded by the element limits, including at most 64 scroll regions.
There is no scrollbar/thumb, horizontal scroll, inertia, virtualization, automatic
scroll-to-selection or ordered wheel stream yet. A native poll sums wheel deltas
and retains the latest wheel position; events over different targets within one
poll are not individually routed.
