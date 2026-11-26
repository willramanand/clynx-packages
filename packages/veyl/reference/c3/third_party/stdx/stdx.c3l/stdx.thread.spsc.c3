<*
 Bounded lock-free single-producer / single-consumer ring (Lamport queue with cached
 opposite indices). Wait-free: every call finishes in a bounded number of steps, never
 blocks and never allocates after init.

 Exactly one thread may act as producer (`try_push`, `push_all`) and exactly one as
 consumer (`try_pop`, `pop_into`) at any time; the roles may move between threads only
 with external synchronization. `Type` is copied by value; the ring never frees or
 drops elements (drain before `free` if they own resources).

 @require Type::size > 0 : "Type must have a size"
*>
module stdx::thread::spsc <Type>;
import std::atomic, std::thread;

<*
 Indices `head` / `tail` only grow (64-bit, no wrap in practice); slot = index & mask.
 Consumer-written and producer-written fields sit on separate cache lines (char[64]
 padding instead of @align(64), so any allocation works).
*>
struct SpscRing
{
	Allocator allocator;
	Type* buffer;
	ulong mask;
	char[64] pad0;
	Atomic{ulong} head;   // next index to read; written by the consumer only
	ulong cached_tail;    // consumer's last view of `tail`
	char[64] pad1;
	Atomic{ulong} tail;   // next index to write; written by the producer only
	ulong cached_head;    // producer's last view of `head`
	char[64] pad2;
}

<*
 Allocate the slot buffer. `capacity` is rounded up to a power of two.

 @param [&inout] allocator : "Allocator for the slot buffer; must outlive the ring"
 @param capacity : "Minimum number of elements the ring can hold"
 @require capacity > 0 && capacity <= 1 << 30 : "capacity must be in 1..2^30"
 @require !self.is_initialized() : "SpscRing already initialized"
 @return "self, for chaining"
*>
fn SpscRing* SpscRing.init(&self, Allocator allocator, sz capacity)
{
	sz size = 1;
	while (size < capacity) size <<= 1;
	*self = { .allocator = allocator, .mask = (ulong)size - 1 };
	self.buffer = alloc::alloc_array(allocator, Type, size).ptr;
	return self;
}

<* @return "True between init() and free()." *>
fn bool SpscRing.is_initialized(&self) @inline => self.buffer != null;

<*
 Release the slot buffer. Neither side may be using the ring. Safe on a zero value.
 Elements still queued are discarded without any drop.
*>
fn void SpscRing.free(&self)
{
	if (!self.buffer) return;
	alloc::free(self.allocator, self.buffer);
	*self = {};
}

<* @return "Number of slots (a power of two)." *>
fn sz SpscRing.capacity(&self) @inline => (sz)self.mask + 1;

<*
 Producer only. Copy `value` into the ring.

 @require self.is_initialized() : "SpscRing not initialized"
 @return? thread::CHANNEL_BLOCKED : "The ring is full; nothing was written."
*>
fn void? SpscRing.try_push(&self, Type value)
{
	// RELAXED: `tail` is only written by this (the producer) thread.
	ulong tail = self.tail.load(RELAXED);
	if (tail - self.cached_head > self.mask)
	{
		// ACQUIRE pairs with the consumer's RELEASE store of `head`: its reads of the
		// slots it freed happen-before our overwrite of them.
		self.cached_head = self.head.load(ACQUIRE);
		if (tail - self.cached_head > self.mask) return thread::CHANNEL_BLOCKED~;
	}
	self.buffer[tail & self.mask] = value;
	// RELEASE pairs with the consumer's ACQUIRE load of `tail`: the slot write is
	// visible before the consumer sees the new index.
	self.tail.store(tail + 1, RELEASE);
}

<*
 Producer only. Copy as many leading elements of `values` as fit, publishing them
 with a single index store.

 @param [in] values : "Elements to enqueue, in order"
 @require self.is_initialized() : "SpscRing not initialized"
 @return "Number of elements written (0 if full); the prefix values[:n] was queued."
*>
fn sz SpscRing.push_all(&self, Type[] values)
{
	ulong tail = self.tail.load(RELAXED);
	ulong cap = self.mask + 1;
	ulong free = cap - (tail - self.cached_head);
	if (free < (ulong)values.len)
	{
		// ACQUIRE: see try_push.
		self.cached_head = self.head.load(ACQUIRE);
		free = cap - (tail - self.cached_head);
	}
	ulong n = min(free, (ulong)values.len);
	if (n == 0) return 0;
	copy_in(self, tail, values[:(sz)n]);
	// RELEASE: see try_push; one store publishes the whole batch.
	self.tail.store(tail + n, RELEASE);
	return (sz)n;
}

<*
 Consumer only. Take the oldest element.

 @require self.is_initialized() : "SpscRing not initialized"
 @return? thread::CHANNEL_EMPTY : "Nothing is queued."
*>
fn Type? SpscRing.try_pop(&self)
{
	// RELAXED: `head` is only written by this (the consumer) thread.
	ulong head = self.head.load(RELAXED);
	if (head == self.cached_tail)
	{
		// ACQUIRE pairs with the producer's RELEASE store of `tail`: the slot contents
		// are visible once we see the index that covers them.
		self.cached_tail = self.tail.load(ACQUIRE);
		if (head == self.cached_tail) return thread::CHANNEL_EMPTY~;
	}
	Type value = self.buffer[head & self.mask];
	// RELEASE pairs with the producer's ACQUIRE load of `head`: our read of the slot
	// happens-before the producer reuses it.
	self.head.store(head + 1, RELEASE);
	return value;
}

<*
 Consumer only. Move up to `target.len` oldest elements into `target`, releasing the
 slots with a single index store.

 @param [out] target : "Destination buffer"
 @require self.is_initialized() : "SpscRing not initialized"
 @return "The filled prefix of `target` (empty if nothing was queued)."
*>
fn Type[] SpscRing.pop_into(&self, Type[] target)
{
	ulong head = self.head.load(RELAXED);
	ulong avail = self.cached_tail - head;
	if (avail < (ulong)target.len)
	{
		// ACQUIRE: see try_pop.
		self.cached_tail = self.tail.load(ACQUIRE);
		avail = self.cached_tail - head;
	}
	ulong n = min(avail, (ulong)target.len);
	if (n == 0) return target[:0];
	copy_out(self, head, target[:(sz)n]);
	// RELEASE: see try_pop.
	self.head.store(head + n, RELEASE);
	return target[:(sz)n];
}

<*
 Approximate element count: exact when neither side is active, otherwise some value
 the queue held during the call. Either thread (or a third) may call it.

 @require self.is_initialized() : "SpscRing not initialized"
*>
fn sz SpscRing.len_approx(&self)
{
	// Load head before tail: head(t0) <= tail(t0) <= tail(t1), so the difference never
	// goes negative. ACQUIRE keeps the two loads in program order.
	ulong head = self.head.load(ACQUIRE);
	ulong tail = self.tail.load(ACQUIRE);
	ulong len = tail - head;
	return len > self.mask ? self.capacity() : (sz)len;
}

fn void copy_in(SpscRing* self, ulong index, Type[] values) @private @inline
{
	sz cap = self.capacity();
	sz start = (sz)(index & self.mask);
	sz first = min(values.len, cap - start);
	mem::copy(&self.buffer[start], values.ptr, first * (sz)Type::size);
	if (first < values.len) mem::copy(self.buffer, &values[first], (values.len - first) * (sz)Type::size);
}

fn void copy_out(SpscRing* self, ulong index, Type[] target) @private @inline
{
	sz cap = self.capacity();
	sz start = (sz)(index & self.mask);
	sz first = min(target.len, cap - start);
	mem::copy(target.ptr, &self.buffer[start], first * (sz)Type::size);
	if (first < target.len) mem::copy(&target[first], self.buffer, (target.len - first) * (sz)Type::size);
}
