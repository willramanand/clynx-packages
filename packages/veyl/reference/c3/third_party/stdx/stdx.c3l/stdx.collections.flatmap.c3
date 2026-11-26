<*
 Open-addressing hash map: Robin Hood linear probing, backward-shift delete (no tombstones),
 power-of-two capacity, grows at 7/8 load. Hashes, keys and values live in one allocation;
 no per-entry allocation. API names follow std `HashMap`.

 Ownership: keys and values are stored by value (bitwise copy). The map never allocates or frees
 keys or values.
 Porting from std `HashMap`: std copies String keys on insert and frees them on remove; FlatMap does NOT.

 Owned-key pattern (e.g. heap Strings):
 ```
 String k = name.copy(mem);
 if (map.set(k, v)) free(k);                 // replaced: the map kept its original equal key
 String old;
 if (@ok(map.remove(probe, &old))) free(old); // stored key handed back on remove / take
 map.@each_ref(; String* key, int* val) { free(*key); };
 map.free();                                 // keys first, then the table
 ```

 Pointers from `get_ref`, `get_or_create_ref` and `@each_ref` are invalidated by any insert,
 remove, `clear`, `reserve` or `free`. Mutating the map inside `@each` / `@each_ref` is not allowed.

 `version` is bumped on every table reallocation, `clear` and `free` (kept for invalidation checks).
 No `view()`: slots are sparse (empty slots hold garbage) and Robin Hood insert / backward-shift
 remove move entries between slots without reallocating, so a slot view would be meaningless.

 A zero-value map lazily initializes with the temp allocator on first insert, like std.

 @require $defined((Key){}.hash()) : "Key needs .hash(); see stdx::hash::@fields"
*>
module stdx::collections::flatmap <Key, Value>;
import stdx::hash, std::io @norecurse;

<* Default capacity in entries. *>
const sz DEFAULT_CAPACITY = 16;
<* Hard slot limit (power of two). *>
const uint MAX_SLOTS = 1u << 30;
<* Most entries a map can hold (7/8 of MAX_SLOTS). *>
const uint MAX_ENTRIES = MAX_SLOTS - MAX_SLOTS / 8;
const uint MIN_SLOTS @private = 8;
const uint NONE @private = uint::max;
const usz KV_ALIGN @private = Key::alignment > Value::alignment ? Key::alignment : Value::alignment;
const usz BLOCK_ALIGN @private = KV_ALIGN > uint::alignment ? KV_ALIGN : uint::alignment;
const bool OVERALIGNED @private = BLOCK_ALIGN > mem::DEFAULT_MEM_ALIGNMENT;

struct FlatMap (Printable)
{
	Allocator allocator;
	<* Per slot: 0 = empty, otherwise `mix32(key.hash()) | 1`. Start of the single allocation. *>
	uint* hashes;
	Key* key_slots;
	Value* value_slots;
	<* Slot count: 0 or a power of two. *>
	uint capacity;
	uint count;
	<* Grow when count reaches this (7/8 of capacity). *>
	uint grow_at;
	uint max_entries;
	<* 32 - log2(capacity): home slot = stored hash >> shift. *>
	uint shift;
	<* Bumped on every table reallocation, clear and free; survives `free`. *>
	uint version;
}

<*
 Initialize with room for `capacity` entries before the first growth.

 @param [&inout] allocator : "Allocator for the table"
 @param capacity : "Entries that fit without growing"
 @param max_entries : "Inserting past this fails (try_set) or panics (set); bounds untrusted input"
 @require !self.is_initialized() : "Map was already initialized"
 @require capacity >= 0 && capacity <= MAX_ENTRIES : "capacity out of range"
 @require max_entries > 0 : "max_entries must be at least 1"
 @return "self"
*>
fn FlatMap* FlatMap.init(&self, Allocator allocator, sz capacity = DEFAULT_CAPACITY, sz max_entries = int::max)
{
	// Keep `version` monotonic across free + init.
	*self = { .allocator = allocator, .max_entries = max_entries > MAX_ENTRIES ? MAX_ENTRIES : (uint)max_entries,
		.version = self.version + 1 };
	if (capacity > 0) flatmap_rehash(self, slots_for((uint)capacity));
	return self;
}

<*
 Initialize with the temp allocator.

 @param capacity : "Entries that fit without growing"
 @param max_entries : "Inserting past this fails (try_set) or panics (set)"
 @require !self.is_initialized() : "Map was already initialized"
 @require capacity >= 0 && capacity <= MAX_ENTRIES : "capacity out of range"
 @require max_entries > 0 : "max_entries must be at least 1"
 @return "self"
*>
fn FlatMap* FlatMap.tinit(&self, sz capacity = DEFAULT_CAPACITY, sz max_entries = int::max)
{
	return self.init(tmem, capacity, max_entries) @inline;
}

<*
 Initialize as an explicit copy of `other` (same capacity and max_entries; keys and values copied bitwise).

 @param [&inout] allocator : "Allocator for the new table"
 @param [&in] other : "Map to copy"
 @require !self.is_initialized() : "Map was already initialized"
 @return "self"
*>
fn FlatMap* FlatMap.init_from_map(&self, Allocator allocator, FlatMap* other)
{
	*self = { .allocator = allocator, .max_entries = other.max_entries ?: MAX_ENTRIES, .version = self.version + 1 };
	if (!other.capacity) return self;
	flatmap_rehash(self, other.capacity);
	uint cap = other.capacity;
	mem::copy(self.hashes, other.hashes, (sz)cap * uint::size);
	mem::copy(self.key_slots, other.key_slots, (sz)cap * Key::size);
	mem::copy(self.value_slots, other.value_slots, (sz)cap * Value::size);
	self.count = other.count;
	return self;
}

<*
 Initialize as a copy of `other` using the temp allocator.

 @param [&in] other : "Map to copy"
 @require !self.is_initialized() : "Map was already initialized"
 @return "self"
*>
fn FlatMap* FlatMap.tinit_from_map(&self, FlatMap* other)
{
	return self.init_from_map(tmem, other) @inline;
}

<*
 @return "true once init / tinit ran or a zero-value map lazily initialized"
*>
fn bool FlatMap.is_initialized(&self) @inline => self.allocator != null;

<*
 Release the table and reset to the zero value (except `version`, which is bumped).
 Does not free keys or values themselves.
*>
fn void FlatMap.free(&self)
{
	if (self.allocator && self.hashes) flatmap_free_block(self.allocator, self.hashes);
	uint version = self.version;
	*self = {};
	self.version = version + 1;
}

<*
 Insert or replace. Lazily initializes a zero-value map with `tmem`.
 Panics when a new key would exceed `max_entries`; use `try_set` for untrusted input.

 @param key : "Key (stored by value, not copied)"
 @param value : "Value"
 @return "true when an existing value was replaced"
*>
fn bool FlatMap.set(&self, Key key, Value value) @operator([]=)
{
	bool? replaced = flatmap_put(self, key, value);
	if (catch replaced) abort("FlatMap.set: max_entries (%d) exceeded; use try_set for untrusted input", self.max_entries);
	return replaced;
}

<*
 Insert or replace, failing instead of growing past `max_entries`.

 @param key : "Key (stored by value, not copied)"
 @param value : "Value"
 @return? CAPACITY_EXCEEDED
*>
fn void? FlatMap.try_set(&self, Key key, Value value)
{
	flatmap_put(self, key, value)!;
}

<*
 @param key : "Key to look up"
 @return "Copy of the value"
 @return? NOT_FOUND
*>
fn Value? FlatMap.get(&self, Key key) @operator([])
{
	uint i = flatmap_find(self, key, slot_hash(key));
	if (i == NONE) return NOT_FOUND~;
	return self.value_slots[i];
}

<*
 @param key : "Key to look up"
 @return "Pointer to the stored value, valid until the next insert / remove / clear / reserve / free"
 @return? NOT_FOUND
*>
fn Value*? FlatMap.get_ref(&self, Key key)
{
	uint i = flatmap_find(self, key, slot_hash(key));
	if (i == NONE) return NOT_FOUND~;
	return &self.value_slots[i];
}

<*
 Pointer to the value for `key`, inserting a zero value first when missing.
 Panics when the insert would exceed `max_entries`.

 @param key : "Key to look up or insert"
 @return "Pointer to the stored value, valid until the next insert / remove / clear / reserve / free"
*>
fn Value* FlatMap.get_or_create_ref(&self, Key key) @operator(&[])
{
	uint h = slot_hash(key);
	uint i = flatmap_find(self, key, h);
	if (i != NONE) return &self.value_slots[i];
	if (catch flatmap_make_room(self))
	{
		abort("FlatMap.get_or_create_ref: max_entries (%d) exceeded", self.max_entries);
	}
	return &self.value_slots[flatmap_insert_new(self, h, key, {})];
}

<*
 Return the value for `key`; when missing, evaluate `#expr` once, insert it and return it.
 Panics when the insert would exceed `max_entries`.

 @param key : "Key to look up or insert"
 @param #expr : "Evaluated only when the key is missing"
 @require $defined(Value val = #expr) : "#expr must produce a Value"
 @return "Existing or newly inserted value"
*>
macro Value FlatMap.@get_or_set(&self, Key key, Value #expr)
{
	uint h = slot_hash(key);
	uint i = flatmap_find(self, key, h);
	if (i != NONE) return self.value_slots[i];
	Value val = #expr;
	self.set(key, val);
	return val;
}

<*
 @param key : "Key to look up"
 @return "true when key is present"
*>
fn bool FlatMap.has_key(&self, Key key) => flatmap_find(self, key, slot_hash(key)) != NONE;

<*
 Remove `key` (backward-shift delete, no tombstones).

 @param key : "Key to remove"
 @param [out] stored_key : "optional; receives the key as stored in the map (so an owned key can be freed)"
 @return? NOT_FOUND
*>
fn void? FlatMap.remove(&self, Key key, Key* stored_key = null) @maydiscard
{
	uint i = flatmap_find(self, key, slot_hash(key));
	if (i == NONE) return NOT_FOUND~;
	if (stored_key) *stored_key = self.key_slots[i];
	flatmap_erase_slot(self, i);
}

<*
 Remove `key` and return its value.

 @param key : "Key to remove"
 @param [out] stored_key : "optional; receives the key as stored in the map (so an owned key can be freed)"
 @return "The removed value"
 @return? NOT_FOUND
*>
fn Value? FlatMap.take(&self, Key key, Key* stored_key = null)
{
	uint i = flatmap_find(self, key, slot_hash(key));
	if (i == NONE) return NOT_FOUND~;
	if (stored_key) *stored_key = self.key_slots[i];
	Value v = self.value_slots[i];
	flatmap_erase_slot(self, i);
	return v;
}

<*
 Remove every entry; keeps the table allocated. Does not free keys or values themselves.
*>
fn void FlatMap.clear(&self)
{
	self.version++;
	if (!self.count) return;
	mem::clear(self.hashes, (sz)self.capacity * uint::size);
	self.count = 0;
}

<*
 Make room for `additional` more entries without further growth. Lazily initializes with `tmem`.
 Use `try_reserve` when `additional` comes from untrusted input.

 @param additional : "Extra entries to reserve for"
 @require additional >= 0 && additional <= self.entry_limit() - self.len() : "reservation exceeds max_entries"
*>
fn void FlatMap.reserve(&self, sz additional)
{
	flatmap_lazy_init(self);
	flatmap_reserve(self, (uint)additional);
}

<*
 Like `reserve`, but fails instead of reserving past `max_entries`. Lazily initializes with `tmem`.

 @param additional : "Extra entries to reserve for; may be untrusted"
 @return? CAPACITY_EXCEEDED : "additional negative or past max_entries"
*>
fn void? FlatMap.try_reserve(&self, sz additional)
{
	if (additional < 0 || additional > self.entry_limit() - self.len()) return CAPACITY_EXCEEDED~;
	flatmap_lazy_init(self);
	flatmap_reserve(self, (uint)additional);
}

<*
 @return "Most entries this map accepts: max_entries, or the lazy-init default for a zero-value map"
*>
fn sz FlatMap.entry_limit(&self) @inline => self.allocator ? (sz)self.max_entries : (sz)MAX_ENTRIES;

<*
 @return "Number of entries"
*>
fn sz FlatMap.len(&self) @inline => self.count;

<*
 @return "true when the map has no entries"
*>
fn bool FlatMap.is_empty(&self) @inline => !self.count;

<*
 Visit every entry by value in slot order. Do not insert or remove inside the body.
*>
macro void FlatMap.@each(&self; @body(key, value))
{
	if (!self.count) return;
	$if env::COMPILER_SAFE_MODE:
		uint __version = self.version;
		uint __count = self.count;
	$endif
	for (uint __i = 0; __i < self.capacity; __i++)
	{
		if (!self.hashes[__i]) continue;
		@body(self.key_slots[__i], self.value_slots[__i]);
		$if env::COMPILER_SAFE_MODE:
			assert(self.version == __version && self.count == __count, "FlatMap modified during @each");
		$endif
	}
}

<*
 Visit every entry by pointer in slot order. Values may be modified in place; keys must not
 be changed in a way that alters their hash or equality. Do not insert or remove inside the body.
*>
macro void FlatMap.@each_ref(&self; @body(Key* key, Value* value))
{
	if (!self.count) return;
	$if env::COMPILER_SAFE_MODE:
		uint __version = self.version;
		uint __count = self.count;
	$endif
	for (uint __i = 0; __i < self.capacity; __i++)
	{
		if (!self.hashes[__i]) continue;
		@body(&self.key_slots[__i], &self.value_slots[__i]);
		$if env::COMPILER_SAFE_MODE:
			assert(self.version == __version && self.count == __count, "FlatMap modified during @each_ref");
		$endif
	}
}

<*
 @param [&inout] allocator : "Allocator for the returned slice"
 @return "Copy of all keys in slot order (bitwise; String keys are not duplicated), empty when the map is empty. Over-aligned Key: free with alloc::free_aligned"
*>
fn Key[] FlatMap.keys(&self, Allocator allocator)
{
	if (!self.count) return {};
	$if Key::alignment > mem::DEFAULT_MEM_ALIGNMENT:
		Key[] list = alloc::alloc_array_aligned(allocator, Key, self.count);
	$else
		Key[] list = alloc::alloc_array(allocator, Key, self.count);
	$endif
	uint n;
	for (uint i = 0; i < self.capacity; i++)
	{
		if (self.hashes[i]) list[n++] = self.key_slots[i];
	}
	return list;
}

<*
 @return "Copy of all keys in slot order, allocated with tmem"
*>
fn Key[] FlatMap.tkeys(&self) => self.keys(tmem) @inline;

<*
 @param [&inout] allocator : "Allocator for the returned slice"
 @return "Copy of all values in slot order, empty when the map is empty. Over-aligned Value: free with alloc::free_aligned"
*>
fn Value[] FlatMap.values(&self, Allocator allocator)
{
	if (!self.count) return {};
	$if Value::alignment > mem::DEFAULT_MEM_ALIGNMENT:
		Value[] list = alloc::alloc_array_aligned(allocator, Value, self.count);
	$else
		Value[] list = alloc::alloc_array(allocator, Value, self.count);
	$endif
	uint n;
	for (uint i = 0; i < self.capacity; i++)
	{
		if (self.hashes[i]) list[n++] = self.value_slots[i];
	}
	return list;
}

<*
 @return "Copy of all values in slot order, allocated with tmem"
*>
fn Value[] FlatMap.tvalues(&self) => self.values(tmem) @inline;

<*
 Print as `{ key: value, ... }`.

 @param [&inout] formatter : "Output formatter"
 @return "Characters written"
 @return? io::BUFFER_EXCEEDED, io::INCOMPLETE_WRITE
*>
fn sz? FlatMap.to_format(&self, Formatter* formatter) @dynamic
{
	sz len = formatter.print("{ ")!;
	bool first = true;
	for (uint i = 0; i < self.capacity; i++)
	{
		if (!self.hashes[i]) continue;
		if (!first) len += formatter.print(", ")!;
		first = false;
		len += formatter.printf("%s: %s", self.key_slots[i], self.value_slots[i])!;
	}
	return len + formatter.print(" }");
}

// --- private

macro uint slot_hash(Key key) @private => hash::mix32(key.hash()) | 1;

<* Smallest power-of-two slot count whose 7/8 load holds `entries`. *>
fn uint slots_for(uint entries) @private
{
	uint slots = MIN_SLOTS;
	while (slots - slots / 8 < entries) slots <<= 1;
	return slots;
}

macro void flatmap_lazy_init(FlatMap* self) @private
{
	if (!self.allocator) self.tinit(0);
}

fn uint flatmap_find(FlatMap* self, Key key, uint h) @private @inline
{
	if (!self.count) return NONE;
	uint mask = self.capacity - 1;
	uint shift = self.shift;
	uint* hashes = self.hashes;
	uint i = h >> shift;
	uint dist = 0;
	while (true)
	{
		uint sh = hashes[i];
		if (sh == h && equals(self.key_slots[i], key)) return i;
		if (!sh || ((i - (sh >> shift)) & mask) < dist) return NONE;
		i = (i + 1) & mask;
		dist++;
	}
}

fn void flatmap_reserve(FlatMap* self, uint additional) @private
{
	uint needed = self.count + additional;
	if (needed <= self.grow_at && self.capacity) return;
	flatmap_rehash(self, slots_for(needed));
}

<* Ensure one more entry fits. *>
fn void? flatmap_make_room(FlatMap* self) @private
{
	flatmap_lazy_init(self);
	if (self.count >= self.max_entries) return CAPACITY_EXCEEDED~;
	if (self.count < self.grow_at) return;
	if (self.capacity >= MAX_SLOTS) return CAPACITY_EXCEEDED~;
	flatmap_rehash(self, self.capacity ? self.capacity * 2 : MIN_SLOTS);
}

fn bool? flatmap_put(FlatMap* self, Key key, Value value) @private
{
	uint h = slot_hash(key);
	uint i = flatmap_find(self, key, h);
	if (i != NONE)
	{
		self.value_slots[i] = value;
		return true;
	}
	flatmap_make_room(self)!;
	flatmap_insert_new(self, h, key, value);
	return false;
}

<*
 Robin Hood insert of a key known to be absent; room must exist.
 @return "Slot where `key` ended up"
*>
fn uint flatmap_insert_new(FlatMap* self, uint h, Key key, Value value) @private
{
	uint mask = self.capacity - 1;
	uint shift = self.shift;
	uint* hashes = self.hashes;
	uint i = h >> shift;
	uint dist = 0;
	uint placed = NONE;
	self.count++;
	while (true)
	{
		uint sh = hashes[i];
		if (!sh)
		{
			hashes[i] = h;
			self.key_slots[i] = key;
			self.value_slots[i] = value;
			return placed == NONE ? i : placed;
		}
		uint d = (i - (sh >> shift)) & mask;
		if (d < dist)
		{
			// Steal from the richer entry and carry it forward.
			hashes[i] = h;
			h = sh;
			@swap(self.key_slots[i], key);
			@swap(self.value_slots[i], value);
			if (placed == NONE) placed = i;
			dist = d;
		}
		i = (i + 1) & mask;
		dist++;
	}
}

<* Backward-shift delete: pull following displaced entries one slot back. *>
fn void flatmap_erase_slot(FlatMap* self, uint i) @private
{
	uint mask = self.capacity - 1;
	uint shift = self.shift;
	uint* hashes = self.hashes;
	while (true)
	{
		uint next = (i + 1) & mask;
		uint sh = hashes[next];
		if (!sh || ((next - (sh >> shift)) & mask) == 0) break;
		hashes[i] = sh;
		self.key_slots[i] = self.key_slots[next];
		self.value_slots[i] = self.value_slots[next];
		i = next;
	}
	hashes[i] = 0;
	self.count--;
}

<* Byte offsets of the keys and values arrays, and the total block size, for `slots`. *>
macro sz[3] block_layout(uint slots) @private
{
	sz keys_at = align_up((sz)slots * uint::size, Key::alignment);
	sz values_at = align_up(keys_at + (sz)slots * Key::size, Value::alignment);
	return { keys_at, values_at, values_at + (sz)slots * Value::size };
}

macro sz align_up(sz offset, sz $align) @private => (offset + $align - 1) & ~($align - 1);

fn void flatmap_free_block(Allocator allocator, void* block) @private
{
	$if OVERALIGNED:
		alloc::free_aligned(allocator, block);
	$else
		alloc::free(allocator, block);
	$endif
}

<* Move all entries into a fresh table of `slots` slots (power of two, >= MIN_SLOTS). *>
fn void flatmap_rehash(FlatMap* self, uint slots) @private
{
	sz[3] layout = block_layout(slots);
	$if OVERALIGNED:
		char* block = alloc::malloc_aligned(self.allocator, layout[2], BLOCK_ALIGN)!!;
	$else
		char* block = alloc::malloc(self.allocator, layout[2]);
	$endif
	uint* old_hashes = self.hashes;
	Key* old_keys = self.key_slots;
	Value* old_values = self.value_slots;
	uint old_capacity = self.capacity;

	self.hashes = (uint*)block;
	self.key_slots = (Key*)(block + layout[0]);
	self.value_slots = (Value*)(block + layout[1]);
	mem::clear(self.hashes, (sz)slots * uint::size);
	self.capacity = slots;
	self.grow_at = slots - slots / 8;
	self.shift = 32 - (uint)slots.ctz();
	self.version++;
	uint live = self.count;
	self.count = 0;
	for (uint i = 0; i < old_capacity && self.count < live; i++)
	{
		uint h = old_hashes[i];
		if (h) flatmap_insert_new(self, h, old_keys[i], old_values[i]);
	}
	if (old_hashes) flatmap_free_block(self.allocator, old_hashes);
}
