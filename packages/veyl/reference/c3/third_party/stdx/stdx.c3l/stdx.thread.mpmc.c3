<*
 Bounded multi-producer / multi-consumer ring (Dmitry Vyukov's bounded MPMC queue:
 per-cell sequence numbers, CAS on the enqueue / dequeue position).

 Any number of threads may push and pop concurrently. No locks, no allocation after
 init, no syscalls. Not strictly lock-free: a producer preempted between claiming a
 cell and publishing it makes consumers report CHANNEL_EMPTY for that cell until it
 resumes (and likewise for consumers vs producers). `Type` is copied by value; the
 ring never drops elements (drain before `free` if they own resources).

 Original algorithm: Dmitry Vyukov, "Bounded MPMC queue" (1024cores.net), BSD-2 style
 license; this is an independent C3 implementation of the published algorithm.

 @require Type::size > 0 : "Type must have a size"
*>
module stdx::thread::mpmc <Type>;
import std::atomic, std::thread, stdx::thread::sync;

<*
 One slot. `sequence` encodes the cell state relative to a position `pos` mapping to it:
 sequence == pos       → empty, ready for the producer that claims `pos`
 sequence == pos + 1   → full, ready for the consumer that claims `pos`
 sequence == pos + cap → emptied, ready for the producer of the next lap
*>
struct MpmcCell @private
{
	Atomic{ulong} sequence;
	Type value;
}

<*
 Producer and consumer positions sit on separate cache lines (char[64] padding
 instead of @align(64), so any allocation works).
*>
struct MpmcRing
{
	Allocator allocator;
	MpmcCell* cells;
	ulong mask;
	char[64] pad0;
	Atomic{ulong} enqueue_pos;
	char[64] pad1;
	Atomic{ulong} dequeue_pos;
	char[64] pad2;
}

<*
 Allocate the cells. `capacity` is rounded up to a power of two (minimum 2: the
 sequence scheme cannot tell full from empty with a single cell).

 @param [&inout] allocator : "Allocator for the cells; must outlive the ring"
 @param capacity : "Minimum number of elements the ring can hold"
 @require capacity > 0 && capacity <= 1 << 30 : "capacity must be in 1..2^30"
 @require !self.is_initialized() : "MpmcRing already initialized"
 @return "self, for chaining"
*>
fn MpmcRing* MpmcRing.init(&self, Allocator allocator, sz capacity)
{
	sz size = 2;
	while (size < capacity) size <<= 1;
	*self = { .allocator = allocator, .mask = (ulong)size - 1 };
	MpmcCell[] cells = alloc::alloc_array(allocator, MpmcCell, size);
	foreach (i, &cell : cells) cell.sequence.store((ulong)i, RELAXED);
	self.cells = cells.ptr;
	// The ring is handed to other threads by whatever publishes `self` (thread start,
	// a mutex, a RELEASE store); that edge also publishes these initial sequences.
	return self;
}

<* @return "True between init() and free()." *>
fn bool MpmcRing.is_initialized(&self) @inline => self.cells != null;

<*
 Release the cells. No thread may be using the ring. Safe on a zero value.
 Elements still queued are discarded without any drop.
*>
fn void MpmcRing.free(&self)
{
	if (!self.cells) return;
	alloc::free(self.allocator, self.cells);
	*self = {};
}

<* @return "Number of slots (a power of two)." *>
fn sz MpmcRing.capacity(&self) @inline => (sz)self.mask + 1;

<*
 Copy `value` into the ring. Any thread.

 @require self.is_initialized() : "MpmcRing not initialized"
 @return? thread::CHANNEL_BLOCKED : "The ring is full; nothing was written."
*>
fn void? MpmcRing.try_push(&self, Type value)
{
	// RELAXED: the position is only a hint for which cell to try; the cell's sequence
	// (ACQUIRE below) carries the synchronization.
	ulong pos = self.enqueue_pos.load(RELAXED);
	while (true)
	{
		MpmcCell* cell = &self.cells[pos & self.mask];
		// ACQUIRE pairs with the consumer's RELEASE store of `pos + cap` in try_pop: its
		// read of the previous lap's value happens-before our overwrite.
		ulong seq = cell.sequence.load(ACQUIRE);
		long diff = (long)(seq - pos);
		if (diff == 0)
		{
			// RELAXED CAS: claiming the position only needs atomicity; no data is
			// published through enqueue_pos. On failure `pos` receives the new value.
			if (self.enqueue_pos.compare_exchange(&pos, pos + 1, RELAXED, RELAXED))
			{
				cell.value = value;
				// RELEASE pairs with the consumer's ACQUIRE sequence load: the value write
				// is visible before the cell reads as full.
				cell.sequence.store(pos + 1, RELEASE);
				return;
			}
			sync::cpu_relax();
		}
		else if (diff < 0)
		{
			// The cell still holds last lap's element: the ring is full at `pos`.
			return thread::CHANNEL_BLOCKED~;
		}
		else
		{
			// Another producer took `pos`; move on to the current position.
			pos = self.enqueue_pos.load(RELAXED);
		}
	}
}

<*
 Take the oldest available element. Any thread.

 @require self.is_initialized() : "MpmcRing not initialized"
 @return? thread::CHANNEL_EMPTY : "Nothing is ready to pop."
*>
fn Type? MpmcRing.try_pop(&self)
{
	ulong pos = self.dequeue_pos.load(RELAXED);
	while (true)
	{
		MpmcCell* cell = &self.cells[pos & self.mask];
		// ACQUIRE pairs with the producer's RELEASE store of `pos + 1` in try_push: the
		// value is visible once the cell reads as full.
		ulong seq = cell.sequence.load(ACQUIRE);
		long diff = (long)(seq - (pos + 1));
		if (diff == 0)
		{
			// RELAXED CAS: see try_push.
			if (self.dequeue_pos.compare_exchange(&pos, pos + 1, RELAXED, RELAXED))
			{
				Type value = cell.value;
				// RELEASE pairs with the next-lap producer's ACQUIRE sequence load: our
				// read of the value happens-before it is overwritten.
				cell.sequence.store(pos + self.mask + 1, RELEASE);
				return value;
			}
			sync::cpu_relax();
		}
		else if (diff < 0)
		{
			// The producer for `pos` has not published yet: empty at `pos`.
			return thread::CHANNEL_EMPTY~;
		}
		else
		{
			pos = self.dequeue_pos.load(RELAXED);
		}
	}
}

<*
 Approximate element count (claimed positions, including cells still being written or
 read). Exact when no thread is pushing or popping.

 @require self.is_initialized() : "MpmcRing not initialized"
*>
fn sz MpmcRing.len_approx(&self)
{
	// Dequeue first: dequeue(t0) <= enqueue(t0) <= enqueue(t1); clamp the other side.
	ulong head = self.dequeue_pos.load(ACQUIRE);
	ulong tail = self.enqueue_pos.load(ACQUIRE);
	if (tail <= head) return 0;
	ulong len = tail - head;
	return len > self.mask ? self.capacity() : (sz)len;
}
