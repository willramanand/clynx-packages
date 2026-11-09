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
