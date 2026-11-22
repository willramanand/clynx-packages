// Checked 64-bit handles over one fixed-capacity slot table (stdx R1 equivalent, own: no stdx, M0-OC8).
// Layout: index 24 (bits 0-23) | generation 24 (bits 24-47) | type tag 16 (bits 48-63). Generation starts at 1, so 0
// is never a live handle; a slot whose generation would wrap retires (never reissued). The table never reallocates:
// slot pointers stay valid for the table's lifetime. Not locked: callers serialize alloc / release (instance mutex).
module rhift::core::handle;
import rhift::pal;

const uint INDEX_BITS = 24;
const ulong INDEX_MASK = 0xFF_FFFF;
const uint GEN_MAX = 0xFF_FFFF;
const uint MAX_CAPACITY = 1 << 20;
const uint NO_SLOT = 0xFFFF_FFFF;

enum Check : char
{
	OK,
	NULL_HANDLE,
	WRONG_TYPE,
	STALE,
}

struct Slot
{
	uint generation;
	ushort type;   // 0 = free / retired
	ushort state;  // per type
	uint owner;    // owning slot index (device) or NO_SLOT
	uint next_free;
	ulong thread;  // per type (command pool / list: pal::thread_token of the recording thread; device: in-call count + DEVICE_DYING, H.1 A2)
	ulong data;    // per type (buffer byte size, device frames in flight)
}

struct Table
{
	Slot* slots;
	uint capacity;
	uint high_water;  // slots [high_water, capacity) never used yet
	uint free_head;   // released slots, NO_SLOT-terminated
	uint live;
	ulong epoch;      // releases so far, quiet ones excepted (M2 2.4c submit destroy-epoch)
}

fn ulong make(ushort type, uint generation, uint index) @inline
	=> (ulong)type << 48 | (ulong)generation << INDEX_BITS | (ulong)index;

fn uint index_of(ulong h) @inline => (uint)(h & INDEX_MASK);

<*
 Allocate `capacity` slots (1..MAX_CAPACITY) through `a`. False on a bad capacity or no memory.
*>
fn bool Table.init(&self, pal::Allocator* a, uint capacity)
{
	*self = {};
	if (!capacity || capacity > MAX_CAPACITY) return false;
	void* p = pal::mem_alloc(a, (usz)capacity * Slot::size, Slot::alignment) ?? null;
	if (!p) return false;
	self.slots = p;
	self.capacity = capacity;
	self.free_head = NO_SLOT;
	return true;
}

fn void Table.free(&self, pal::Allocator* a)
{
	pal::mem_free(a, self.slots);
	*self = {};
}

<*
 New live slot of `type` (nonzero) owned by `owner`; returns its handle, or 0 when the table is full.
*>
fn ulong Table.alloc(&self, ushort type, uint owner)
{
	uint index;
	if (self.free_head != NO_SLOT)
	{
		index = self.free_head;
		self.free_head = self.slots[index].next_free;
	}
	else
	{
		if (self.high_water >= self.capacity) return 0;
		index = self.high_water++;
		self.slots[index] = { .generation = 1 };
	}
	Slot* s = &self.slots[index];
	s.type = type;
	s.state = 0;
	s.owner = owner;
	s.next_free = NO_SLOT;
	s.thread = 0;
	s.data = 0;
	self.live++;
	return make(type, s.generation, index);
}

<*
 Validate `h` as a live handle of `type`; on OK `*out` = its slot. Never touches memory outside the table.
*>
fn Check Table.lookup(&self, ulong h, ushort type, Slot** out)
{
	*out = null;
	if (!h) return NULL_HANDLE;
	if ((ushort)(h >> 48) != type) return WRONG_TYPE;
	uint index = index_of(h);
	if (index >= self.high_water) return STALE;
	Slot* s = &self.slots[index];
	if (s.type != type || s.generation != (uint)((h >> INDEX_BITS) & INDEX_MASK)) return STALE;
	*out = s;
	return OK;
}

<*
 Release the live slot at `index`: every handle to it goes stale. A slot at GEN_MAX retires instead of recycling.
 `quiet`: no epoch bump (only for handles no other object or list can reference: command lists).
*>
fn void Table.release(&self, uint index, bool quiet = false)
{
	Slot* s = &self.slots[index];
	if (!quiet) self.epoch++;
	s.type = 0;
	self.live--;
	if (s.generation >= GEN_MAX) return;
	s.generation++;
	s.next_free = self.free_head;
	self.free_head = index;
}
