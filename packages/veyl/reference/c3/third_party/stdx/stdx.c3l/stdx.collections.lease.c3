<*
 Strong/weak owner registry built on two slot maps.

 Every `create`, `clone` and `upgrade` issues its own lease, so releasing through an
 aliased copy of an `Owner` is caught as `lease::STALE_LEASE` instead of silently
 dropping someone else's reference. Owners carry the table id, so an owner from a
 different table returns `lease::WRONG_TABLE`. Both checks run in every build mode.
 Main-thread structure: not thread-safe.
*>
module stdx::collections::lease;
import std::atomic;

excuse { STALE_LEASE, WRONG_TABLE, OWNERS_REMAIN }

Atomic{uint} table_counter @private;

<*
 @return "a process-unique, non-zero table id (wraps after 2^32 - 1 tables)"
*>
fn uint next_table_id() @private
{
	while (true)
	{
		uint id = table_counter.add(1) + 1;
		if (id) return id;
	}
}

module stdx::collections::lease <Type>;
import stdx::collections::slotmap;

const sz DEFAULT_CAPACITY = 64;

<*
 Called once with the value when its last owner is released, or by `free`.
 The value has already been moved out of the table; the pointer is to a local copy.
*>
alias DropFn = fn void(Type* value);

<*
 Strong reference: keeps the value alive. 12 bytes, pointer-free; zero = null.
 Copying an Owner aliases the same lease; use `clone` for a second owner and `take`
 to move one explicitly. Never persist an Owner.
*>
struct Owner
{
	uint table;
	uint index;
	uint generation;
}

<*
 Non-owning reference; `upgrade` checks liveness. Zero = null.
*>
struct Weak
{
	uint table;
	uint index;
	uint generation;
}

<*
 @return "true for the zero (null) owner"
*>
fn bool Owner.is_null(self) @inline => !self.table && !self.index && !self.generation;

<*
 Explicit move: return this owner and zero the source variable.

 @return "the owner previously held in self"
*>
fn Owner Owner.take(&self) @nodiscard @inline
{
	Owner result = *self;
	*self = {};
	return result;
}

<*
 @return "true for the zero (null) weak reference"
*>
fn bool Weak.is_null(self) @inline => !self.table && !self.index && !self.generation;

struct ObjectRec @private
{
	Type value;
	uint strong;
}

struct LeaseRec @private
{
	uint object_index;
	uint object_generation;
}

alias Objects @private = SlotMap{ObjectRec};
alias Leases @private = SlotMap{LeaseRec};
alias ObjectId @private = slotmap::Handle{ObjectRec};
alias LeaseId @private = slotmap::Handle{LeaseRec};

<*
 Registry of shared `Type` values with per-owner leases.
*>
struct LeaseTable
{
	Objects objects;
	Leases leases;
	DropFn drop;
	uint id;   // process-unique; 0 = uninitialized
}

<*
 @param [&inout] allocator : "backing allocator for both slot maps"
 @param drop : "called once per value when it dies; null for plain data"
 @param initial_capacity : "first chunk size of both slot maps"
 @param max_objects : "cap on object slots; create beyond it returns CAPACITY_EXCEEDED"
 @param max_leases : "cap on lease slots; create / clone / upgrade beyond it returns CAPACITY_EXCEEDED"
 @require !self.is_initialized() : "LeaseTable already initialized"
 @require initial_capacity > 0 && initial_capacity <= 1 << 30 : "initial_capacity must be in 1 ..= 2^30"
 @require max_objects > 0 && max_leases > 0 : "caps must be positive"
 @return "self, for chaining"
*>
fn LeaseTable* LeaseTable.init(&self, Allocator allocator, DropFn drop = null, sz initial_capacity = DEFAULT_CAPACITY,
	uint max_objects = uint::max, uint max_leases = uint::max)
{
	self.objects.init(allocator, initial_capacity, max_objects);
	self.leases.init(allocator, initial_capacity, max_leases);
	self.drop = drop;
	self.id = lease::next_table_id();
	return self;
}

<*
 Initialize with the temp allocator. Owners die with the current `@pool` scope.

 @param drop : "called once per value when it dies; null for plain data"
 @param initial_capacity : "first chunk size of both slot maps"
 @require !self.is_initialized() : "LeaseTable already initialized"
 @require initial_capacity > 0 && initial_capacity <= 1 << 30 : "initial_capacity must be in 1 ..= 2^30"
 @return "self, for chaining"
*>
fn LeaseTable* LeaseTable.tinit(&self, DropFn drop = null, sz initial_capacity = DEFAULT_CAPACITY)
{
	return self.init(tmem, drop, initial_capacity) @inline;
}

<*
 @return "true after init / tinit and before free"
*>
fn bool LeaseTable.is_initialized(&self) @inline => self.id != 0;

<*
 Drop every live value once, invalidate every owner and weak, then release memory
 and reset to the zero value. Safe on a zero-value table and usable with `defer`.

 Runs in rounds until no value is left; each round first invalidates every lease, so
 a drop function that releases owners stored in its value gets `STALE_LEASE` for
 owners of this table. Owners obtained inside a drop during `free` (create / clone /
 upgrade) die with the table: their values are dropped in the same or a later round.
 A drop that creates a value on every call never terminates.
*>
fn void LeaseTable.free(&self)
{
	if (!self.id) return;
	DropFn drop = self.drop;
	while (self.objects.len())
	{
		self.leases.clear();
		self.objects.@each(; ObjectId handle, ObjectRec* rec)
		{
			ObjectRec dead = self.objects.remove(handle)!!;
			if (drop) drop(&dead.value);
		};
	}
	self.objects.free();
	self.leases.free();
	*self = {};
}

<*
 Strict teardown: free only when no value is alive.

 @return? lease::OWNERS_REMAIN : "values still alive; nothing was freed"
*>
fn void? LeaseTable.try_free(&self)
{
	if (self.id && self.objects.len()) return OWNERS_REMAIN~;
	self.free();
}

<*
 Store a value with one owner.

 @param value : "value to own"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "the first owner"
 @return? CAPACITY_EXCEEDED : "max_objects or max_leases reached"
*>
fn Owner? LeaseTable.create(&self, Type value) @nodiscard
{
	ObjectId object = self.objects.insert({ .value = value, .strong = 1 })!;
	LeaseId? lease = self.leases.insert({ object.index, object.generation });
	if (catch err = lease)
	{
		(void)self.objects.remove(object);
		return err~;
	}
	return { self.id, lease.index, lease.generation };
}

<*
 Issue a second, independent owner of the same value.

 @param owner : "live owner"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "a new owner; release it separately"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE, CAPACITY_EXCEEDED
*>
fn Owner? LeaseTable.clone(&self, Owner owner) @nodiscard @inline
{
	LeaseRec* rec = resolve(self, owner)!;
	return acquire(self, { rec.object_index, rec.object_generation });
}

<*
 Release one owner. On the last owner the value is removed and `drop` runs.

 @param [&inout] owner : "zeroed on success"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "true when this was the last owner (value dropped)"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE
*>
fn bool? LeaseTable.release(&self, Owner* owner) @inline
{
	LeaseRec* rec = resolve(self, *owner)!;
	ObjectId object = { rec.object_index, rec.object_generation };
	(void)self.leases.remove({ owner.index, owner.generation });
	*owner = {};
	ObjectRec* obj = self.objects.get_unchecked(object);
	if (--obj.strong) return false;
	// Remove before drop: a re-entrant upgrade or create inside drop sees a dead slot.
	ObjectRec dead = self.objects.remove(object)!!;
	if (self.drop) self.drop(&dead.value);
	return true;
}

<*
 @param owner : "live owner"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "a weak reference to the owner's value"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE
*>
fn Weak? LeaseTable.downgrade(&self, Owner owner)
{
	LeaseRec* rec = resolve(self, owner)!;
	return { self.id, rec.object_index, rec.object_generation };
}

<*
 Turn a weak reference into a new owner if the value is still alive.

 @param weak : "weak reference from downgrade"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "a new owner"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE, CAPACITY_EXCEEDED
*>
fn Owner? LeaseTable.upgrade(&self, Weak weak) @nodiscard
{
	if (weak.table != self.id) return weak.table ? WRONG_TABLE~ : STALE_LEASE~;
	return acquire(self, { weak.index, weak.generation });
}

<*
 @param owner : "live owner"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "a copy of the value"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE
*>
fn Type? LeaseTable.get(&self, Owner owner) @operator([])
{
	return *self.get_ref(owner)!;
}

<*
 @param owner : "live owner"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "pointer to the value; stable while any owner is alive"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE
*>
fn Type*? LeaseTable.get_ref(&self, Owner owner)
{
	LeaseRec* rec = resolve(self, owner)!;
	return &self.objects.get_unchecked({ rec.object_index, rec.object_generation }).value;
}

<*
 @param owner : "live owner"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return "number of live owners of the value"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE
*>
fn uint? LeaseTable.strong_count(&self, Owner owner)
{
	LeaseRec* rec = resolve(self, owner)!;
	return self.objects.get_unchecked({ rec.object_index, rec.object_generation }).strong;
}

<*
 @param weak : "weak reference"
 @return "true when the weak reference belongs to this table and its value is alive"
*>
fn bool LeaseTable.is_alive(&self, Weak weak)
{
	return weak.table && weak.table == self.id && self.objects.contains({ weak.index, weak.generation });
}

<*
 @return "number of live values"
*>
fn sz LeaseTable.len(&self) @inline => self.objects.len();

<*
 @return "number of live owners across all values"
*>
fn sz LeaseTable.lease_count(&self) @inline => self.leases.len();

<*
 Borrow the value for the body, then release the owner at scope exit (normal exit,
 `return` and rethrow). The owner is moved in: on a valid entry `*owner` is zeroed
 before the body runs, so the caller's variable cannot be released twice. On an
 invalid entry the fault is returned, the body is skipped and `*owner` is left
 untouched. Copies of the owner made before the call still alias the lease; if the
 lease is already stale at exit (released through such an alias inside the body)
 the program panics.

 @param [&inout] owner : "owner moved into the scope; zeroed on valid entry"
 @require self.is_initialized() : "LeaseTable not initialized"
 @return? lease::STALE_LEASE, lease::WRONG_TABLE : "owner invalid on entry; body not run"
*>
macro void? LeaseTable.@scoped(&self, Owner* owner; @body(Type* value))
{
	Type* value = self.get_ref(*owner)!;
	Owner scoped = owner.take();
	defer (void)self.release(&scoped)!!;
	@body(value);
}

<*
 Visit every live value with its strong count, in slot order. Do not create or
 release inside the body. Calling `free` or `try_free` inside the body is a
 use-after-free: the walk keeps reading table memory.

 @require self.is_initialized() : "LeaseTable not initialized"
*>
macro void LeaseTable.@each(&self; @body(Type* value, uint strong))
{
	self.objects.@each(; ObjectId handle, ObjectRec* rec)
	{
		@body(&rec.value, rec.strong);
	};
}

// --- internals ---

<*
 Owner -> lease record. Table check, then slot-map generation check: both always on.
*>
fn LeaseRec*? resolve(LeaseTable* self, Owner owner) @inline @private
{
	if (owner.table != self.id) return owner.table ? WRONG_TABLE~ : STALE_LEASE~;
	return self.leases.get_ref({ owner.index, owner.generation }) ?? STALE_LEASE~;
}

<*
 New lease on a live object; strong count rolls back if the lease map is full.
*>
fn Owner? acquire(LeaseTable* self, ObjectId object) @private @inline
{
	ObjectRec*? obj = self.objects.get_ref(object);
	if (catch obj) return STALE_LEASE~;
	LeaseId lease = self.leases.insert({ object.index, object.generation })!;
	obj.strong++;
	return { self.id, lease.index, lease.generation };
}
