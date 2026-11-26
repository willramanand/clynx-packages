# Dynamic views

T91 adds `ui::views::AnyView` and `AnyWeakView` so collections can hold views of
different model types. They mount through the same eager, checked subtree builder
as typed views. Cached/reactive Window boundaries and dynamic AnyElement are
still separate work. See [typed composition](composition.md).

## Registry and conversion

An address-stable `ui::views::Registry` belongs to one App/thread. Initialize it
before erasure and close it after every strong and weak metadata handle has been
released. Ordinary assignment aliases a lease; `clone` creates an independent
lease, `take` clears its source, and `release` retires that lease.

| Typed `ui::view` operation | Ownership effect |
|---|---|
| `erase{T}(registry,&typed_view)` | Adopts the typed View after complete wrapper admission, then clears source |
| `erase_clone{T}(registry,typed_view)` | Explicitly clones the typed entity lease into a new erased object |
| `erase_weak{T}(registry,typed_weak)` | Copies nonowning typed weak identity/render metadata into owned erased metadata |
| `clone_typed{T}(any_view)` | Checks type, then returns an independent typed View lease |
| `downcast{T}(&any_view)` | Admits an independent typed View lease, then retires/clears source erased lease |
| `downcast_entity{T}(&any_view)` | Same admission order, returning the typed Entity instead |

Mismatch, App/lifetime failure and capacity failure preserve an unconsumed source.
Type is checked before the internal typed cast. Downcast may require an available
entity lease; no C3 copy hook or compiler-enforced move is implied.

```c3
alias dynamic=module ui::views;
alias view=module ui::view;

dynamic::Registry registry; registry.init(app)!;
defer registry.close()!!;
dynamic::AnyView first=view::erase_clone{FirstModel}(&registry,first_view)!;
defer first.release()!!;
dynamic::AnyView second=view::erase{SecondModel}(&registry,&second_view)!;
defer second.release()!!;

dynamic::AnyView[2] children={first,second}; // borrowed aliases, not new leases
foreach (i,child : children)
{
    (void)child.mount(frame,parent,
        el::box((el::Key)i+2,0).height(el::content()).column(0,0))!;
}
```

`id()`, `entity_type()` and `info()` return copied metadata after handle validation.
Info also reports whether this wrapper is rendering. `same_entity(other)` compares
the underlying entity, including independently erased handles for that entity.
Typed/erased mounts preserve the exact entity namespace used for control identity;
conversion itself does not replace focus or keyed local state.

## Weak metadata and model lifetime

An **AnyWeakView owns a weak metadata lease**, which requires explicit clone/take/
release just like other disposable C3 resources. That lease keeps the model type,
render function and checked weak identity available; it does not retain the model.
Typed WeakView remains a copied nonowning value.

```c3
dynamic::AnyWeakView weak=first.downgrade()!;
defer weak.release()!!;
// An upgrade returns a separately owned strong handle.
if (try strong=weak.upgrade()) { defer strong.release()!!; /* use strong */ }
```

`AnyView.downgrade()` creates or shares that metadata control. `AnyWeakView.upgrade()`
returns a strong AnyView if the underlying entity is still alive. After the last
erased strong handle is released, another typed/entity owner can keep the model
alive; upgrade then recreates a strong wrapper from the stored typed weak view.
If the model expires or its slot is reused, metadata cannot revive it. Copied weak
identity can still be inspected while its metadata handle remains valid, including
after model expiry. Typed `WeakView.id(app)` validates Store/App/provenance and
returns this copied identity without acquiring a model lease.

The implementation uses separate strong and weak control objects over private
typed payloads. Final strong-control disposal releases the typed entity lease;
final control disposal frees weak metadata. Retiring a strong wrapper can safely
invoke a model disposer that releases its last weak metadata owner. Keep registries
and typed entity stores address-stable for the handles that reference them.

## Rendering, limits and failure

Mount pins its wrapper for the callback, so releasing an external strong handle
during rendering is valid. Recursive rendering of the same wrapper returns
`VIEW_BUSY`. Other model borrow rules remain those of typed views. Renderer faults
preserve the previous committed scene/input/focus and clear the render guard and
scope pins; external model writes retain existing entity semantics.

Each registry admits up to 64 strong control objects and 64 weak control objects,
with 256 leases per control table. Cloning a strong AnyView shares its object's
existing model lease; a separate erasure or typed clone admits another entity
lease. Upgrade and mount use temporary control pins and can fail on lease capacity.
All intermediate model/control admissions are reversed on normal fault exits.
Weak lease exhaustion propagates; it cannot allocate a duplicate weak control as
a fallback. Registry close rejects until both tables are empty.

App/thread, moved/foreign registry, owner generations and type checks are normal
runtime branches, including unchecked builds. Type-erased payload pointers and
operation tables remain private C3 implementation details; no native ABI is public.
This is main-thread ownership, without Arc, memory-safety, OS sandboxing or panic
cleanup claims. See [T91 evidence](validation-history.md#validation-t91).
