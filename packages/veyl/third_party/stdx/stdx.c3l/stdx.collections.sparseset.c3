<*
 Sparse set of `uint` ids (Briggs-Torczon): O(1) add / remove / contains / clear, dense iteration
 in insertion order modulo swap-remove. Typical use: dirty lists keyed by handle index.

 Memory: `sparse` holds one `uint` per id below `universe` (grown to cover the largest id added);
 `dense` holds the members. Membership = `sparse[id] < count && dense[sparse[id]] == id`, so `clear`
 is `count = 0` and stale `sparse` entries are harmless.

 Ids drive allocation size: `add(id)` grows `sparse` to at least `id + 1` entries. Ids at or above
 `max_universe` (default `DEFAULT_MAX_UNIVERSE` = 2^24 ids = 64 MiB of `sparse`) are rejected in all
 builds: `try_add` returns `CAPACITY_EXCEEDED`, `add` aborts. Untrusted ids: `try_add`, and pass a
 tight `max_universe` to `init`. Raise it up to `MAX_UNIVERSE` explicitly for larger trusted ids.

 `array_view()` and `foreach` read the dense array directly. Any `add` may reallocate it, `remove`
 moves the last member into the hole and `clear` empties it; `version` changes on dense reallocation,
 `remove`, `clear` and `free` (not on an add that fits), so `view()` detects a stale view.
 Mutating the set during `foreach` is not allowed.

 A zero-value set lazily initializes with the temp allocator on first `add`, like std `List`.
*>
module stdx::collections::sparseset;
import stdx::view;

<* Hard id limit: `max_universe` can be raised up to this. *>
const uint MAX_UNIVERSE = 1u << 31;
<* Default id limit (init / tinit / zero value): 2^24 ids, 64 MiB of `sparse` at most. *>
const uint DEFAULT_MAX_UNIVERSE = 1u << 24;
<* Default initial universe (ids below it need no growth). *>
const sz DEFAULT_UNIVERSE = 64;
const uint MIN_CAPACITY @private = 16;

struct SparseSet
{
	Allocator allocator;
	<* `universe` entries; zeroed on growth. *>
	uint* sparse;
	<* `dense_capacity` entries; the first `count` are the members. *>
	uint* dense;
	uint count;
	<* Ids below this have a `sparse` slot. *>
	uint universe;
	uint dense_capacity;
	<* Ids at or above this are rejected (`try_add`) or panic (`add`). *>
	uint max_universe;
	<* Changes whenever `dense` is reallocated, a member is removed, or the set is cleared / freed. *>
	uint version;
}

<*
 @param [&inout] allocator : "Allocator for both arrays"
 @param universe : "Ids below this fit without growing"
 @param max_universe : "Ids at or above this are rejected; bounds untrusted ids"
 @require !self.is_initialized() : "Set was already initialized"
 @require max_universe > 0 && max_universe <= MAX_UNIVERSE : "max_universe out of range"
 @require universe >= 0 && universe <= max_universe : "universe out of range"
 @return "self"
*>
fn SparseSet* SparseSet.init(&self, Allocator allocator, sz universe = DEFAULT_UNIVERSE, sz max_universe = DEFAULT_MAX_UNIVERSE)
{
	// Keep `version` monotonic across free + init so old views stay stale.
	*self = { .allocator = allocator, .max_universe = (uint)max_universe, .version = self.version + 1 };
	if (universe > 0)
	{
		sparseset_grow_sparse(self, (uint)universe);
		sparseset_grow_dense(self, universe < MIN_CAPACITY ? (uint)universe : MIN_CAPACITY);
	}
	return self;
}

<*
 Initialize with the temp allocator.

 @param universe : "Ids below this fit without growing"
 @param max_universe : "Ids at or above this are rejected"
 @require !self.is_initialized() : "Set was already initialized"
 @require max_universe > 0 && max_universe <= MAX_UNIVERSE : "max_universe out of range"
 @require universe >= 0 && universe <= max_universe : "universe out of range"
 @return "self"
*>
fn SparseSet* SparseSet.tinit(&self, sz universe = DEFAULT_UNIVERSE, sz max_universe = DEFAULT_MAX_UNIVERSE)
{
	return self.init(tmem, universe, max_universe) @inline;
}

<* @return "true once init / tinit ran or a zero-value set lazily initialized" *>
fn bool SparseSet.is_initialized(&self) @inline => self.allocator != null;

<* Release both arrays and reset to the zero value, except `version` (bumped, so views go stale). *>
fn void SparseSet.free(&self)
{
	if (self.allocator)
	{
		if (self.sparse) alloc::free(self.allocator, self.sparse);
		if (self.dense) alloc::free(self.allocator, self.dense);
	}
	uint version = self.version;
	*self = {};
	self.version = version + 1;
}

<*
 Add `id`. Panics (all builds) if `id >= max_universe`; use `try_add` for untrusted ids.

 @param id : "Id to add"
 @return "true if newly added, false if already present"
*>
fn bool SparseSet.add(&self, uint id)
{
	if (@unlikely(id >= sparseset_limit(self))) abort("SparseSet.add: id %d not below max_universe (%d); use try_add for untrusted ids", id, sparseset_limit(self));
	return sparseset_add(self, id);
}

<*
 Add `id`, rejecting ids at or above `max_universe` (all builds).

 @param id : "Id to add; may be untrusted"
 @return "true if newly added, false if already present"
 @return? CAPACITY_EXCEEDED
*>
fn bool? SparseSet.try_add(&self, uint id)
{
	if (id >= sparseset_limit(self)) return CAPACITY_EXCEEDED~;
	return sparseset_add(self, id);
}

<*
 Remove `id` by swapping the last member into its dense slot.

 @param id : "Id to remove"
 @return "true if it was present"
*>
fn bool SparseSet.remove(&self, uint id)
{
	if (!self.contains(id)) return false;
	uint slot = self.sparse[id];
	uint last = self.dense[--self.count];
	self.dense[slot] = last;
	self.sparse[last] = slot;
	self.version++;
	return true;
}

<*
 @param id : "Any id; out-of-universe ids are simply absent"
 @return "true if `id` is a member"
*>
fn bool SparseSet.contains(&self, uint id) @inline
{
	if (id >= self.universe) return false;
	uint slot = self.sparse[id];
	return slot < self.count && self.dense[slot] == id;
}

<* Remove every member in O(1); keeps memory. *>
fn void SparseSet.clear(&self) @inline
{
	self.count = 0;
	self.version++;
}

<* @return "Ids must be below this (`max_universe`, or `DEFAULT_MAX_UNIVERSE` for a zero value)" *>
fn sz SparseSet.universe_limit(&self) @inline => sparseset_limit(self);

<* @return "Number of members" *>
fn sz SparseSet.len(&self) @operator(len) @inline => self.count;

<* @return "true if there are no members" *>
fn bool SparseSet.is_empty(&self) @inline => !self.count;

<*
 @param index : "Dense position"
 @require index >= 0 && index < self.count : "Index out of bounds"
 @return "The member at dense position `index`"
*>
fn uint SparseSet.get(&self, sz index) @operator([]) @inline => self.dense[index];

<* @return "The members, valid until the next add / remove / clear / free" *>
fn uint[] SparseSet.array_view(&self)
{
	if (!self.dense) return {};
	return self.dense[:self.count];
}

<*
 Invalidation-checked view of the dense members (see `stdx::view`): stale after any dense
 reallocation, `remove`, `clear` or `free`. Stays valid across an `add` that fits (length snapshotted).

 @return "View over the members in dense order"
*>
fn View{uint} SparseSet.view(&self) @inline => view::wrap{uint}(self.array_view(), &self.version);

<*
 Make ids below `universe` fit without growing. Does not touch the dense array (`version` unchanged).

 @param universe : "Ids below this need no growth; may be untrusted"
 @return? CAPACITY_EXCEEDED : "universe negative or above max_universe"
*>
fn void? SparseSet.try_reserve(&self, sz universe)
{
	if (universe < 0 || universe > sparseset_limit(self)) return CAPACITY_EXCEEDED~;
	if (!self.allocator) sparseset_lazy_init(self);
	if (universe > self.universe) sparseset_grow_sparse(self, (uint)universe);
}

fn uint sparseset_limit(SparseSet* self) @private @inline
	=> self.allocator ? self.max_universe : DEFAULT_MAX_UNIVERSE;

fn void sparseset_lazy_init(SparseSet* self) @private
{
	self.allocator = tmem;
	self.max_universe = DEFAULT_MAX_UNIVERSE;
}

<* Requires id < limit. *>
fn bool sparseset_add(SparseSet* self, uint id) @private
{
	if (self.contains(id)) return false;
	if (!self.allocator) sparseset_lazy_init(self);
	if (id >= self.universe)
	{
		// Double, at least id + 1, capped at the limit (id < limit, so the cap still covers id).
		ulong want = (ulong)self.universe * 2;
		if (want < (ulong)id + 1) want = (ulong)id + 1;
		if (want < MIN_CAPACITY) want = MIN_CAPACITY;
		if (want > self.max_universe) want = self.max_universe;
		sparseset_grow_sparse(self, (uint)want);
	}
	if (self.count == self.dense_capacity)
	{
		// count < universe (distinct ids below it), so the dense array never needs more than universe.
		ulong want = (ulong)self.dense_capacity * 2;
		if (want < MIN_CAPACITY) want = MIN_CAPACITY;
		if (want > self.universe) want = self.universe;
		sparseset_grow_dense(self, (uint)want);
	}
	self.dense[self.count] = id;
	self.sparse[id] = self.count;
	self.count++;
	return true;
}

fn void sparseset_grow_sparse(SparseSet* self, uint universe) @private
{
	sz old_bytes = (sz)self.universe * uint::size;
	sz new_bytes = (sz)universe * uint::size;
	void* block = self.sparse ? alloc::realloc(self.allocator, self.sparse, new_bytes) : alloc::malloc(self.allocator, new_bytes);
	mem::clear((char*)block + old_bytes, new_bytes - old_bytes);
	self.sparse = block;
	self.universe = universe;
}

fn void sparseset_grow_dense(SparseSet* self, uint capacity) @private
{
	sz bytes = (sz)capacity * uint::size;
	self.dense = self.dense ? alloc::realloc(self.allocator, self.dense, bytes) : alloc::malloc(self.allocator, bytes);
	self.dense_capacity = capacity;
	self.version++;
}
