<*
 Fixed-capacity least-recently-used cache. All memory (node array + FlatMap index) is allocated at
 `init`; `put`, `get` and `remove` never allocate. Recency is an index-linked list over the node
 array; a FlatMap maps key -> node index.

 Ownership: keys and values are stored by value. The cache never frees them: `put` hands back
 whatever it stops referencing through `evicted`, and `free` / `clear` leave freeing live entries
 to the caller (walk them with `@each` first).

 `Value*` results are valid until the next `put`, `remove`, `clear` or `free`.

 @require $defined((Key){}.hash()) : "Key needs .hash(); see stdx::hash::@fields"
*>
module stdx::collections::lru <Key, Value>;
import stdx::collections::flatmap;

<* Largest capacity: the FlatMap index entry limit. *>
const uint MAX_CAPACITY = flatmap::MAX_ENTRIES{Key, uint};
const uint NIL @private = uint::max;
const bool NODE_OVERALIGNED @private = Node::alignment > mem::DEFAULT_MEM_ALIGNMENT;

struct Entry
{
	Key key;
	Value value;
}

struct Node @private
{
	Entry entry;
	uint prev;
	uint next;
}

struct LruCache
{
	Allocator allocator;
	FlatMap{Key, uint} index;
	Node* nodes;
	<* Maximum entries (field name differs from the capacity() method C3 forbids sharing). *>
	uint limit;
	uint count;
	<* Most recently used node, NIL when empty. *>
	uint head;
	<* Least recently used node, NIL when empty. *>
	uint tail;
	<* Singly linked (via next) list of unused nodes. *>
	uint free_head;
}

<*
 Allocate a cache holding at most `capacity` entries.

 @param [&inout] allocator : "Allocator for the node array and index"
 @param capacity : "Maximum number of entries"
 @require !self.is_initialized() : "Cache was already initialized"
 @require capacity > 0 && capacity <= MAX_CAPACITY : "capacity must be in 1 ... MAX_CAPACITY (FlatMap MAX_ENTRIES)"
 @return "self"
*>
fn LruCache* LruCache.init(&self, Allocator allocator, sz capacity)
{
	*self = { .allocator = allocator, .limit = (uint)capacity };
	$if NODE_OVERALIGNED:
		self.nodes = alloc::alloc_array_aligned(allocator, Node, capacity).ptr;
	$else
		self.nodes = alloc::alloc_array(allocator, Node, capacity).ptr;
	$endif
	self.index.init(allocator, capacity, max_entries: capacity);
	lru_reset_links(self);
	return self;
}

<*
 Allocate with the temp allocator.

 @param capacity : "Maximum number of entries"
 @require !self.is_initialized() : "Cache was already initialized"
 @require capacity > 0 && capacity <= MAX_CAPACITY : "capacity must be in 1 ... MAX_CAPACITY (FlatMap MAX_ENTRIES)"
 @return "self"
*>
fn LruCache* LruCache.tinit(&self, sz capacity)
{
	return self.init(tmem, capacity) @inline;
}

<*
 @return "true after init / tinit and before free"
*>
fn bool LruCache.is_initialized(&self) @inline => self.allocator != null;

<*
 Release the node array and index and reset to the zero value. Does not free keys or values.
*>
fn void LruCache.free(&self)
{
	if (!self.allocator) return;
	self.index.free();
	$if NODE_OVERALIGNED:
		alloc::free_aligned(self.allocator, self.nodes);
	$else
		alloc::free(self.allocator, self.nodes);
	$endif
	*self = {};
}

<*
 Look up `key` and mark it most recently used.

 @param key : "Key to look up"
 @require self.is_initialized() : "Cache must be initialized"
 @return "Pointer to the cached value, valid until the next put / remove / clear / free"
 @return? NOT_FOUND
*>
fn Value*? LruCache.get(&self, Key key)
{
	uint i = self.index.get(key)!;
	lru_move_to_front(self, i);
	return &self.nodes[i].entry.value;
}

<*
 Look up `key` without changing recency.

 @param key : "Key to look up"
 @require self.is_initialized() : "Cache must be initialized"
 @return "Pointer to the cached value, valid until the next put / remove / clear / free"
 @return? NOT_FOUND
*>
fn Value*? LruCache.peek(&self, Key key)
{
	uint i = self.index.get(key)!;
	return &self.nodes[i].entry.value;
}

<*
 Insert or replace `key` as the most recently used entry. When the cache is full and `key` is new,
 the least recently used entry is evicted.

 `evicted` receives everything the cache stops referencing, so the caller can free it:
 on eviction the old `{ key, value }`; on replace `{ key (the argument; the cache keeps its
 original equal key), previous value }`.

 @param key : "Key (stored by value)"
 @param value : "Value (stored by value)"
 @param [out] evicted : "optional; receives the evicted or replaced entry"
 @require self.is_initialized() : "Cache must be initialized"
 @return "true when an entry was evicted or replaced (evicted was written if given)"
*>
fn bool LruCache.put(&self, Key key, Value value, Entry* evicted = null)
{
	if (try i = self.index.get(key))
	{
		Node* node = &self.nodes[i];
		if (evicted) *evicted = { key, node.entry.value };
		node.entry.value = value;
		lru_move_to_front(self, i);
		return true;
	}
	uint i;
	bool dropped;
	if (self.count == self.limit)
	{
		i = self.tail;
		Node* old = &self.nodes[i];
		if (evicted) *evicted = old.entry;
		self.index.remove(old.entry.key)!!;
		lru_unlink(self, i);
		dropped = true;
	}
	else
	{
		i = self.free_head;
		self.free_head = self.nodes[i].next;
		self.count++;
	}
	self.nodes[i].entry = { key, value };
	lru_push_front(self, i);
	self.index.set(key, i);
	return dropped;
}

<*
 Remove `key` and return its value. Does not free anything; pass `removed` to get the stored
 key and value so owned memory can be freed.

 @param key : "Key to remove"
 @param [out] removed : "optional; receives the stored entry (key as stored, value)"
 @require self.is_initialized() : "Cache must be initialized"
 @return "The removed value"
 @return? NOT_FOUND
*>
fn Value? LruCache.remove(&self, Key key, Entry* removed = null)
{
	uint i = self.index.take(key)!;
	if (removed) *removed = self.nodes[i].entry;
	lru_unlink(self, i);
	self.nodes[i].next = self.free_head;
	self.free_head = i;
	self.count--;
	return self.nodes[i].entry.value;
}

<*
 @param key : "Key to look up"
 @return "true when `key` is cached (recency unchanged)"
*>
fn bool LruCache.has_key(&self, Key key) => self.index.has_key(key);

<*
 @return "The least recently used entry (next to be evicted), valid until the next put / remove / clear / free"
 @return? NO_MORE_ELEMENT
*>
fn Entry*? LruCache.oldest(&self)
{
	if (!self.count) return NO_MORE_ELEMENT~;
	return &self.nodes[self.tail].entry;
}

<*
 @return "Number of cached entries"
*>
fn sz LruCache.len(&self) @inline => self.count;

<*
 @return "Maximum number of entries"
*>
fn sz LruCache.capacity(&self) @inline => self.limit;

<*
 Drop every entry, keeping the allocation. Does not free keys or values.
 @require self.is_initialized() : "Cache must be initialized"
*>
fn void LruCache.clear(&self)
{
	self.index.clear();
	lru_reset_links(self);
}

<*
 Visit entries from most to least recently used without changing recency. Safe on a zero-value
 or freed cache. Do not get, put or remove inside the body (checked in safe builds).
*>
macro void LruCache.@each(&self; @body(Key key, Value* value))
{
	if (!self.count) return;
	$if env::COMPILER_SAFE_MODE:
		uint __head = self.head;
		uint __count = self.count;
	$endif
	for (uint __i = self.head; __i != NIL; __i = self.nodes[__i].next)
	{
		@body(self.nodes[__i].entry.key, &self.nodes[__i].entry.value);
		$if env::COMPILER_SAFE_MODE:
			assert(self.head == __head && self.count == __count, "LruCache modified during @each");
		$endif
	}
}

// --- private

fn void lru_reset_links(LruCache* self) @private
{
	self.count = 0;
	self.head = NIL;
	self.tail = NIL;
	self.free_head = 0;
	uint last = self.limit - 1;
	for (uint i = 0; i < last; i++) self.nodes[i].next = i + 1;
	self.nodes[last].next = NIL;
}

fn void lru_unlink(LruCache* self, uint i) @private @inline
{
	Node* n = &self.nodes[i];
	if (n.prev != NIL)
	{
		self.nodes[n.prev].next = n.next;
	}
	else
	{
		self.head = n.next;
	}
	if (n.next != NIL)
	{
		self.nodes[n.next].prev = n.prev;
	}
	else
	{
		self.tail = n.prev;
	}
}

fn void lru_push_front(LruCache* self, uint i) @private @inline
{
	Node* n = &self.nodes[i];
	n.prev = NIL;
	n.next = self.head;
	if (self.head != NIL)
	{
		self.nodes[self.head].prev = i;
	}
	else
	{
		self.tail = i;
	}
	self.head = i;
}

fn void lru_move_to_front(LruCache* self, uint i) @private @inline
{
	if (self.head == i) return;
	lru_unlink(self, i);
	lru_push_front(self, i);
}
