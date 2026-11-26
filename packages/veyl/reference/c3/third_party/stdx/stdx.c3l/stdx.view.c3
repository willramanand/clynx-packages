<*
 Invalidation-checked views over container storage.

 A `View{Type}` is a slice (`ptr`, `size`) plus a pointer to its source container's `version`
 counter and the version seen when the view was made. Containers bump `version` whenever their
 buffer is reallocated, cleared or freed, so a view held across such a change ("grew while the
 view was held") is detectable:

 - `at`, `at_ref`, `[]`, `foreach`, `@each`, `slice` assert the view is current in safe builds
   only (`env::COMPILER_SAFE_MODE`); with `--safe=no` they are plain reads (unchecked).
 - `is_valid`, `try_at`, `try_at_ref`, `try_slice` check in every build and return faults.

 Created by `SmallVec.view()` and `SparseSet.view()`; `view::wrap` builds one for your own container.

 Limits (runtime checks only, no borrow checker; not memory safety):
 - the source container itself must outlive the view: the check reads `*source_version`, so a
   view of a freed / out-of-scope container object is itself a dangling read;
 - only changes that bump `version` are caught. stdx containers bump on reallocation and on every
   removal / move of elements; appends that fit do not (the view keeps the `size` it was made with);
 - inline `SmallVec` storage moves with the struct (copy / return by value) without a version bump;
 - `version` is a `uint`: exactly 2^32 bumps between creation and use would revive a stale view.

 The zero value is a valid empty view.
*>
module stdx::view;

excuse
{
	<* The view's source container reallocated, cleared, freed or removed elements from its storage since the view was made. *>
	STALE_VIEW,
}

module stdx::view <Type>;
import stdx::checked;

struct View
{
	Type* ptr;
	<* Element count (field named `size`: C3 forbids a field and method sharing `len`). *>
	sz size;
	<* Source container's version counter; null only for an empty (zero-value) view. *>
	uint* source_version;
	<* `*source_version` when the view was made. *>
	uint version;
}

<*
 Make a view of `items` that is current while `*source_version` is unchanged.

 @param [in] items : "Storage to view"
 @param [&in] source_version : "The container's version counter (must outlive the view)"
*>
fn View wrap(Type[] items, uint* source_version) @inline
{
	return { .ptr = items.ptr, .size = items.len, .source_version = source_version, .version = *source_version };
}

<* @return "true while the source has not reallocated, cleared or freed since the view was made (all builds)" *>
fn bool View.is_valid(self) @inline
{
	return self.source_version ? *self.source_version == self.version : self.size == 0;
}

fn sz View.len(self) @operator(len) @inline => self.size;

fn bool View.is_empty(self) @inline => !self.size;

<*
 Element at `index`. Staleness and bounds asserted in safe builds only; unchecked with --safe=no.
*>
fn Type View.at(self, sz index) @operator([]) @inline
{
	$if env::COMPILER_SAFE_MODE:
		assert(self.is_valid(), "View used after its source reallocated, cleared or freed");
		assert(index >= 0 && index < self.size, "View index %d out of range (len %d)", index, self.size);
	$endif
	return self.ptr[index];
}

<*
 Pointer to the element at `index`. Staleness and bounds asserted in safe builds only.
*>
fn Type* View.at_ref(self, sz index) @operator(&[]) @inline
{
	$if env::COMPILER_SAFE_MODE:
		assert(self.is_valid(), "View used after its source reallocated, cleared or freed");
		assert(index >= 0 && index < self.size, "View index %d out of range (len %d)", index, self.size);
	$endif
	return &self.ptr[index];
}

<*
 @return "The viewed elements as a plain slice (no further checks once taken). Staleness asserted in safe builds only"
*>
fn Type[] View.slice(self) @inline
{
	$if env::COMPILER_SAFE_MODE:
		assert(self.is_valid(), "View used after its source reallocated, cleared or freed");
	$endif
	return self.ptr[:self.size];
}

<*
 @return "Element at `index`"
 @return? view::STALE_VIEW, checked::INDEX_OUT_OF_BOUNDS
*>
fn Type? View.try_at(self, sz index) @inline
{
	if (!self.is_valid()) return view::STALE_VIEW~;
	if ((usz)index >= (usz)self.size) return checked::INDEX_OUT_OF_BOUNDS~;
	return self.ptr[index];
}

<*
 @return "Pointer to the element at `index`"
 @return? view::STALE_VIEW, checked::INDEX_OUT_OF_BOUNDS
*>
fn Type*? View.try_at_ref(self, sz index) @inline
{
	if (!self.is_valid()) return view::STALE_VIEW~;
	if ((usz)index >= (usz)self.size) return checked::INDEX_OUT_OF_BOUNDS~;
	return &self.ptr[index];
}

<*
 @return "The viewed elements as a plain slice"
 @return? view::STALE_VIEW
*>
fn Type[]? View.try_slice(self) @inline
{
	if (!self.is_valid()) return view::STALE_VIEW~;
	return self.ptr[:self.size];
}

<*
 Visit every element by value. Staleness asserted before the first and after every body run in
 safe builds (catches a body that grows the source); unchecked with --safe=no.
*>
macro void View.@each(self; @body(index, value))
{
	View __v = self;
	$if env::COMPILER_SAFE_MODE:
		assert(__v.is_valid(), "View used after its source reallocated, cleared or freed");
	$endif
	for (sz __i = 0; __i < __v.size; __i++)
	{
		@body(__i, __v.ptr[__i]);
		$if env::COMPILER_SAFE_MODE:
			assert(__v.is_valid(), "View source reallocated, cleared or freed during @each");
		$endif
	}
}
