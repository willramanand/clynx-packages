<*
 Growable array that keeps its first `INLINE` elements inside the struct and spills to one heap
 block past that. No allocation until the `INLINE + 1`-th element. API names follow std `List`.

 Storage: the data pointer is `heap ?: &inline_items` per access (a branch, not a self-pointer,
 because C3 has no copy hooks). `cap` is valid in both states, so `push` has one capacity check.

 Copying the struct (C3 assignment is a bitwise copy; nothing runs):
 - while inline (`is_inline()`) the copy is fully independent;
 - after a spill the copy SHARES the heap block. Treat it as a read-only snapshot, valid only until
   the original reallocates, shrinks or is freed. Free exactly one of them, never both.
   Use `to_array` for an owned copy, and mutate through a pointer (`SmallVec*`, `foreach (&sv : ...)`).
 Easy traps that copy silently:
 - `foreach (sv : vectors) sv.push(x);` pushes into a copy (and may spill / leak a block);
 - `fn void f(Vec v) { v.push(x); }` by-value parameter: same;
 - `Vec b = a; b.push(x);` after a spill writes into `a`'s block behind `a`'s back, or reallocates
   it and leaves `a` dangling.

 Pointers and slices from `get_ref`, `array_view` and `foreach (&x : v)` are invalidated by
 any growth, `shrink`, `clear` or `free`; inline ones also by moving / copying the struct.
 `version` is bumped on every reallocation and every removal (`pop`, `remove_at`,
 `remove_unordered_at`, `clear`, `shrink`, `free`); `view()` checks it. Push within capacity and
 `set` do not bump: a view keeps the length it was made with, and those slots stay valid.

 A zero-value SmallVec is valid and lazily uses the temp allocator on first spill, like std `List`.
 Elements are stored by value; the vector never frees what they point to.
 Over-aligned `Type` (alignment > mem::DEFAULT_MEM_ALIGNMENT): free `to_array` results with
 `alloc::free_aligned`.

 @require INLINE > 0 : "INLINE must be positive"
*>
module stdx::collections::smallvec <Type, INLINE>;
import stdx::view;

const bool OVERALIGNED @private = Type::alignment > mem::DEFAULT_MEM_ALIGNMENT;
const sz MIN_HEAP @private = INLINE * 2 > 4 ? INLINE * 2 : 4;

struct SmallVec
{
	<* Allocator for the spill block; null = `tmem` on first spill. *>
	Allocator allocator;
	<* Spill block, null while inline. *>
	Type* heap;
	sz size;
	<* Elements that fit before the next growth: INLINE while inline, the heap block's capacity after
	   a spill, 0 only for the untouched zero value. Invariant: size <= cap. *>
	sz cap;
	<* Bumped on every reallocation and removal (pop, remove_at, remove_unordered_at, clear, shrink,
	   free); not on push within capacity or set. Stale-view detection. *>
	uint version;
	Type[INLINE] inline_items;
}

<*
 Initialize with an explicit allocator for the spill block. Call on a zero-value or freed vector;
 inline items are not zeroed.

 @param [&inout] allocator : "Allocator used once the vector outgrows INLINE"
 @require !self.heap : "SmallVec already owns a heap block; free it first"
 @return "self"
*>
fn SmallVec* SmallVec.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.size = 0;
	self.cap = INLINE;
	self.version++;
	return self;
}

<*
 Initialize with the temp allocator (same as the zero value, but explicit). Call on a zero-value
 or freed vector.

 @require !self.heap : "SmallVec already owns a heap block; free it first"
 @return "self"
*>
fn SmallVec* SmallVec.tinit(&self)
{
	return self.init(tmem) @inline;
}

<*
 @return "true once init / tinit ran or a zero-value vector spilled"
*>
fn bool SmallVec.is_initialized(&self) @inline => self.allocator != null;

<*
 Release the heap block (if any) and return to the empty inline state. Keeps the allocator.
*>
fn void SmallVec.free(&self)
{
	if (self.heap) smallvec_free_block(self.allocator, self.heap);
	self.heap = null;
	self.cap = INLINE;
	self.size = 0;
	self.version++;
}

<*
 Append one element.

 @param value : "Element to append (copied bitwise)"
*>
fn void SmallVec.push(&self, Type value) @inline
{
	sz n = self.size;
	if (n == self.cap) smallvec_grow(self, n + 1);
	smallvec_data(self)[n] = value;
	self.size = n + 1;
}

<*
 Remove and return the last element. Never reallocates.

 @return? NO_MORE_ELEMENT
*>
fn Type? SmallVec.pop(&self)
{
	if (!self.size) return NO_MORE_ELEMENT~;
	self.version++;
	return smallvec_data(self)[--self.size];
}

<*
 @require index >= 0 && index < self.size : "index out of range"
*>
fn Type SmallVec.get(&self, sz index) @operator([]) @inline
{
	return smallvec_data(self)[index];
}

<*
 @require index >= 0 && index < self.size : "index out of range"
 @return "Pointer valid until the next growth, shrink, clear, free or move of an inline vector"
*>
fn Type* SmallVec.get_ref(&self, sz index) @operator(&[]) @inline
{
	return &smallvec_data(self)[index];
}

<*
 @require index >= 0 && index < self.size : "index out of range"
*>
fn void SmallVec.set(&self, sz index, Type value) @operator([]=) @inline
{
	smallvec_data(self)[index] = value;
}

fn sz SmallVec.len(&self) @operator(len) @inline => self.size;

fn bool SmallVec.is_empty(&self) @inline => !self.size;

<* @return "true while elements live in the struct (no heap block)" *>
fn bool SmallVec.is_inline(&self) @inline => !self.heap;

<* @return "Elements that fit before the next reallocation" *>
fn sz SmallVec.capacity(&self) @inline => self.heap ? self.cap : INLINE;

<*
 @return "Slice over the elements; valid until the next growth, shrink, clear, free or move of an inline vector"
*>
fn Type[] SmallVec.array_view(&self) @inline
{
	return smallvec_data(self)[:self.size];
}

<*
 Invalidation-checked view of the elements (see `stdx::view`): stale after any reallocation or
 removal (`pop`, `remove_at`, `remove_unordered_at`, `clear`, `shrink`, `free`). Stays valid across
 push within capacity and `set` (length snapshotted). Not detected: moving / copying an inline vector
 (the view points into the struct).

 @return "View over the current elements"
*>
fn View{Type} SmallVec.view(&self) @inline => view::wrap{Type}(self.array_view(), &self.version);

<*
 Visit every element by value in order. Do not push, remove, clear, shrink or free inside the body
 (asserted in safe builds; undefined with --safe=no).
*>
macro void SmallVec.@each(&self; @body(index, value))
{
	Type[] __items = self.array_view();
	$if env::COMPILER_SAFE_MODE:
		uint __version = self.version;
	$endif
	foreach (__i, __v : __items)
	{
		@body(__i, __v);
		$if env::COMPILER_SAFE_MODE:
			assert(self.version == __version && self.size == __items.len, "SmallVec modified during @each");
		$endif
	}
}

<*
 Visit every element by pointer in order; elements may be modified in place. Do not push, remove,
 clear, shrink or free inside the body (asserted in safe builds; undefined with --safe=no).
*>
macro void SmallVec.@each_ref(&self; @body(index, value_ref))
{
	Type[] __items = self.array_view();
	$if env::COMPILER_SAFE_MODE:
		uint __version = self.version;
	$endif
	foreach (__i, &__v : __items)
	{
		@body(__i, __v);
		$if env::COMPILER_SAFE_MODE:
			assert(self.version == __version && self.size == __items.len, "SmallVec modified during @each_ref");
		$endif
	}
}

<*
 Append all of `values` (one growth at most). `values` may alias this vector.

 @param [in] values : "Elements to append"
*>
fn void SmallVec.push_all(&self, Type[] values)
{
	sz n = values.len;
	if (!n) return;
	if (n > self.cap - self.size)
	{
		Type* old = self.heap;
		smallvec_grow(self, self.size + n);
		// Source was inside the old heap block: it moved with the elements.
		if (old && old != self.heap && values.ptr >= old && values.ptr < old + self.size)
		{
			values = self.heap[values.ptr - old:n];
		}
	}
	mem::copy(smallvec_data(self) + self.size, values.ptr, n * Type::size);
	self.size += n;
}

<*
 Remove the element at `index`, shifting later elements down (keeps order).

 @require index >= 0 && index < self.size : "index out of range"
*>
fn void SmallVec.remove_at(&self, sz index)
{
	Type* data = smallvec_data(self);
	sz tail = self.size - index - 1;
	if (tail) mem::move(data + index, data + index + 1, tail * Type::size);
	self.size--;
	self.version++;
}

<*
 Remove the element at `index` by moving the last element into its place (O(1), order not kept).

 @require index >= 0 && index < self.size : "index out of range"
*>
fn void SmallVec.remove_unordered_at(&self, sz index)
{
	Type* data = smallvec_data(self);
	sz last = --self.size;
	if (index != last) data[index] = data[last];
	self.version++;
}

<*
 Ensure room for `additional` more elements without reallocating.

 @require additional >= 0 && additional <= sz::max / Type::size - self.size : "additional out of range"
*>
fn void SmallVec.reserve(&self, sz additional)
{
	sz need = self.size + additional;
	if (need > self.cap) smallvec_grow(self, need);
}

<*
 Drop all elements; keeps the heap block for reuse.
*>
fn void SmallVec.clear(&self)
{
	self.size = 0;
	self.version++;
}

<*
 Release unused capacity: back inline when the elements fit, otherwise shrink the heap block to `len()`.
*>
fn void SmallVec.shrink(&self)
{
	Type* heap = self.heap;
	if (!heap) return;
	sz n = self.size;
	if (n <= INLINE)
	{
		if (n) mem::copy(&self.inline_items, heap, n * Type::size);
		smallvec_free_block(self.allocator, heap);
		self.heap = null;
		self.cap = INLINE;
		self.version++;
		return;
	}
	if (n == self.cap) return;
	smallvec_realloc(self, n);
}

<*
 Owned copy of the elements.

 @param [&inout] allocator : "Allocator for the copy"
 @return "Copy, empty when the vector is empty. Over-aligned Type: free with alloc::free_aligned"
*>
fn Type[] SmallVec.to_array(&self, Allocator allocator)
{
	if (!self.size) return {};
	$if OVERALIGNED:
		Type[] list = alloc::alloc_array_aligned(allocator, Type, self.size);
	$else
		Type[] list = alloc::alloc_array(allocator, Type, self.size);
	$endif
	mem::copy(list.ptr, smallvec_data(self), self.size * Type::size);
	return list;
}

<*
 Owned copy of the elements in the temp allocator.

 @return "Copy, empty when the vector is empty"
*>
fn Type[] SmallVec.to_tarray(&self) => self.to_array(tmem);

macro Type* smallvec_data(SmallVec* self) @private => self.heap ?: &self.inline_items[0];

fn void smallvec_free_block(Allocator allocator, Type* block) @private
{
	$if OVERALIGNED:
		alloc::free_aligned(allocator, block);
	$else
		alloc::free(allocator, block);
	$endif
}

<*
 Grow to at least `min_capacity` (amortized doubling). A zero-value vector (cap 0) first becomes
 an inline one. Cold: keep it out of the push fast path.
*>
fn void smallvec_grow(SmallVec* self, sz min_capacity) @private @noinline
{
	if (!self.heap)
	{
		self.cap = INLINE;
		if (min_capacity <= INLINE) return;
	}
	sz cap = self.heap ? self.cap * 2 : MIN_HEAP;
	if (cap < min_capacity) cap = min_capacity;
	smallvec_realloc(self, cap);
}

<* Move the elements into a heap block of exactly `cap` elements (cap >= size, cap > 0). *>
fn void smallvec_realloc(SmallVec* self, sz cap) @private
{
	if (!self.allocator) self.allocator = tmem;
	sz bytes = cap * Type::size;
	if (self.heap)
	{
		$if OVERALIGNED:
			self.heap = alloc::realloc_aligned(self.allocator, self.heap, bytes, Type::alignment)!!;
		$else
			self.heap = alloc::realloc(self.allocator, self.heap, bytes);
		$endif
	}
	else
	{
		$if OVERALIGNED:
			Type* block = alloc::malloc_aligned(self.allocator, bytes, Type::alignment)!!;
		$else
			Type* block = alloc::malloc(self.allocator, bytes);
		$endif
		if (self.size) mem::copy(block, &self.inline_items, self.size * Type::size);
		self.heap = block;
	}
	self.cap = cap;
	self.version++;
}
