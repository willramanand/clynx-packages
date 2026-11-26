<*
 GuardedAllocator: debug allocator that wraps any std `Allocator` and catches heap misuse.

 Per block (raw backing memory, manually aligned so any backing allocator works):

   [pad 0xFD][BlockHeader][front redzone 0xFD][user bytes 0xCD][back redzone 0xFD .. end of raw block]

 - acquire: user bytes filled 0xCD (unless zeroed); every byte around them filled 0xFD.
 - release: unknown pointer -> FOREIGN_POINTER, released block -> DOUBLE_FREE, damaged guard bytes ->
   UNDERFLOW / OVERFLOW / HEADER_CORRUPT. A clean block is filled 0xDD and parked in a FIFO quarantine
   bounded by `quarantine_limit` bytes; the oldest blocks are evicted to the backing allocator after
   their 0xDD fill and guard bytes are re-checked (WRITE_AFTER_FREE).
   DOUBLE_FREE / WRITE_AFTER_FREE are caught only while the block sits in quarantine. Once evicted,
   its address can be handed out again: a stale free of that address then releases (or reports on)
   whichever block lives there now.
 - resize: validates the old block, acquires a new one, copies, releases the old one through the same checks.
 - `check_all()` scans every live and quarantined block now; `report()` lists live blocks as LEAK
   (oldest first); `free()` drains the quarantine (checked) and reports leaks.

 Bookkeeping lives out of band, in memory from a separate `metadata` allocator: no record, lookup
 table or quarantine entry sits in the backing allocator next to user blocks, so an overflow past a
 redzone damages other blocks (and is reported on them), never the guard's own state. The default
 metadata allocator gives each bookkeeping array its own virtual-memory reservation with an
 inaccessible page on each side (Windows / POSIX; libc heap elsewhere). Passing the backing allocator
 as `metadata` works but loses that isolation: a stray write can then reach the bookkeeping, which is
 still bounds-checked and sealed (no crash, no wild write by the guard) but can give a false
 FOREIGN_POINTER or HEADER_CORRUPT, and a damaged quarantine ring can leave a released block
 unqueued: it is then checked and evicted only by `check_all`, `flush_quarantine` and `free`, not by
 the quarantine byte bound.

 Bookkeeping is flat arrays indexed by 32-bit slot numbers (no pointers between records): records,
 an open-addressing table from user address to slot, a quarantine ring and a free-slot stack. Every
 index is range-checked before use. Every record carries a seal (a hash of its fields and slot
 number) that is checked before any field is trusted: a broken seal poisons the record (reported as
 HEADER_CORRUPT once, never dereferenced, never returned to the backing allocator, its slot never
 reused). Ownership lookups go through the table, so a foreign pointer is never dereferenced. A block
 that failed a check is never touched again: it is retired (kept, never returned to the backing allocator).

 Reporter: without a hook, an event is printed to stderr and corruption events panic (LEAK only
 prints; the lock is released before the panic). `set_hook(fn void(GuardEvent*))` routes events to
 the hook instead and the allocator keeps going. The hook runs with the allocator lock held and with
 `mem` switched to the backing allocator: it may allocate through `mem`, but must not call this
 GuardedAllocator directly (deadlock). The `GuardEvent*` is valid only during the hook call: copy it.
 A replaced panic handler that long-jumps out of the default reporter leaves the thread's `mem`
 scoped to the backing allocator (the lock is already released); restore it yourself.

 Every check is a plain `if`: detection works in `--safe=no -O3`. Thread-safe (std Mutex).
 Opt-in: nothing changes unless a GuardedAllocator is installed (e.g. `mem::@scoped(&guard)`).
 Debugging aid only; it does not make a program memory safe. Known misses: a write that skips past
 the redzones into the middle of another block's user bytes (caught only if it lands in that
 block's guard bytes or while it is quarantined), a write after quarantine eviction, and a wild
 write that hits the bookkeeping with a still-valid seal (needs a forged 64-bit hash).
*>
module stdx::mem::guarded;
import std::thread, std::io, std::math, std::sort, libc;
import std::core::mem::vm, std::core::mem::allocators;

excuse
{
	<* resize got a pointer that failed validation (foreign, released or corrupted); it was reported. *>
	BAD_POINTER,
}

<* Default bytes of 0xFD on each side of the user bytes. *>
const sz DEFAULT_REDZONE = 16;
<* Largest redzone `init` accepts (larger values are clamped). *>
const sz MAX_REDZONE = 64 * 1024;
<* Default byte bound of the FIFO quarantine. *>
const sz DEFAULT_QUARANTINE_BYTES = 4 * 1024 * 1024;

const char REDZONE_BYTE = 0xFD;
const char ALLOC_BYTE = 0xCD;
const char FREED_BYTE = 0xDD;

<* Minimum alignment of user pointers (and of the in-band header). *>
const sz BASE_ALIGN = 16;
const ulong LIVE_MAGIC = 0x5354_4458_4C49_5645; // "STDXLIVE"
const ulong FREED_MAGIC = 0x5354_4458_4652_4545; // "STDXFREE"
const ulong SEAL_MAGIC @private = 0x5354_4458_5345_414C; // "STDXSEAL"

<*
 In-band header just before the front redzone. A copy of the out-of-band record: a mismatch means
 something wrote across the front redzone into the header.
*>
struct BlockHeader
{
	ulong magic; // LIVE_MAGIC / FREED_MAGIC xor the user address
	ulong id;
	sz size;
	sz alignment;
}

const sz HEADER_SPACE @private = (BlockHeader::size + BASE_ALIGN - 1) / BASE_ALIGN * BASE_ALIGN;

enum GuardEventKind : char
{
	<* Back redzone (bytes after the block) changed while the block was live. *>
	OVERFLOW,
	<* Front redzone or padding (bytes before the block) changed while the block was live. *>
	UNDERFLOW,
	<* In-band header changed (a write crossed the whole front redzone), or the out-of-band record
	   failed its seal (then `id` is 0 and `ptr` is the pointer being looked up, or null in a scan). *>
	HEADER_CORRUPT,
	<* release / resize of a block that was already released. *>
	DOUBLE_FREE,
	<* release / resize of a pointer this allocator does not own. *>
	FOREIGN_POINTER,
	<* A released block (fill or guard bytes) changed while in quarantine. *>
	WRITE_AFTER_FREE,
	<* Block still live at report() / free(). *>
	LEAK,
}

struct GuardEvent
{
	GuardEventKind kind;
	GuardedAllocator* allocator;
	<* Operation that found it: "release" / "resize" (checking that call's pointer); "acquire"
	   (HEADER_CORRUPT only: a damaged free-slot record met while taking a slot); "evict" (quarantine
	   eviction, also during flush_quarantine() and the drain in free()); "check_all"; "report" (LEAK
	   and seal checks, also when free() reports leaks); "free" (a leaked block that failed its check
	   under free(release_leaks = true)). *>
	String operation;
	<* User pointer as given / handed out. *>
	void* ptr;
	<* 0 when the pointer is foreign. *>
	ulong id;
	sz size;
	sz alignment;
	<* First damaged byte relative to `ptr` (negative = before it); 0 when not applicable. *>
	sz offset;
	char expected;
	char found;
}

<* Event sink. `event` points at a temporary: valid only during the call. Runs under the allocator lock. *>
alias GuardHook = fn void(GuardEvent* event);

struct GuardStats
{
	sz live_count;
	sz live_bytes;
	sz quarantine_count;
	<* Backing bytes held by the quarantine (user bytes + header + redzones + padding). *>
	sz quarantine_bytes;
	<* Blocks that failed a check (or whose record failed its seal while it may have held a block)
	   and are kept forever (never returned to the backing allocator). *>
	sz retired_count;
	ulong total_allocations;
	ulong event_count;
}

enum BlockState : char @private
{
	FREE, // slot unused (on the free-slot stack)
	LIVE,
	QUARANTINED,
	CORRUPT_LIVE, // reported by check_all while live; retired on release
	RETIRED,
	POISONED, // record failed its seal while it may have held a block: fields wiped, slot never reused
	DEAD, // free slot whose record failed its seal: no block, slot never reused
}

<* Out-of-band record of one block. `seal` covers every other field and the slot number. *>
struct Record @private
{
	char* raw;
	char* user;
	sz total;
	sz size;
	sz alignment;
	ulong id;
	ulong seal;
	BlockState state;
}

<* Lookup-table entry: user address -> record slot. key 0 = empty. *>
struct TableEntry @private
{
	uptr key;
	uint slot;
	uint unused;
}

const uint NO_SLOT @private = uint::max;
const uint FIRST_RECORDS @private = 64;
const uint MAX_RECORDS @private = 1u << 30;

struct GuardedAllocator (Allocator)
{
	Allocator backing;
	<* Bookkeeping allocator (records, table, ring, free stack). *>
	Allocator metadata;
	GuardHook hook;
	<* Free for the hook's use (reach it through `event.allocator.user_data`). *>
	void* user_data;
	sz redzone;
	sz quarantine_limit;
	Mutex mutex;
	// Records [0, record_len) are in use or on the free stack; record_cap is a power of two.
	Record* records;
	uint record_len;
	uint record_cap;
	// Free-slot stack, capacity record_cap.
	uint* free_slots;
	uint free_len;
	// Quarantine FIFO of slots, capacity record_cap. Entries may be stale (retired / poisoned since).
	uint* ring;
	uint ring_head;
	uint ring_len;
	// Open-addressing table (linear probing), capacity a power of two, load <= 1/2.
	TableEntry* table;
	uint table_len;
	uint table_cap;
	uint table_shift;
	sz live_count;
	sz live_bytes;
	sz quarantine_count;
	sz quarantine_bytes;
	sz retired_count;
	ulong next_id;
	ulong event_count;
	bool initialized;
}

<*
 @param [&inout] backing : "Allocator for user blocks"
 @param redzone : "Guard bytes on each side, rounded up to a multiple of 16 (1..MAX_REDZONE)"
 @param quarantine_bytes : "Byte bound of the released-block quarantine; 0 = evict (and check) at once"
 @param metadata : "Allocator for bookkeeping; null = private guard-paged allocator. Passing `backing` loses isolation."
 @require !self.initialized : "GuardedAllocator was already initialized"
*>
fn void GuardedAllocator.init(&self, Allocator backing, sz redzone = DEFAULT_REDZONE,
	sz quarantine_bytes = DEFAULT_QUARANTINE_BYTES, Allocator metadata = null)
{
	if (redzone < 1) redzone = 1;
	if (redzone > MAX_REDZONE) redzone = MAX_REDZONE;
	if (quarantine_bytes < 0) quarantine_bytes = 0;
	if (!metadata) metadata = default_metadata();
	*self = { .backing = backing, .metadata = metadata, .redzone = (redzone + BASE_ALIGN - 1) / BASE_ALIGN * BASE_ALIGN,
		.quarantine_limit = quarantine_bytes, .next_id = 1, .initialized = true };
	self.mutex.init()!!;
}

fn bool GuardedAllocator.is_initialized(&self) @inline => self.initialized;

<* Route events to `hook` (null restores the default print + panic reporter). *>
fn void GuardedAllocator.set_hook(&self, GuardHook hook)
{
	self.mutex.lock();
	defer self.mutex.unlock();
	self.hook = hook;
}

<*
 Drain the quarantine (each block re-checked), report leaks, release bookkeeping.
 Leaked live blocks are returned to the backing allocator only if `release_leaks` (after a check);
 retired (corrupted) blocks never are.

 @return "number of leaked blocks reported"
*>
fn sz GuardedAllocator.free(&self, bool release_leaks = false)
{
	if (!self.initialized) return 0;
	sz leaks;
	{
		self.mutex.lock();
		defer self.mutex.unlock();
		drain_quarantine(self);
		leaks = report_locked(self);
		for (uint i = 0; release_leaks && i < self.record_len; i++)
		{
			Record* r = sealed(self, i);
			if (!r || r.state != LIVE) continue;
			GuardEvent problem;
			if (verify(self, r, "free", &problem))
			{
				self.backing.release(r.raw, false);
			}
			else
			{
				emit(self, problem);
			}
		}
		release_meta(self, self.records);
		release_meta(self, self.free_slots);
		release_meta(self, self.ring);
		release_meta(self, self.table);
	}
	self.mutex.destroy();
	*self = {};
	return leaks;
}

fn GuardStats GuardedAllocator.stats(&self)
{
	self.mutex.lock();
	defer self.mutex.unlock();
	return {
		.live_count = self.live_count,
		.live_bytes = self.live_bytes,
		.quarantine_count = self.quarantine_count,
		.quarantine_bytes = self.quarantine_bytes,
		.retired_count = self.retired_count,
		.total_allocations = self.next_id - 1,
		.event_count = self.event_count,
	};
}

<*
 Check every live block's guard bytes, every quarantined block's fill and every record's seal now.
 Damaged live blocks are reported once (released later without a second report);
 damaged quarantined blocks are retired.

 @return "number of new problems found"
*>
fn sz GuardedAllocator.check_all(&self)
{
	self.mutex.lock();
	defer self.mutex.unlock();
	sz problems;
	for (uint i = 0; i < self.record_len; i++)
	{
		Record* r = checked(self, i, "check_all", null);
		if (!r)
		{
			problems++;
			continue;
		}
		GuardEvent problem;
		switch (r.state)
		{
			case LIVE:
				if (verify(self, r, "check_all", &problem)) continue;
				r.state = CORRUPT_LIVE;
				reseal(self, i);
			case QUARANTINED:
				if (verify(self, r, "check_all", &problem)) continue;
				retire(self, i);
			default:
				continue;
		}
		problems++;
		emit(self, problem);
	}
	return problems;
}

<*
 Emit one LEAK event per live block, oldest first. Records whose seal broke are reported first as
 HEADER_CORRUPT (which panics under the default reporter) and are not counted.
 @return "number of live blocks"
*>
fn sz GuardedAllocator.report(&self)
{
	self.mutex.lock();
	defer self.mutex.unlock();
	return report_locked(self);
}

<* Evict (and check) every quarantined block now. *>
fn void GuardedAllocator.flush_quarantine(&self)
{
	self.mutex.lock();
	defer self.mutex.unlock();
	drain_quarantine(self);
}

fn void*? GuardedAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment = 0) @dynamic
{
	sz align = effective_alignment(alignment)!;
	sz total = block_total(self, size, align)!;
	self.mutex.lock();
	defer self.mutex.unlock();
	return acquire_locked(self, size, init_type, align, total);
}

fn void*? GuardedAllocator.resize(&self, void* ptr, sz new_size, sz alignment = 0) @dynamic
{
	if (!ptr) return self.acquire(new_size, NO_ZERO, alignment);
	sz align = effective_alignment(alignment)!;
	sz total = block_total(self, new_size, align)!;
	self.mutex.lock();
	defer self.mutex.unlock();
	uint old = owned_live(self, ptr, "resize");
	if (old == NO_SLOT) return BAD_POINTER~;
	char* p = acquire_locked(self, new_size, NO_ZERO, align, total)!;
	// acquire_locked may have moved the record array: index again.
	Record* r = &self.records[old];
	mem::copy(p, r.user, r.size < new_size ? r.size : new_size);
	release_record(self, old);
	return p;
}

fn void GuardedAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
	if (!ptr) return;
	self.mutex.lock();
	defer self.mutex.unlock();
	uint slot = owned_live(self, ptr, "release");
	if (slot != NO_SLOT) release_record(self, slot);
}

// ---- internals (all called with the lock held) ----

fn sz? effective_alignment(sz alignment) @private
{
	if (!alignment) alignment = mem::DEFAULT_MEM_ALIGNMENT;
	if (alignment < 0 || !math::is_power_of_2(alignment) || alignment >= mem::MAX_MEMORY_ALIGNMENT)
	{
		return mem::INVALID_ALLOC_SIZE~;
	}
	return alignment < BASE_ALIGN ? BASE_ALIGN : alignment;
}

<* Backing bytes for a block: worst-case alignment pad + header + 2 redzones + size. Never wraps. *>
fn sz? block_total(GuardedAllocator* self, sz size, sz align) @private
{
	if (size < 0) return mem::INVALID_ALLOC_SIZE~;
	sz fixed = (align - 1) + HEADER_SPACE + 2 * self.redzone;
	if (size > sz::max - fixed) return mem::INVALID_ALLOC_SIZE~;
	return size + fixed;
}

fn void*? acquire_locked(GuardedAllocator* self, sz size, AllocInitType init_type, sz align, sz total) @private
{
	// Reserve all bookkeeping first: nothing below can fail half-way.
	if (self.table_len >= self.table_cap / 2) grow_table(self)!;
	uint slot = take_slot(self)!;
	char* raw = self.backing.acquire(total, NO_ZERO, 0) ?? null;
	if (!raw)
	{
		free_slot(self, slot);
		return mem::OUT_OF_MEMORY~;
	}
	sz front = HEADER_SPACE + self.redzone;
	char* user = (char*)(((uptr)raw + (uptr)front + (uptr)align - 1) & ~((uptr)align - 1));
	BlockHeader* h = (BlockHeader*)(user - front);
	self.records[slot] = { .raw = raw, .user = user, .total = total, .size = size, .alignment = align,
		.id = self.next_id, .state = LIVE };
	reseal(self, slot);
	mem::set(raw, REDZONE_BYTE, (char*)h - raw);
	*h = { .magic = LIVE_MAGIC ^ (ulong)(uptr)user, .id = self.next_id, .size = size, .alignment = align };
	self.next_id++;
	mem::set(user - self.redzone, REDZONE_BYTE, self.redzone);
	if (init_type == ZERO)
	{
		mem::clear(user, size);
	}
	else
	{
		mem::set(user, ALLOC_BYTE, size);
	}
	mem::set(user + size, REDZONE_BYTE, (raw + total) - (user + size));
	table_insert(self, (uptr)user, slot);
	self.live_count++;
	self.live_bytes += size;
	return user;
}

<* Look up `ptr`; report it (and return NO_SLOT) unless it is a clean live block. *>
fn uint owned_live(GuardedAllocator* self, void* ptr, String op) @private
{
	uint slot = table_find(self, (uptr)ptr);
	if (slot == NO_SLOT)
	{
		emit(self, { .kind = FOREIGN_POINTER, .operation = op, .ptr = ptr });
		return NO_SLOT;
	}
	if (slot >= self.record_len)
	{
		// The table entry itself is damaged: nothing to poison.
		emit(self, { .kind = HEADER_CORRUPT, .operation = op, .ptr = ptr });
		return NO_SLOT;
	}
	Record* r = checked(self, slot, op, ptr);
	if (!r) return NO_SLOT;
	// Reported when its seal broke; never trusted again.
	if (r.state == POISONED) return NO_SLOT;
	if (r.user != ptr)
	{
		// The table names a slot holding another block or none (FREE / DEAD records have user = null):
		// the table entry is damaged. Leave that slot alone.
		emit(self, { .kind = HEADER_CORRUPT, .operation = op, .ptr = ptr });
		return NO_SLOT;
	}
	switch (r.state)
	{
		case QUARANTINED:
		case RETIRED:
			emit_for(self, r, DOUBLE_FREE, op, 0, 0, 0);
			return NO_SLOT;
		case CORRUPT_LIVE:
			// Already reported by check_all: retire without touching it.
			retire(self, slot);
			return NO_SLOT;
		case LIVE:
			GuardEvent problem;
			if (verify(self, r, op, &problem)) return slot;
			retire(self, slot);
			emit(self, problem);
			return NO_SLOT;
		default:
			return NO_SLOT;
	}
}

<* Poison a verified live block, quarantine it, evict over the byte bound. *>
fn void release_record(GuardedAllocator* self, uint slot) @private
{
	Record* r = &self.records[slot];
	mem::set(r.user, FREED_BYTE, r.size, $is_volatile: true);
	BlockHeader* h = header_of(r, self.redzone);
	h.magic = FREED_MAGIC ^ (ulong)(uptr)r.user;
	r.state = QUARANTINED;
	reseal(self, slot);
	self.live_count--;
	self.live_bytes -= r.size;
	self.quarantine_count++;
	self.quarantine_bytes += r.total;
	// Ring capacity = record capacity and a slot is queued at most once per lifetime: always room.
	if (self.ring_len < self.record_cap)
	{
		self.ring[(self.ring_head + self.ring_len) & (self.record_cap - 1)] = slot;
		self.ring_len++;
	}
	while (self.quarantine_bytes > self.quarantine_limit && self.ring_len) evict_oldest(self);
}

<* Check the oldest quarantined block, then return it to the backing allocator or retire it.
   Stale ring entries (retired or poisoned since they were queued) are skipped. *>
fn void evict_oldest(GuardedAllocator* self) @private
{
	while (self.ring_len)
	{
		uint slot = self.ring[self.ring_head];
		self.ring_head = (self.ring_head + 1) & (self.record_cap - 1);
		self.ring_len--;
		if (slot >= self.record_len) continue;
		Record* r = checked(self, slot, "evict", null);
		if (!r || r.state != QUARANTINED) continue;
		GuardEvent problem;
		if (!verify(self, r, "evict", &problem))
		{
			retire(self, slot);
			emit(self, problem);
			return;
		}
		table_remove(self, (uptr)r.user);
		self.backing.release(r.raw, false);
		self.quarantine_count--;
		self.quarantine_bytes -= r.total;
		free_slot(self, slot);
		return;
	}
}

<*
 Evict every quarantined block: the ring first, then any quarantined record the ring no longer
 names (only possible when shared metadata let a stray write damage the ring).
*>
fn void drain_quarantine(GuardedAllocator* self) @private
{
	while (self.ring_len) evict_oldest(self);
	for (uint i = 0; i < self.record_len && self.quarantine_count; i++)
	{
		Record* r = sealed(self, i);
		if (!r || r.state != QUARANTINED) continue;
		self.ring_head = 0;
		self.ring[0] = i;
		self.ring_len = 1;
		evict_oldest(self);
	}
}

struct LiveRef @private
{
	ulong id;
	uint slot;
}

fn int cmp_live(LiveRef* a, LiveRef* b) @private => a.id < b.id ? -1 : a.id > b.id ? 1 : 0;

fn sz report_locked(GuardedAllocator* self) @private
{
	// First pass checks every seal (poisoning before any LEAK goes out) and counts.
	sz leaks;
	for (uint i = 0; i < self.record_len; i++)
	{
		Record* r = checked(self, i, "report", null);
		if (r && (r.state == LIVE || r.state == CORRUPT_LIVE)) leaks++;
	}
	if (!leaks) return 0;
	LiveRef* refs = self.metadata.acquire(leaks * LiveRef::size, NO_ZERO, 0) ?? null;
	if (!refs)
	{
		// No room to sort: slot order.
		for (uint i = 0; i < self.record_len; i++)
		{
			Record* r = sealed(self, i);
			if (r && (r.state == LIVE || r.state == CORRUPT_LIVE)) emit_for(self, r, LEAK, "report", 0, 0, 0);
		}
		return leaks;
	}
	sz n;
	for (uint i = 0; i < self.record_len && n < leaks; i++)
	{
		Record* r = sealed(self, i);
		if (r && (r.state == LIVE || r.state == CORRUPT_LIVE)) refs[n++] = { r.id, i };
	}
	quicksort(refs[:n], &cmp_live);
	for (sz k = 0; k < n; k++) emit_for(self, &self.records[refs[k].slot], LEAK, "report", 0, 0, 0);
	self.metadata.release(refs, false);
	return leaks;
}

<*
 Verify header, padding, redzones (and the 0xDD fill when quarantined). Reports the first problem.
 Live blocks: UNDERFLOW / OVERFLOW / HEADER_CORRUPT. Quarantined blocks: WRITE_AFTER_FREE.
 Only call on a record whose seal holds.
*>
fn bool verify(GuardedAllocator* self, Record* r, String op, GuardEvent* out) @private
{
	bool freed = r.state == QUARANTINED;
	char* user = r.user;
	BlockHeader* h = header_of(r, self.redzone);
	char* front = user - self.redzone;
	char* end = r.raw + r.total;
	sz bad;

	bad = first_mismatch(front, self.redzone, REDZONE_BYTE);
	if (bad < self.redzone)
	{
		// Report the damaged byte nearest the block: an underflow walks downward.
		sz last = last_mismatch(front, self.redzone, REDZONE_BYTE);
		return problem(out, r, freed ? WRITE_AFTER_FREE : UNDERFLOW, op, (front + last) - user, REDZONE_BYTE, front[last]);
	}
	sz back_len = end - (user + r.size);
	bad = first_mismatch(user + r.size, back_len, REDZONE_BYTE);
	if (bad < back_len)
	{
		return problem(out, r, freed ? WRITE_AFTER_FREE : OVERFLOW, op, r.size + bad, REDZONE_BYTE, user[r.size + bad]);
	}
	ulong magic = (freed ? FREED_MAGIC : LIVE_MAGIC) ^ (ulong)(uptr)user;
	if (h.magic != magic || h.id != r.id || h.size != r.size || h.alignment != r.alignment)
	{
		return problem(out, r, freed ? WRITE_AFTER_FREE : HEADER_CORRUPT, op, (char*)h - user, 0, 0);
	}
	sz pad = (char*)h - r.raw;
	bad = first_mismatch(r.raw, pad, REDZONE_BYTE);
	if (bad < pad)
	{
		return problem(out, r, freed ? WRITE_AFTER_FREE : UNDERFLOW, op, (r.raw + bad) - user, REDZONE_BYTE, r.raw[bad]);
	}
	if (freed)
	{
		bad = first_mismatch(user, r.size, FREED_BYTE);
		if (bad < r.size)
		{
			return problem(out, r, WRITE_AFTER_FREE, op, bad, FREED_BYTE, user[bad]);
		}
	}
	return true;
}

<* Fill `out` with a problem found on `r`; always false (verify's result). *>
fn bool problem(GuardEvent* out, Record* r, GuardEventKind kind, String op, sz offset, char expected, char found) @private
{
	*out = { .kind = kind, .operation = op, .ptr = r.user, .id = r.id, .size = r.size, .alignment = r.alignment,
		.offset = offset, .expected = expected, .found = found };
	return false;
}

<* Keep a sealed live / quarantined block forever (never returned to the backing allocator). *>
fn void retire(GuardedAllocator* self, uint slot) @private
{
	Record* r = &self.records[slot];
	switch (r.state)
	{
		case LIVE:
		case CORRUPT_LIVE:
			self.live_count--;
			self.live_bytes -= r.size;
		case QUARANTINED:
			self.quarantine_count--;
			self.quarantine_bytes -= r.total;
		default:
			return;
	}
	r.state = RETIRED;
	reseal(self, slot);
	self.retired_count++;
}

fn void emit_for(GuardedAllocator* self, Record* r, GuardEventKind kind, String op, sz offset, char expected, char found) @private
{
	GuardEvent event;
	(void)problem(&event, r, kind, op, offset, expected, found);
	emit(self, event);
}

<*
 Deliver an event. Called with the lock held and the allocator state already consistent (bad
 blocks retired). Hook / printing / panic run with `mem` switched to the backing allocator, so
 anything they allocate (std's panic path, a logging hook) never re-enters this allocator even
 when it is installed via `mem::@scoped`. A corruption panic releases the lock first and never
 returns into the allocator.
*>
fn void emit(GuardedAllocator* self, GuardEvent event) @private
{
	event.allocator = self;
	self.event_count++;
	Allocator backing = self.backing;
	if (self.hook)
	{
		GuardHook hook = self.hook;
		mem::@scoped(backing) { hook(&event); };
		return;
	}
	mem::@scoped(backing) { print_event(&event); };
	if (event.kind == LEAK) return;
	self.mutex.unlock();
	mem::@scoped(backing)
	{
		builtin::panicf("stdx::mem::guarded: heap corruption (%s)", $$FILE, $$FUNC, $$LINE, event.kind);
	};
	// A replaced panic handler returned: the caller's state is no longer protected. Stop here.
	libc::abort();
}

<* Print one event to stderr (what the default reporter does before panicking). *>
fn void print_event(GuardEvent* e)
{
	switch (e.kind)
	{
		case FOREIGN_POINTER:
			io::eprintfn("guarded: %s in %s: %p is not owned by this allocator", e.kind, e.operation, e.ptr);
		case LEAK:
		case DOUBLE_FREE:
			io::eprintfn("guarded: %s in %s: block #%d ptr=%p size=%d align=%d", e.kind, e.operation, e.id, e.ptr,
				e.size, e.alignment);
		default:
			io::eprintfn("guarded: %s in %s: block #%d ptr=%p size=%d align=%d offset=%d expected=0x%02x found=0x%02x",
				e.kind, e.operation, e.id, e.ptr, e.size, e.alignment, e.offset, e.expected, e.found);
	}
}

fn BlockHeader* header_of(Record* r, sz redzone) @private @inline
{
	return (BlockHeader*)(r.user - redzone - HEADER_SPACE);
}

<* Index of the first byte != pattern, or `len`. Word-at-a-time over the aligned middle. *>
fn sz first_mismatch(char* p, sz len, char pattern) @private
{
	sz i = 0;
	while (i < len && ((uptr)(p + i) & 7)) { if (p[i] != pattern) return i; i++; }
	ulong word = (ulong)pattern * 0x0101_0101_0101_0101;
	for (; i + 8 <= len; i += 8)
	{
		if (*(ulong*)(p + i) != word) break;
	}
	for (; i < len; i++) if (p[i] != pattern) return i;
	return len;
}

<* Index of the last byte != pattern (call only after first_mismatch found one). *>
fn sz last_mismatch(char* p, sz len, char pattern) @private
{
	for (sz i = len - 1; i >= 0; i--) if (p[i] != pattern) return i;
	return 0;
}

// ---- records: sealed slots ----

fn ulong mix(ulong h, ulong v) @private @inline
{
	h = (h ^ v) * 0xFF51_AFD7_ED55_8CCD;
	return h ^ (h >> 32);
}

<* Hash of every record field but `seal`, bound to the slot number. *>
fn ulong seal_of(uint slot, Record* r) @private
{
	ulong h = SEAL_MAGIC ^ ((ulong)slot * 0x9E37_79B9_7F4A_7C15);
	h = mix(h, (ulong)(uptr)r.raw);
	h = mix(h, (ulong)(uptr)r.user);
	h = mix(h, (ulong)r.total);
	h = mix(h, (ulong)r.size);
	h = mix(h, (ulong)r.alignment);
	h = mix(h, r.id);
	h = mix(h, (ulong)r.state);
	return h;
}

fn void reseal(GuardedAllocator* self, uint slot) @private @inline
{
	Record* r = &self.records[slot];
	r.seal = seal_of(slot, r);
}

<* Record in `slot` if the slot is in range and its seal holds, else null (no report). *>
fn Record* sealed(GuardedAllocator* self, uint slot) @private
{
	if (slot >= self.record_len) return null;
	Record* r = &self.records[slot];
	return r.seal == seal_of(slot, r) ? r : null;
}

<* Record in `slot` (< record_len) if its seal holds; a broken seal is poisoned and reported once. *>
fn Record* checked(GuardedAllocator* self, uint slot, String op, void* ptr) @private
{
	Record* r = &self.records[slot];
	if (r.seal == seal_of(slot, r)) return r;
	poison(self, slot, !on_free_stack(self, slot), op, ptr);
	return null;
}

<*
 Wipe a record whose seal broke: nothing in it can be trusted, so what it held is never released or
 dereferenced and the slot is never reused. `held_block` = false for a slot known to be free (it
 then counts as no block at all). Reports HEADER_CORRUPT.
*>
fn void poison(GuardedAllocator* self, uint slot, bool held_block, String op, void* ptr) @private
{
	self.records[slot] = { .state = held_block ? POISONED : DEAD };
	reseal(self, slot);
	recount(self);
	emit(self, { .kind = HEADER_CORRUPT, .operation = op, .ptr = ptr });
}

<* Whether `slot` is on the free-slot stack (rare path: linear). *>
fn bool on_free_stack(GuardedAllocator* self, uint slot) @private
{
	for (uint i = 0; i < self.free_len; i++) if (self.free_slots[i] == slot) return true;
	return false;
}

<* Rebuild the counters from the sealed records (after a poisoning, whose size fields are lost). *>
fn void recount(GuardedAllocator* self) @private
{
	self.live_count = self.live_bytes = self.quarantine_count = self.quarantine_bytes = self.retired_count = 0;
	for (uint i = 0; i < self.record_len; i++)
	{
		Record* r = sealed(self, i);
		if (!r)
		{
			// Broken seal, not reported yet: may have held a block, never released either.
			if (!on_free_stack(self, i)) self.retired_count++;
			continue;
		}
		switch (r.state)
		{
			case LIVE:
			case CORRUPT_LIVE:
				self.live_count++;
				self.live_bytes += r.size;
			case QUARANTINED:
				self.quarantine_count++;
				self.quarantine_bytes += r.total;
			case RETIRED:
			case POISONED:
				self.retired_count++;
			case FREE:
			case DEAD:
				break;
		}
	}
}

<*
 A free slot (grows the arrays when none is left). Free-stack entries that are out of range or name
 a slot that is not FREE are dropped (that slot is left alone); a free slot whose seal broke is
 poisoned as DEAD (reported) and never reused.
*>
fn uint? take_slot(GuardedAllocator* self) @private
{
	while (self.free_len)
	{
		uint slot = self.free_slots[--self.free_len];
		if (slot >= self.record_len) continue;
		Record* r = &self.records[slot];
		if (r.seal != seal_of(slot, r))
		{
			poison(self, slot, false, "acquire", null);
			continue;
		}
		if (r.state == FREE) return slot;
	}
	if (self.record_len == self.record_cap) grow_records(self)!;
	return self.record_len++;
}

fn void free_slot(GuardedAllocator* self, uint slot) @private
{
	self.records[slot] = { .state = FREE };
	reseal(self, slot);
	if (self.free_len < self.record_cap) self.free_slots[self.free_len++] = slot;
}

<* Double the record, free-stack and ring arrays (all share record_cap). *>
fn void? grow_records(GuardedAllocator* self) @private
{
	if (self.record_cap >= MAX_RECORDS) return mem::OUT_OF_MEMORY~;
	uint cap = self.record_cap ? self.record_cap * 2 : FIRST_RECORDS;
	if ((sz)cap > sz::max / Record::size) return mem::OUT_OF_MEMORY~;
	Record* records = self.metadata.acquire((sz)cap * Record::size, NO_ZERO, 0)!;
	uint* free_slots = self.metadata.acquire((sz)cap * uint::size, NO_ZERO, 0) ?? null;
	uint* ring = self.metadata.acquire((sz)cap * uint::size, NO_ZERO, 0) ?? null;
	if (!free_slots || !ring)
	{
		release_meta(self, records);
		release_meta(self, free_slots);
		release_meta(self, ring);
		return mem::OUT_OF_MEMORY~;
	}
	// Seals bind the slot number, not the address: copies stay valid.
	if (self.record_len) mem::copy(records, self.records, (sz)self.record_len * Record::size);
	if (self.free_len) mem::copy(free_slots, self.free_slots, (sz)self.free_len * uint::size);
	for (uint i = 0; i < self.ring_len; i++)
	{
		ring[i] = self.ring[(self.ring_head + i) & (self.record_cap - 1)];
	}
	release_meta(self, self.records);
	release_meta(self, self.free_slots);
	release_meta(self, self.ring);
	self.records = records;
	self.free_slots = free_slots;
	self.ring = ring;
	self.ring_head = 0;
	self.record_cap = cap;
}

fn void release_meta(GuardedAllocator* self, void* ptr) @private
{
	if (ptr) self.metadata.release(ptr, false);
}

// ---- lookup table: user address -> slot (linear probing, backward-shift delete) ----

<* Fibonacci hashing: the top log2(capacity) bits of the product (`shift` = 64 - log2(capacity)). *>
fn uint home_of(uptr key, uint shift) @private @inline
{
	return (uint)(((ulong)key * 0x9E37_79B9_7F4A_7C15) >> shift);
}

<* Slot recorded for `key`, or NO_SLOT. Probing is bounded by the capacity. *>
fn uint table_find(GuardedAllocator* self, uptr key) @private
{
	if (!self.table_cap) return NO_SLOT;
	uint mask = self.table_cap - 1;
	uint i = home_of(key, self.table_shift);
	for (uint n = 0; n < self.table_cap; n++)
	{
		TableEntry* e = &self.table[i];
		if (!e.key) return NO_SLOT;
		// A damaged slot of NO_SLOT must not read as "not found": map it out of range instead.
		if (e.key == key) return e.slot == NO_SLOT ? NO_SLOT - 1 : e.slot;
		i = (i + 1) & mask;
	}
	return NO_SLOT;
}

<* Insert (or overwrite) `key`. Caller ensured load < 1/2. *>
fn void table_insert(GuardedAllocator* self, uptr key, uint slot) @private
{
	uint mask = self.table_cap - 1;
	uint i = home_of(key, self.table_shift);
	for (uint n = 0; n < self.table_cap; n++)
	{
		TableEntry* e = &self.table[i];
		if (!e.key)
		{
			*e = { .key = key, .slot = slot };
			self.table_len++;
			return;
		}
		if (e.key == key)
		{
			e.slot = slot;
			return;
		}
		i = (i + 1) & mask;
	}
}

fn void table_remove(GuardedAllocator* self, uptr key) @private
{
	if (!self.table_cap) return;
	uint mask = self.table_cap - 1;
	uint i = home_of(key, self.table_shift);
	uint n;
	for (n = 0; n < self.table_cap; n++)
	{
		if (!self.table[i].key) return;
		if (self.table[i].key == key) break;
		i = (i + 1) & mask;
	}
	if (n == self.table_cap) return;
	// Backward shift: pull later entries of the run into the hole when their home allows it.
	uint j = i;
	for (n = 0; n < self.table_cap; n++)
	{
		j = (j + 1) & mask;
		uptr k = self.table[j].key;
		if (!k) break;
		uint home = home_of(k, self.table_shift);
		if (((j - home) & mask) >= ((j - i) & mask))
		{
			self.table[i] = self.table[j];
			i = j;
		}
	}
	self.table[i] = {};
	self.table_len--;
}

fn void? grow_table(GuardedAllocator* self) @private
{
	if (self.table_cap >= MAX_RECORDS * 2) return mem::OUT_OF_MEMORY~;
	uint cap = self.table_cap ? self.table_cap * 2 : FIRST_RECORDS * 2;
	if ((sz)cap > sz::max / TableEntry::size) return mem::OUT_OF_MEMORY~;
	TableEntry* fresh = self.metadata.acquire((sz)cap * TableEntry::size, ZERO, 0)!;
	TableEntry* old = self.table;
	uint old_cap = self.table_cap;
	self.table = fresh;
	self.table_cap = cap;
	uint shift = 64;
	for (uint c = cap; c > 1; c >>= 1) shift--;
	self.table_shift = shift;
	self.table_len = 0;
	for (uint i = 0; i < old_cap; i++)
	{
		if (old[i].key) table_insert(self, old[i].key, old[i].slot);
	}
	release_meta(self, old);
}

// ---- default metadata allocator ----

macro Allocator default_metadata() @private
{
	$switch:
		$case env::WIN32 || env::POSIX:
			return &GUARD_PAGES;
		$case env::LIBC:
			return &allocators::LIBC_ALLOCATOR;
		$default:
			$error "stdx::mem::guarded needs Windows, POSIX or libc";
	$endswitch
}

<*
 Bookkeeping allocator (Windows / POSIX): every block is its own virtual-memory reservation, with an
 inaccessible page on each side, so no heap block sits next to it and a run-away write faults
 instead of corrupting it. For few, large, rarely reallocated blocks only (the guard's arrays). Stateless.
*>
typedef GuardPages (Allocator) @private @feat(WIN32 | POSIX) = uptr;
const GuardPages GUARD_PAGES @private @feat(WIN32 | POSIX) = {};

<* Bytes in front of the returned pointer, in the first committed page: the reservation size, checked. *>
const sz PAGE_PREFIX @private = 64;
const sz RESERVE_CHECK @private = (sz)0x5354_4458_5047_5345; // "STDXPGSE"

fn void*? GuardPages.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic @feat(WIN32 | POSIX)
{
	sz page = mem::os_pagesize();
	if (size < 0 || alignment > PAGE_PREFIX || size > sz::max / 2 - 4 * page) return mem::INVALID_ALLOC_SIZE~;
	sz body = (PAGE_PREFIX + size + page - 1) / page * page;
	sz reserve = body + 2 * page;
	char* base = vm::alloc(reserve, PROTECTED) ?? null;
	if (!base) return mem::OUT_OF_MEMORY~;
	if (catch vm::commit(base + page, body, READWRITE))
	{
		(void)vm::release(base, reserve);
		return mem::OUT_OF_MEMORY~;
	}
	// Fresh pages read as zero: ZERO needs no clear.
	sz* prefix = (sz*)(base + page);
	prefix[0] = reserve;
	prefix[1] = reserve ^ RESERVE_CHECK;
	return base + page + PAGE_PREFIX;
}

<* Reservation size stored in front of `ptr`, or 0 when the stored pair is damaged. *>
fn sz reserved_size(void* ptr) @private @feat(WIN32 | POSIX)
{
	sz* prefix = (sz*)((char*)ptr - PAGE_PREFIX);
	sz reserve = prefix[0];
	sz page = mem::os_pagesize();
	if ((prefix[1] ^ RESERVE_CHECK) != reserve || reserve < 3 * page || reserve % page) return 0;
	return reserve;
}

fn void*? GuardPages.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic @feat(WIN32 | POSIX)
{
	char* fresh = self.acquire(new_size, NO_ZERO, alignment)!;
	if (ptr)
	{
		// Usable bytes of the old block: committed body minus the prefix (>= its requested size).
		sz reserve = reserved_size(ptr);
		sz old = reserve ? reserve - 2 * mem::os_pagesize() - PAGE_PREFIX : 0;
		mem::copy(fresh, ptr, old < new_size ? old : new_size);
		self.release(ptr, false);
	}
	return fresh;
}

<* A damaged size prefix leaks the reservation rather than unmapping a neighbour. *>
fn void GuardPages.release(&self, void* ptr, bool aligned) @dynamic @feat(WIN32 | POSIX)
{
	if (!ptr) return;
	sz reserve = reserved_size(ptr);
	if (!reserve) return;
	(void)vm::release((char*)ptr - PAGE_PREFIX - mem::os_pagesize(), reserve);
}
