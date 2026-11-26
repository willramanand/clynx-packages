<*
 Growable generational slot map: stable value addresses, 8-byte pointer-free handles.

 Values live in power-of-two chunks that never move, so `get_ref` pointers stay valid
 until the value is removed or the map is freed (so no `View` is needed). Every handle carries the slot
 generation; lookups through stale handles return `slotmap::STALE_HANDLE` in every
 build mode (the check is not a contract).
*>
module stdx::collections::slotmap;
import std::atomic;

excuse { STALE_HANDLE }

Atomic{uint} salt_counter @private;

<*
 Per-map starting generation (even = free). Distinct maps start at well-spread
 generations, so a handle from a foreign map almost never validates.

 @return "an even generation value"
*>
fn uint next_salt() @private
{
	return (salt_counter.add(1) * 0x9E3779B9) & ~1u;
}

module stdx::collections::slotmap <Type>;
import std::math;

const sz DEFAULT_CAPACITY = 64;
const uint NO_SLOT @private = uint::max;
const sz MAX_CHUNKS @private = 33;
const int CLZ_MIN @private = 31; // v = index + first < 2^33, so clz64(v) is in 31 ..= 63
const bool OVERALIGNED @private = Slot::alignment > mem::DEFAULT_MEM_ALIGNMENT;

<*
 Pointer-free reference to a slot map value. The zero value is the null handle.
 Handles are only meaningful for the map that issued them; never persist them.
*>
struct Handle
{
	uint index;
	uint generation;
}

<*
 @return "true for the zero (null) handle"
*>
fn bool Handle.is_null(self) @inline => self.index == 0 && self.generation == 0;

<*
 @param other : "handle to compare against"
 @return "true when both handles name the same slot generation"
*>
fn bool Handle.equals(self, Handle other) @operator(==) @inline
{
	return self.index == other.index && self.generation == other.generation;
}

<*
 @return "hash suitable for std HashMap keys"
*>
fn uint Handle.hash(self) @inline => self.to_bits().hash();

<*
 Pack into 64 bits: index in the low 32 bits, generation in the high 32 bits.
 The layout is frozen from 0.1.0.

 @return "packed handle"
*>
fn ulong Handle.to_bits(self) @inline => (ulong)self.generation << 32 | self.index;

<*
 Inverse of `Handle.to_bits`.

 @param bits : "value produced by Handle.to_bits"
 @return "the unpacked handle"
*>
fn Handle from_bits(ulong bits) @inline => { .index = (uint)bits, .generation = (uint)(bits >> 32) };

<*
 Internal storage cell; public only so tests and benches can check its layout. Not
 part of the stable API: do not construct or modify slots directly.

 Odd generation = live, even = free. A free slot reuses the value
 storage for its free-list link, so the per-slot overhead is one `uint` (plus padding).
 `value` is at offset 0.
*>
struct Slot
{
	union
	{
		Type value;
		uint next_free;
	}
	uint generation;
}

<*
 Generational registry of `Type` values. Not thread-safe. Must be initialized with
 `init` or `tinit` before use and released with `free`.
*>
struct SlotMap
{
	Allocator allocator;
	// Chunk k holds 2^(base_shift + k) slots and never moves. With v = index + first,
	// the slot lives at bases[clz64(v) - CLZ_MIN] + v (base pre-offset by -2^msb).
	uptr[MAX_CHUNKS] bases;
	uint first;                 // first chunk size (power of two)
	uint base_shift;            // log2(first)
	uint chunk_count;           // allocated chunks
	uint slots;                 // slots ever created (next fresh index)
	uint allocated;             // slots backed by allocated chunk memory
	uint count;                 // live values
	uint free_head;             // LIFO free list head, NO_SLOT when empty
	uint max_slots;             // cap on `slots`
	uint salt;                  // starting (even) generation of every slot
}

<*
 Initialize the map and allocate the first chunk.

 @param [&inout] allocator : "backing allocator for chunk memory"
 @param initial_capacity : "slots in the first chunk, rounded up to a power of two"
 @param max_slots : "cap on slots ever created; beyond it insert returns CAPACITY_EXCEEDED"
 @require !self.is_initialized() : "SlotMap already initialized"
 @require initial_capacity > 0 && initial_capacity <= 1 << 30 : "initial_capacity must be in 1 ..= 2^30"
 @require max_slots > 0 : "max_slots must be positive"
 @return "self, for chaining"
*>
fn SlotMap* SlotMap.init(&self, Allocator allocator, sz initial_capacity = DEFAULT_CAPACITY, uint max_slots = uint::max)
{
	uint shift = 0;
	// Clamped so a contract-free build with an out-of-range capacity cannot shift past 2^30.
	while (shift < 30 && ((sz)1 << shift) < initial_capacity) shift++;
	*self = {
		.allocator = allocator,
		.first = 1u << shift,
		.base_shift = shift,
		.free_head = NO_SLOT,
		.max_slots = max_slots,
		.salt = next_salt(),
	};
	grow(self);
	return self;
}

<*
 Initialize the map with the temp allocator. Handles and pointers die with the
 current `@pool` scope.

 @param initial_capacity : "slots in the first chunk, rounded up to a power of two"
 @param max_slots : "cap on slots ever created; beyond it insert returns CAPACITY_EXCEEDED"
 @require !self.is_initialized() : "SlotMap already initialized"
 @require initial_capacity > 0 && initial_capacity <= 1 << 30 : "initial_capacity must be in 1 ..= 2^30"
 @require max_slots > 0 : "max_slots must be positive"
 @return "self, for chaining"
*>
fn SlotMap* SlotMap.tinit(&self, sz initial_capacity = DEFAULT_CAPACITY, uint max_slots = uint::max)
{
	return self.init(tmem, initial_capacity, max_slots) @inline;
}

<*
 @return "true after init / tinit and before free"
*>
fn bool SlotMap.is_initialized(&self) @inline => (bool)self.allocator;

<*
 Release chunk memory and reset to the zero value. Values are not touched: free
 any owned resources first (for example with `@each`). Safe on a zero-value map.
*>
fn void SlotMap.free(&self)
{
	if (!self.allocator) return;
	for (uint c = 0; c < self.chunk_count; c++)
	{
		Slot* chunk = chunk_start(self, c);
		$if OVERALIGNED:
			alloc::free_aligned(self.allocator, chunk);
		$else
			alloc::free(self.allocator, chunk);
		$endif
	}
	*self = {};
}

<*
 Store a value and return its handle. O(1); reuses the most recently freed slot.

 @param value : "value to store"
 @require self.is_initialized() : "SlotMap not initialized"
 @return "handle to the new value"
 @return? CAPACITY_EXCEEDED : "max_slots reached and no free slot"
*>
fn Handle? SlotMap.insert(&self, Type value) @nodiscard
{
	uint index = self.free_head;
	Slot* slot;
	if (index != NO_SLOT)
	{
		slot = slot_at(self, index);
		self.free_head = slot.next_free;
	}
	else
	{
		if (self.slots >= self.max_slots) return CAPACITY_EXCEEDED~;
		if (self.slots == self.allocated) grow(self);
		index = self.slots++;
		slot = slot_at(self, index);
		slot.generation = self.salt;
	}
	slot.value = value;
	slot.generation++;
	self.count++;
	return { index, slot.generation };
}

<*
 @param handle : "handle from insert"
 @require self.is_initialized() : "SlotMap not initialized"
 @return "a copy of the value"
 @return? slotmap::STALE_HANDLE : "handle removed, cleared, null or foreign"
*>
fn Type? SlotMap.get(&self, Handle handle) @operator([]) @inline
{
	return lookup(self, handle)!.value;
}

<*
 @param handle : "handle from insert"
 @require self.is_initialized() : "SlotMap not initialized"
 @return "pointer to the value; stable until the value is removed or the map is freed"
 @return? slotmap::STALE_HANDLE : "handle removed, cleared, null or foreign"
*>
fn Type*? SlotMap.get_ref(&self, Handle handle) @inline
{
	return &lookup(self, handle)!.value;
}

<*
 Replace the value behind a live handle.

 @param handle : "handle from insert"
 @param value : "new value"
 @require self.is_initialized() : "SlotMap not initialized"
 @return? slotmap::STALE_HANDLE : "handle removed, cleared, null or foreign"
*>
fn void? SlotMap.set(&self, Handle handle, Type value)
{
	lookup(self, handle)!.value = value;
}

<*
 Remove a value; the handle and every copy of it become stale. Never allocates.
 After 2^31 reuses a slot's generation would repeat, so the slot is retired instead.

 @param handle : "handle from insert"
 @require self.is_initialized() : "SlotMap not initialized"
 @return "the removed value; the caller owns any resources it holds"
 @return? slotmap::STALE_HANDLE : "handle removed, cleared, null or foreign"
*>
fn Type? SlotMap.remove(&self, Handle handle)
{
	Slot* slot = lookup(self, handle)!;
	Type value = slot.value;
	release_slot(self, slot, handle.index);
	self.count--;
	return value;
}

<*
 @param handle : "handle to test"
 @return "true when the handle names a live value"
*>
fn bool SlotMap.contains(&self, Handle handle) @inline => @ok(lookup(self, handle));

<*
 Unchecked access for hot loops. The liveness check is a contract: it runs in safe
 builds only, so a stale handle in `--safe=no` builds is undefined behavior.

 @param handle : "live handle"
 @require self.contains(handle) : "stale handle"
 @return "pointer to the value"
*>
fn Type* SlotMap.get_unchecked(&self, Handle handle) @inline
{
	return &slot_at(self, handle.index).value;
}

<*
 @param index : "slot index"
 @return "the live handle at that index, or the null handle when the slot is free or out of range"
*>
fn Handle SlotMap.handle_at(&self, uint index)
{
	if (index >= self.slots) return {};
	uint generation = slot_at(self, index).generation;
	if (!(generation & 1)) return {};
	return { index, generation };
}

<*
 @return "number of live values"
*>
fn sz SlotMap.len(&self) @inline => self.count;

<*
 @return "true when no value is live"
*>
fn bool SlotMap.is_empty(&self) @inline => !self.count;

<*
 @return "slots backed by allocated memory (live, free and retired)"
*>
fn sz SlotMap.capacity(&self) @inline => self.allocated;

<*
 Remove every value without running anything on it. All handles become stale;
 chunk memory is kept. O(slots created).
*>
fn void SlotMap.clear(&self)
{
	self.free_head = NO_SLOT;
	self.count = 0;
	// Walk down so the lowest index ends up at the free-list head.
	for (uint index = self.slots; index > 0; index--)
	{
		Slot* slot = slot_at(self, index - 1);
		if (slot.generation & 1) slot.generation++;
		if (slot.generation == self.salt) continue; // retired
		slot.next_free = self.free_head;
		self.free_head = index - 1;
	}
}

<*
 Visit every live value in index order. Removing the current value inside the body is
 safe; values inserted during the walk may or may not be visited. Calling `free` (or
 `init` again) inside the body is a use-after-free: the walk keeps reading chunk memory.

 @require self.is_initialized() : "SlotMap not initialized"
*>
macro void SlotMap.@each(&self; @body(Handle handle, Type* value))
{
	SlotMap* map = self;
	ulong first = map.first;
	ulong end = first + map.slots;
	// Each outer step covers one chunk: v in [2^msb, 2^(msb+1)).
	for (ulong v = first; v < end;)
	{
		ulong chunk_end = min(v * 2, end);
		Slot* slot = (Slot*)(map.bases[v.clz() - CLZ_MIN] + (uptr)v * Slot::size);
		for (; v < chunk_end; v++, slot++)
		{
			if (slot.generation & 1) @body((Handle){ (uint)(v - first), slot.generation }, &slot.value);
		}
	}
}

// --- internals ---

<*
 Address of slot `index`: one add, one lzcnt, one table load, one scaled add.
 Chunk k covers indices [first * (2^k - 1), first * (2^(k+1) - 1)); v = index + first
 lies in [2^msb, 2^(msb+1)) with msb = base_shift + k.
*>
macro Slot* slot_at(SlotMap* self, uint index) @private
{
	ulong v = (ulong)index + self.first;
	return (Slot*)(self.bases[v.clz() - CLZ_MIN] + (uptr)v * Slot::size);
}

<*
 Real start of chunk k (undoes the -2^msb base offset).
*>
macro Slot* chunk_start(SlotMap* self, uint k) @private
{
	uint msb = self.base_shift + k;
	return (Slot*)(self.bases[63 - msb - CLZ_MIN] + ((uptr)1 << msb) * Slot::size);
}

<*
 Checked lookup: always on, independent of safe mode.
*>
fn Slot*? lookup(SlotMap* self, Handle handle) @inline @private
{
	if (handle.index >= self.slots) return STALE_HANDLE~;
	Slot* slot = slot_at(self, handle.index);
	// Odd-generation test rejects the null handle even when the salt is 0.
	if (slot.generation != handle.generation || !(handle.generation & 1)) return STALE_HANDLE~;
	return slot;
}

<*
 Mark a live slot free and link it, unless its generation would wrap back to the salt.
*>
fn void release_slot(SlotMap* self, Slot* slot, uint index) @inline @private
{
	slot.generation++;
	if (slot.generation == self.salt) return; // retired: generation space exhausted
	slot.next_free = self.free_head;
	self.free_head = index;
}

<*
 Allocate the next chunk, trimmed to what max_slots can ever use.
*>
fn void grow(SlotMap* self) @private
{
	uint k = self.chunk_count;
	assert(k < MAX_CHUNKS, "SlotMap chunk table exhausted");
	uint msb = self.base_shift + k;
	ulong start = ((ulong)1 << msb) - self.first;
	ulong len = min((ulong)1 << msb, (ulong)self.max_slots - start);
	$if OVERALIGNED:
		Slot* chunk = alloc::alloc_array_aligned(self.allocator, Slot, (sz)len).ptr;
	$else
		Slot* chunk = alloc::alloc_array(self.allocator, Slot, (sz)len).ptr;
	$endif
	// Pre-offset so that slot_at needs no subtraction; never dereferenced below the chunk.
	self.bases[63 - msb - CLZ_MIN] = (uptr)chunk - ((uptr)1 << msb) * Slot::size;
	self.chunk_count++;
	self.allocated = (uint)(start + len);
}
