<*
 Shelf rectangle packing for texture atlases.

 - `ShelfCursor`: one moving shelf, plain value (24 B, no allocation). Rects fill left to right; a rect
   that does not fit the rest of the row opens a new row below the tallest rect of the current one.
   Copy = plan, assign = commit:
   ```
   ShelfCursor plan = atlas;
   foreach (g : glyphs) rects[g.id] = plan.place(g.w, g.h)!;
   atlas = plan;                     // reached only if every place succeeded
   ```
 - `ShelfPacker`: many shelves, best-height fit (less waste for mixed heights). Heap list of shelves.

 Padding is a gutter right of and below each rect; it is clipped at the atlas edge (an edge rect needs no
 gutter). Rect sizes are treated as untrusted: every size is bounds-checked with overflow-safe math in all
 builds and an oversized rect yields `pack::NO_SPACE`, never a wrapped coordinate. Zero-area rects occupy
 nothing: they return `{0, 0, width, height}` (or `NO_SPACE` if a side exceeds the atlas) and do not move
 the cursor.

 No per-rect free: `reset` / `clear` and repack.

 Cursor algorithm adapted from the gpui-c3 glyph tile and text atlas shelves (same author).
*>
module stdx::pack;
import std::collections::list;

excuse { NO_SPACE }

<* A placed rectangle; `x`, `y` = top-left corner in atlas pixels. *>
struct PackRect
{
	uint x, y, width, height;
}

fn bool PackRect.equals(self, PackRect other) @operator(==) @inline
	=> self.x == other.x && self.y == other.y && self.width == other.width && self.height == other.height;

<* Clip a gutter so `start + gutter` never passes `limit` (requires start <= limit). *>
macro uint clip_gutter(uint start, uint gutter, uint limit) @private
	=> gutter > limit - start ? limit - start : gutter;

<* Zero-area rects take no space; they still fail if a side exceeds the atlas. *>
macro PackRect? empty_rect(uint width, uint height, uint atlas_width, uint atlas_height) @private
{
	if (width > atlas_width || height > atlas_height) return NO_SPACE~;
	return (PackRect){ 0, 0, width, height };
}

<*
 Single-shelf cursor. Plain value: copy it to plan a batch, assign the copy back to commit.
 Invariants (all builds): `x <= width`, `y + shelf_height <= height`.
*>
struct ShelfCursor
{
	uint width, height, padding;
	<* Next free column on the current row. *>
	uint x;
	<* Top of the current row. *>
	uint y;
	<* Tallest rect (plus clipped gutter) on the current row. *>
	uint shelf_height;
}

<*
 @param width : "Atlas width in pixels"
 @param height : "Atlas height in pixels"
 @param padding : "Gutter right of and below every rect"
 @require width > 0 && height > 0 : "Atlas must have area"
 @require padding < width && padding < height : "Padding must be smaller than the atlas"
*>
fn void ShelfCursor.init(&self, uint width, uint height, uint padding = 0)
{
	*self = { .width = width, .height = height, .padding = padding };
}

<*
 Place a `width` x `height` rect. Sizes may be untrusted: checked in all builds.

 @param width : "Rect width in pixels"
 @param height : "Rect height in pixels"
 @return? pack::NO_SPACE
*>
fn PackRect? ShelfCursor.place(&self, uint width, uint height)
{
	if (!width || !height) return empty_rect(width, height, self.width, self.height);
	if (width > self.width || height > self.height) return NO_SPACE~;
	uint x = self.x;
	uint y = self.y;
	uint shelf = self.shelf_height;
	if (width > self.width - x)
	{
		x = 0;
		y += shelf;
		shelf = 0;
	}
	if (height > self.height - y) return NO_SPACE~;
	PackRect rect = { x, y, width, height };
	x += width;
	self.x = x + clip_gutter(x, self.padding, self.width);
	uint bottom = y + height;
	uint band = height + clip_gutter(bottom, self.padding, self.height);
	self.y = y;
	self.shelf_height = band > shelf ? band : shelf;
	return rect;
}

<*
 Dry run of `place`: no state change.

 @param width : "Rect width in pixels"
 @param height : "Rect height in pixels"
*>
fn bool ShelfCursor.fits(&self, uint width, uint height)
{
	ShelfCursor plan = *self;
	return @ok(plan.place(width, height));
}

<* Forget every placement; keeps size and padding. *>
fn void ShelfCursor.reset(&self)
{
	self.x = 0;
	self.y = 0;
	self.shelf_height = 0;
}

<* One row of a `ShelfPacker`. *>
struct PackShelf
{
	<* Top of the row. *>
	uint y;
	<* Tallest rect the row accepts (gutter excluded). *>
	uint height;
	<* Next free column. *>
	uint x;
}

<*
 Multi-shelf best-height-fit packer. A rect goes to the lowest-waste open shelf that is at most 1.5x its
 height; otherwise a new shelf opens below; otherwise any shelf tall enough; otherwise `NO_SPACE`.
 Ties go to the oldest shelf. Shelves are kept sorted by height: each place binary-searches the first
 tall-enough shelf and scans up from there. Shelf count is bounded by the atlas height (every shelf
 is at least one row tall).
*>
struct ShelfPacker
{
	Allocator allocator;
	<* Sorted by height; equal heights in creation order. *>
	List{PackShelf} shelves;
	uint width, height, padding;
	<* Top of the next shelf to open. *>
	uint next_y;
	<* Sum of placed rect areas (gutters excluded). *>
	ulong used_area;
}

<*
 @param [&inout] allocator : "Allocator for the shelf list"
 @param width : "Atlas width in pixels"
 @param height : "Atlas height in pixels"
 @param padding : "Gutter right of and below every rect"
 @require !self.is_initialized() : "Packer was already initialized"
 @require width > 0 && height > 0 : "Atlas must have area"
 @require padding < width && padding < height : "Padding must be smaller than the atlas"
 @return "self"
*>
fn ShelfPacker* ShelfPacker.init(&self, Allocator allocator, uint width, uint height, uint padding = 0)
{
	*self = { .allocator = allocator, .width = width, .height = height, .padding = padding };
	self.shelves.init(allocator, 8);
	return self;
}

<*
 Initialize with the temp allocator.

 @param width : "Atlas width in pixels"
 @param height : "Atlas height in pixels"
 @param padding : "Gutter right of and below every rect"
 @require !self.is_initialized() : "Packer was already initialized"
 @require width > 0 && height > 0 : "Atlas must have area"
 @require padding < width && padding < height : "Padding must be smaller than the atlas"
 @return "self"
*>
fn ShelfPacker* ShelfPacker.tinit(&self, uint width, uint height, uint padding = 0)
{
	return self.init(tmem, width, height, padding) @inline;
}

<* @return "true once init / tinit ran" *>
fn bool ShelfPacker.is_initialized(&self) @inline => self.allocator != null;

<* Release the shelf list and reset to the zero value. *>
fn void ShelfPacker.free(&self)
{
	if (self.allocator) self.shelves.free();
	*self = {};
}

<*
 Place a `width` x `height` rect. Sizes may be untrusted: checked in all builds.

 @param width : "Rect width in pixels"
 @param height : "Rect height in pixels"
 @require self.is_initialized() : "Packer not initialized"
 @return? pack::NO_SPACE
*>
fn PackRect? ShelfPacker.place(&self, uint width, uint height)
{
	if (!width || !height) return empty_rect(width, height, self.width, self.height);
	if (width > self.width || height > self.height) return NO_SPACE~;
	// Shelves are sorted by height (equal heights in creation order), so the first shelf with room at
	// or after the lower bound of `height` is the smallest feasible one: a best fit if its waste is
	// at most height / 2, otherwise the fallback used when no new shelf fits.
	ulong waste_limit = (ulong)height + height / 2;
	PackShelf[] shelves = self.shelves.array_view();
	PackShelf* fit;
	for (sz i = shelf_lower_bound(shelves, height); i < shelves.len; i++)
	{
		if (width > self.width - shelves[i].x) continue;
		fit = &shelves[i];
		break;
	}
	PackShelf* best = fit && fit.height <= waste_limit ? fit : null;
	if (!best)
	{
		if (height <= self.height - self.next_y)
		{
			uint top = self.next_y;
			uint bottom = top + height;
			self.next_y = bottom + clip_gutter(bottom, self.padding, self.height);
			sz at = shelf_lower_bound(shelves, (ulong)height + 1); // after equal heights
			self.shelves.insert_at(at, { .y = top, .height = height });
			best = &self.shelves[at];
		}
		else
		{
			if (!fit) return NO_SPACE~;
			best = fit;
		}
	}
	PackRect rect = { best.x, best.y, width, height };
	uint right = best.x + width;
	best.x = right + clip_gutter(right, self.padding, self.width);
	self.used_area += (ulong)width * height;
	return rect;
}

<* First index whose shelf height is >= `height` (shelves sorted by height). Requires height > 0. *>
fn sz shelf_lower_bound(PackShelf[] shelves, ulong height) @private
{
	sz lo = 0;
	sz hi = shelves.len;
	while (lo < hi)
	{
		sz mid = lo + (hi - lo) / 2;
		if (shelves[mid].height < height)
		{
			lo = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	return lo;
}

<* Forget every placement; keeps size, padding and the list's memory. *>
fn void ShelfPacker.clear(&self)
{
	if (self.allocator) self.shelves.clear();
	self.next_y = 0;
	self.used_area = 0;
}

<* @return "Placed rect area / atlas area, 0..1 (gutters excluded)" *>
fn double ShelfPacker.occupancy(&self)
{
	if (!self.width || !self.height) return 0;
	return (double)self.used_area / ((double)self.width * (double)self.height);
}

<* @return "Number of open shelves" *>
fn sz ShelfPacker.shelf_count(&self) @inline => self.shelves.len();
