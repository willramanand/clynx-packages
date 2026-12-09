// Explicit-capacity specialization of ownership::lease. Keep its algorithm
// identical to ownership.c3; tests/tools/test_bounded_ownership.py enforces parity.
// C3 module parameters have no defaults in the pinned compiler.
module ownership::bounded_lease <Type, OBJECT_CAPACITY, LEASE_CAPACITY>;
import ownership;

ulong next_registry_identity = 1;

struct Slot { Type value; ulong generation; uint strong; bool alive; }
struct Lease { ulong generation; uint slot; bool alive; }
struct Registry
{
    Registry* anchor;
    ulong identity;
    Slot[OBJECT_CAPACITY] slots;
    Lease[LEASE_CAPACITY] leases;
}
struct Owner { Registry* registry; ulong registry_identity; uint lease; ulong generation; }
struct Weak { Registry* registry; ulong registry_identity; uint slot; ulong generation; }

fn Owner? Registry.new(&self, Type value) @nodiscard
{
    if (!self.anchor)
    {
        if (next_registry_identity == ulong::max) return ownership::GENERATION_EXHAUSTED~;
        self.anchor = self;
        self.identity = next_registry_identity++;
    }
    if (self.anchor != self) return ownership::REGISTRY_MOVED~;
    foreach (index, &slot : self.slots)
    {
        if (slot.alive) continue;
        if (slot.generation == ulong::max) return ownership::GENERATION_EXHAUSTED~;
        slot.generation++;
        slot.value = value;
        slot.alive = true;
        slot.strong = 0;
        Owner? result = acquire(self, (uint)index);
        if (catch err = result)
        {
            slot.alive = false;
            slot.value = {};
            return err~;
        }
        return result;
    }
    return ownership::CAPACITY~;
}

fn Owner? acquire(Registry* self, uint slot_index) @private
{
    foreach (index, &entry : self.leases)
    {
        if (entry.alive) continue;
        if (entry.generation == ulong::max) continue;
        entry.generation++;
        entry.slot = slot_index;
        entry.alive = true;
        self.slots[slot_index].strong++;
        return { self, self.identity, (uint)index + 1, entry.generation };
    }
    return ownership::CAPACITY~;
}

fn uint? resolve(Owner self) @private
{
    if (!self.registry || !self.lease || self.lease > LEASE_CAPACITY)
    {
        return ownership::STALE_HANDLE~;
    }
    if (self.registry.anchor != self.registry || self.registry.identity != self.registry_identity)
    {
        return ownership::STALE_HANDLE~;
    }
    Lease* entry = &self.registry.leases[self.lease - 1];
    if (!entry.alive || entry.generation != self.generation || entry.slot >= OBJECT_CAPACITY)
    {
        return ownership::STALE_HANDLE~;
    }
    if (!self.registry.slots[entry.slot].alive) return ownership::STALE_HANDLE~;
    return entry.slot;
}

// Privileged access for typed resource adapters and ownership checks. Applications
// use read() for plain state and resource-specific operations for owned resources.
fn Type? inspect(Owner self) @private @nodiscard
{
    uint index = resolve(self)!;
    return self.registry.slots[index].value;
}

// Internal typed adapters may borrow the payload while holding an independent
// owner lease. Public state APIs continue to return values rather than pointers.
fn Type*? access(Owner self) @private @nodiscard
{
    uint index = resolve(self)!;
    return &self.registry.slots[index].value;
}

macro Type? Owner.read(self)
{
    $assert !$defined(Type.dispose) : "Owned resources require their typed resource API";
    return inspect(self);
}

macro void? Owner.write(self, Type value)
{
    $assert !$defined(Type.dispose) : "Resource payload replacement needs an explicit resource API";
    uint index = resolve(self)!;
    self.registry.slots[index].value = value;
}

fn Owner? Owner.clone(self) @nodiscard => acquire(self.registry, resolve(self)!);

fn Owner Owner.take(&self) @nodiscard
{
    Owner result = *self;
    *self = {};
    return result;
}

fn Weak? Owner.downgrade(self) @nodiscard
{
    uint index = resolve(self)!;
    return { self.registry, self.registry_identity, index + 1, self.registry.slots[index].generation };
}

fn Owner? Weak.upgrade(self) @nodiscard
{
    if (!self.registry || !self.slot || self.slot > OBJECT_CAPACITY)
    {
        return ownership::STALE_HANDLE~;
    }
    if (self.registry.anchor != self.registry || self.registry.identity != self.registry_identity)
    {
        return ownership::STALE_HANDLE~;
    }
    Slot* entry = &self.registry.slots[self.slot - 1];
    if (!entry.alive || entry.generation != self.generation) return ownership::STALE_HANDLE~;
    return acquire(self.registry, self.slot - 1);
}

fn void? Owner.release(&self)
{
    uint index = resolve(*self)!;
    Registry* registry = self.registry;
    registry.leases[self.lease - 1].alive = false;
    *self = {};
    Slot* slot = &registry.slots[index];
    slot.strong--;
    if (slot.strong) return;
    Type value = slot.value;
    slot.value = {};
    slot.alive = false;
    $if $defined(Type.dispose):
        value.dispose();
    $endif
}

fn void? Registry.close(&self)
{
    if (self.anchor && self.anchor != self) return ownership::REGISTRY_MOVED~;
    foreach (slot : self.slots)
    {
        if (slot.alive) return ownership::OWNERS_REMAIN~;
    }
}

// Passing an owner transfers that lease into this scope by convention. Use take()
// at the call site to clear the original variable. Defers run on regular exits.
macro @scoped(Owner owner; @body(Owner value))
{
    defer owner.release()!!;
    @body(owner);
}
