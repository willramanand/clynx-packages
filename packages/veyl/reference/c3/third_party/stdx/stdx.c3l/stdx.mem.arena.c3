<*
 Arena helpers on top of std allocators.

 - `arena::@scope(arena) { ... };` restores an arena's mark on every exit (normal, fault, return).
 - `FrameArena`: N rotating `DynamicArenaAllocator`s (default 2). `next_frame()` makes the next one
   current and resets it, so data from the previous frame stays readable for one more frame.
 - `ArenaRef{Type}`: pointer + frame epoch. `get()` asserts the frame it came from was not reset
   (safe builds only); `is_valid()` / `try_get()` check in all builds.

 Temp scratch inside a function: keep std `@pool` + `tmem`.
*>
module stdx::mem::arena;
import std::core::mem::allocators;

excuse
{
	<* The ArenaRef's frame arena was reset (or the FrameArena freed) since the ref was made. *>
	STALE_REF,
}

<*
 Run `@body`, then reset `arena` to the mark taken before it, on every exit path.
 Works with ArenaAllocator*, BackedArenaAllocator*, Vmem* and anything with `mark()` / `reset(mark)`.

 @require $defined(arena.reset(arena.mark())) : "need mark() and reset(mark)"
*>
macro void @scope(arena; @body)
{
	var mark = arena.mark();
	defer arena.reset(mark);
	@body();
}

<* Most rotating arenas a FrameArena holds. *>
const uint MAX_FRAMES = 4;

struct FrameArena
{
	DynamicArenaAllocator[MAX_FRAMES] arenas;
	<* Rotating arenas in use (1..MAX_FRAMES); 0 = not initialized. *>
	uint frames;
	<* Index of the current arena. *>
	uint current;
	<* Frames advanced since init. *>
	ulong frame_index;
	<* Bumped on every reset of an arena (next_frame) and by MAX_FRAMES on init / free. 64-bit: never wraps. *>
	ulong epoch;
}

<*
 @param [&inout] backing : "Allocator for arena pages"
 @param page_size : "Bytes per arena page; larger allocations get their own block"
 @param frames : "Rotating arenas: data stays valid for `frames - 1` calls to next_frame"
 @require !self.is_initialized() : "FrameArena was already initialized"
 @require frames >= 1 && frames <= MAX_FRAMES : "frames must be 1..MAX_FRAMES"
 @require page_size >= 1024 : "page_size must be at least 1024"
*>
fn void FrameArena.init(&self, Allocator backing, sz page_size = 64 * 1024, uint frames = 2)
{
	for (uint i = 0; i < frames; i++) self.arenas[i].init(backing, page_size);
	self.frames = frames;
	self.current = 0;
	self.frame_index = 0;
	// Never reuse an epoch an earlier init handed out.
	self.epoch += MAX_FRAMES;
}

fn bool FrameArena.is_initialized(&self) @inline => self.frames != 0;

<*
 Release every page. Refs from any frame become stale.
*>
fn void FrameArena.free(&self)
{
	for (uint i = 0; i < self.frames; i++) self.arenas[i].free();
	self.frames = 0;
	self.epoch += MAX_FRAMES;
}

<*
 @require self.is_initialized() : "FrameArena not initialized"
 @return "Allocator for this frame; its memory is reclaimed `frames` calls to next_frame from now"
*>
fn Allocator FrameArena.allocator(&self) @inline => &self.arenas[self.current];

<*
 @require self.is_initialized() : "FrameArena not initialized"
 @require self.frames >= 2 : "previous() needs at least 2 frames"
 @return "Allocator of the previous frame (still readable, reset on the next next_frame when frames == 2). Do not wrap its allocations with ref(): refs carry the current frame's epoch and would outlive the memory"
*>
fn Allocator FrameArena.previous(&self) @inline
{
	return &self.arenas[self.current ? self.current - 1 : self.frames - 1];
}

<*
 Rotate to the next arena and reset it. Pointers into the arena that becomes current are invalid.

 @require self.is_initialized() : "FrameArena not initialized"
*>
fn void FrameArena.next_frame(&self)
{
	uint next = self.current + 1;
	if (next == self.frames) next = 0;
	self.current = next;
	self.arenas[next].reset();
	self.frame_index++;
	self.epoch++;
}

<* @return "Frames advanced since init" *>
fn ulong FrameArena.frame(&self) @inline => self.frame_index;

<*
 Allocate one `$Type` in the current frame (zeroed, or set to `#init`) and wrap it in an ArenaRef.

 @require self.is_initialized() : "FrameArena not initialized"
*>
macro FrameArena.new(&self, $Type, #init = ...) @safemacro @nodiscard
{
	$if $Type::alignment > mem::DEFAULT_MEM_ALIGNMENT:
		$if $defined(#init):
			$Type* ptr = alloc::new_aligned(self.allocator(), $Type, #init)!!;
		$else
			$Type* ptr = alloc::new_aligned(self.allocator(), $Type)!!;
		$endif
	$else
		$if $defined(#init):
			$Type* ptr = alloc::new(self.allocator(), $Type, #init);
		$else
			$Type* ptr = alloc::new(self.allocator(), $Type);
		$endif
	$endif
	return (ArenaRef{$Type}) { .ptr = ptr, .arena = self, .epoch = self.epoch };
}

<*
 Wrap a pointer allocated from `allocator()` during the current frame (never from `previous()`).

 @require self.is_initialized() : "FrameArena not initialized"
*>
macro FrameArena.ref(&self, ptr)
{
	return (ArenaRef{$Typeof(*ptr)}) { .ptr = ptr, .arena = self, .epoch = self.epoch };
}

module stdx::mem::arena <Type>;

<*
 Pointer into a FrameArena frame plus the epoch it was made in. Plain data (copyable).
 Valid while its frame has not been reset: `frames - 1` calls to next_frame. The FrameArena
 struct itself must outlive the ref (only its arena memory may be recycled).
*>
struct ArenaRef
{
	Type* ptr;
	FrameArena* arena;
	ulong epoch;
}

<* @return "true while the frame this ref came from has not been reset (all builds)" *>
fn bool ArenaRef.is_valid(self) @inline
{
	return self.arena != null && self.arena.epoch - self.epoch < self.arena.frames;
}

<*
 Pointer, asserting in safe builds that the frame was not reset since the ref was made.
 With `--safe=no` this is a plain field read.
*>
fn Type* ArenaRef.get(self) @inline
{
	$if env::COMPILER_SAFE_MODE:
		assert(self.is_valid(), "ArenaRef used after its frame was reset");
	$endif
	return self.ptr;
}

<*
 Checked pointer (all builds).

 @return? STALE_REF
*>
fn Type*? ArenaRef.try_get(self) @inline
{
	if (!self.is_valid()) return STALE_REF~;
	return self.ptr;
}
