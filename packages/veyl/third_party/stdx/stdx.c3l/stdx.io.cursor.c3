<*
 Bounds-checked reader over an untrusted byte slice.

 Every read checks the bytes left before touching memory and returns a fault instead of
 reading past the end. The checks are plain `if` tests, not contracts, so they stay on in
 every build mode, including `--safe=no`. Lengths, counts, varints and sub-cursor nesting
 are all bounded; offset arithmetic uses the subtraction form (`count > len - pos`), so it
 cannot overflow.

 Failure is atomic: a call that returns a fault leaves `pos` where it was.

 Faults:
 - `cursor::UNEXPECTED_END`: fewer bytes left than the read needs (also a negative length).
 - `cursor::LIMIT_EXCEEDED`: a count over the caller's limit, or sub-cursors nested deeper than `max_depth`.
 - `cursor::MALFORMED`: bad magic, trailing bytes, an over-long or non-minimal varint, invalid UTF-8.

 Views (`take`, `peek`, `view_at`, `rest`, `take_utf8`, `sub`) point into the wrapped slice;
 nothing is copied or allocated, so they live as long as the wrapped bytes do.

 Fields are readable; treat them as read-only. Move with `skip` / `seek_to` (both checked).
 A cursor whose `pos` was set past the end directly still fails every read safely; a
 negative `pos` set by hand is not detected. Build cursors with `cursor::wrap` (a zero
 `max_depth` refuses every `sub`).
*>
module stdx::io::cursor;
import std::core::bitorder;

excuse { UNEXPECTED_END, LIMIT_EXCEEDED, MALFORMED }

<* Default nesting limit for `sub`: a cursor from `wrap` may open this many nested levels. *>
const uint DEFAULT_MAX_DEPTH = 64;
<* Longest LEB128 encoding of a 64-bit value. *>
const uint ULEB128_MAX_BYTES = 10;

struct ByteCursor
{
	<* The bytes being read. Not owned. *>
	char[] data;
	<* Offset of the next unread byte, 0 ..= data.len. *>
	sz pos;
	<* Further `sub` levels allowed below this cursor. *>
	uint depth_budget;
}

<*
 Wrap `data` for reading from offset 0.

 @param data : "Bytes to read; not copied, must outlive the cursor and its views"
 @param max_depth : "How many nested `sub` levels may be opened below this cursor"
*>
fn ByteCursor wrap(char[] data, uint max_depth = DEFAULT_MAX_DEPTH) @inline
{
	return { .data = data, .depth_budget = max_depth };
}

<* @return "Bytes left to read (negative only if `pos` was set past the end by hand)" *>
fn sz ByteCursor.remaining(&self) @inline => (sz)self.data.len - self.pos;

<* @return "True when no bytes are left" *>
fn bool ByteCursor.is_done(&self) @inline => self.pos >= (sz)self.data.len;

<*
 View of the next `count` bytes; the cursor moves past them. No copy.

 @param count : "Bytes to take; negative fails"
 @return? UNEXPECTED_END
*>
fn char[]? ByteCursor.take(&self, sz count) @inline
{
	if (count < 0 || count > self.remaining()) return UNEXPECTED_END~;
	char[] view = self.data[self.pos:count];
	self.pos += count;
	return view;
}

<*
 View of the next `count` bytes without moving the cursor.

 @param count : "Bytes to look at; negative fails"
 @return? UNEXPECTED_END
*>
fn char[]? ByteCursor.peek(&self, sz count) @inline
{
	if (count < 0 || count > self.remaining()) return UNEXPECTED_END~;
	return self.data[self.pos:count];
}

<*
 Move past `count` bytes.

 @param count : "Bytes to skip; negative fails"
 @return? UNEXPECTED_END
*>
fn void? ByteCursor.skip(&self, sz count) @inline
{
	if (count < 0 || count > self.remaining()) return UNEXPECTED_END~;
	self.pos += count;
}

<*
 Move to absolute offset `offset` (0 ..= data.len), e.g. from an offset table.
 Unlike std `ByteReader.seek`, there is no origin: the offset is always from the start.

 @param offset : "Absolute offset into the wrapped bytes"
 @return? UNEXPECTED_END
*>
fn void? ByteCursor.seek_to(&self, sz offset) @inline
{
	if (offset < 0 || offset > (sz)self.data.len) return UNEXPECTED_END~;
	self.pos = offset;
}

<*
 View of `count` bytes at absolute `offset`; the cursor does not move.

 @param offset : "Absolute offset into the wrapped bytes"
 @param count : "Bytes in the view"
 @return? UNEXPECTED_END
*>
fn char[]? ByteCursor.view_at(&self, sz offset, sz count) @inline
{
	sz len = (sz)self.data.len;
	if (offset < 0 || count < 0 || offset > len || count > len - offset) return UNEXPECTED_END~;
	return self.data[offset:count];
}

<*
 View of every byte left; the cursor moves to the end.

 @return "Remaining bytes (empty when done)"
*>
fn char[] ByteCursor.rest(&self) @inline
{
	sz left = self.remaining();
	if (left <= 0) return {};
	char[] view = self.data[self.pos:left];
	self.pos += left;
	return view;
}

<* @return? UNEXPECTED_END *>
fn char? ByteCursor.read_byte(&self) @inline
{
	if (self.remaining() < 1) return UNEXPECTED_END~;
	return self.data[self.pos++];
}

<* @return? UNEXPECTED_END *>
fn char? ByteCursor.peek_byte(&self) @inline
{
	if (self.remaining() < 1) return UNEXPECTED_END~;
	return self.data[self.pos];
}

<*
 Read a little-endian integer or float (unaligned load, no copy).

 @require types::is_int($Type) ||| types::is_float($Type) : "integer or float type required"
 @return? UNEXPECTED_END
*>
macro ByteCursor.read_le(&self, $Type) => cursor::@read_endian(self, $Type, false);

<*
 Read a big-endian integer or float (unaligned load, no copy).

 @require types::is_int($Type) ||| types::is_float($Type) : "integer or float type required"
 @return? UNEXPECTED_END
*>
macro ByteCursor.read_be(&self, $Type) => cursor::@read_endian(self, $Type, true);

macro @read_endian(ByteCursor* self, $Type, bool $big) @private
{
	if (self.remaining() < $Type::size) return UNEXPECTED_END~;
	char* p = self.data.ptr + self.pos;
	self.pos += $Type::size;
	$if types::is_float($Type):
		$switch $Type::size:
			$case 2: return bitcast(cursor::@load(p, ushort, $big), $Type);
			$case 4: return bitcast(cursor::@load(p, uint, $big), $Type);
			$case 8: return bitcast(cursor::@load(p, ulong, $big), $Type);
			$default: return bitcast(cursor::@load(p, uint128, $big), $Type);
		$endswitch
	$else
		return cursor::@load(p, $Type, $big);
	$endif
}

macro @load(char* p, $Int, bool $big) @private
{
	$if $big:
		return bitorder::load_be(($Int*)p);
	$else
		return bitorder::load_le(($Int*)p);
	$endif
}

<*
 Read an unsigned LEB128 varint.

 Rejects (MALFORMED) encodings longer than `max_bytes`, encodings whose value does not fit
 in 64 bits, and, unless `allow_padding`, non-minimal encodings (a trailing 0x00 group such
 as `80 00`), so every value has exactly one accepted encoding.

 @param max_bytes : "Longest encoding accepted; clamped to 1 ..= 10"
 @param allow_padding : "Accept non-minimal encodings (WebAssembly-style padding)"
 @return? UNEXPECTED_END, MALFORMED
*>
fn ulong? ByteCursor.read_uleb128(&self, uint max_bytes = ULEB128_MAX_BYTES, bool allow_padding = false)
{
	if (max_bytes > ULEB128_MAX_BYTES) max_bytes = ULEB128_MAX_BYTES;
	if (max_bytes == 0) max_bytes = 1;
	sz left = self.remaining();
	char* p = self.data.ptr + self.pos;
	ulong value;
	for (sz i = 0; i < max_bytes; i++)
	{
		if (i >= left) return UNEXPECTED_END~;
		char b = p[i];
		// Tenth group holds bit 63 only: anything else overflows 64 bits.
		if (i == 9 && b > 1) return MALFORMED~;
		value |= (ulong)(b & 0x7f) << (ulong)(7 * i);
		if (b & 0x80) continue;
		if (b == 0 && i > 0 && !allow_padding) return MALFORMED~;
		self.pos += i + 1;
		return value;
	}
	return MALFORMED~;
}

<*
 Read a little-endian element count and check it against both a limit and the bytes left.

 @param max : "Largest count accepted (negative refuses every count)"
 @param element_size : "Bytes each element needs; count * element_size must fit in remaining() (values below 1 count as 1)"
 @require types::is_int($Type) &&& $Type::size <= 8 : "integer type of at most 64 bits required"
 @return? UNEXPECTED_END, LIMIT_EXCEEDED
*>
macro sz? ByteCursor.read_count_le(&self, $Type, sz max, sz element_size = 1)
	=> cursor::@read_count(self, $Type, max, element_size, false);

<*
 Read a big-endian element count and check it against both a limit and the bytes left.

 @param max : "Largest count accepted (negative refuses every count)"
 @param element_size : "Bytes each element needs; count * element_size must fit in remaining() (values below 1 count as 1)"
 @require types::is_int($Type) &&& $Type::size <= 8 : "integer type of at most 64 bits required"
 @return? UNEXPECTED_END, LIMIT_EXCEEDED
*>
macro sz? ByteCursor.read_count_be(&self, $Type, sz max, sz element_size = 1)
	=> cursor::@read_count(self, $Type, max, element_size, true);

macro sz? @read_count(ByteCursor* self, $Type, sz max, sz element_size, bool $big) @private
{
	sz start = self.pos;
	$Type raw = cursor::@read_endian(self, $Type, $big)!;
	$if $Type::kind == TypeKind.SIGNED_INT:
		if (raw < 0)
		{
			self.pos = start;
			return LIMIT_EXCEEDED~;
		}
	$endif
	// Checks hold even with contracts off: a negative max refuses everything, and
	// element_size <= 1 falls back to one byte per element (never divides by zero).
	if (max < 0 || (ulong)raw > (ulong)max)
	{
		self.pos = start;
		return LIMIT_EXCEEDED~;
	}
	sz count = (sz)raw;
	sz left = self.remaining();
	if (element_size > 1 ? count > left / element_size : count > left)
	{
		self.pos = start;
		return UNEXPECTED_END~;
	}
	return count;
}

<*
 Child cursor over the next `count` bytes; this cursor moves past them. Reads through the
 child can never reach bytes outside that range. The child may nest one level less.

 @param count : "Bytes the child covers"
 @return? UNEXPECTED_END, LIMIT_EXCEEDED
*>
fn ByteCursor? ByteCursor.sub(&self, sz count)
{
	if (self.depth_budget == 0) return LIMIT_EXCEEDED~;
	char[] view = self.take(count)!;
	return { .data = view, .depth_budget = self.depth_budget - 1 };
}

<*
 Consume `magic` if the next bytes equal it.

 @return? UNEXPECTED_END, MALFORMED
*>
fn void? ByteCursor.expect(&self, char[] magic)
{
	if ((sz)magic.len > self.remaining()) return UNEXPECTED_END~;
	char* p = self.data.ptr + self.pos;
	foreach (i, c : magic)
	{
		if (p[i] != c) return MALFORMED~;
	}
	self.pos += (sz)magic.len;
}

<*
 Succeed only when every byte was consumed.

 @return? MALFORMED
*>
fn void? ByteCursor.expect_done(&self) @inline
{
	if (self.remaining() != 0) return MALFORMED~;
}

<*
 Take `count` bytes as a String after strict UTF-8 validation (see `is_valid_utf8`).
 The String is a view into the wrapped bytes; it is not zero-terminated.

 @param count : "Bytes in the string"
 @return? UNEXPECTED_END, MALFORMED
*>
fn String? ByteCursor.take_utf8(&self, sz count)
{
	char[] view = self.peek(count)!;
	if (!is_valid_utf8(view)) return MALFORMED~;
	self.pos += count;
	return (String)view;
}

<*
 Strict UTF-8 check (RFC 3629): rejects overlong forms, UTF-16 surrogates (U+D800..U+DFFF),
 code points above U+10FFFF, stray continuation bytes and truncated sequences.

 @param bytes : "Bytes to check"
 @return "True if `bytes` is well-formed UTF-8"
*>
fn bool is_valid_utf8(char[] bytes)
{
	usz n = bytes.len;
	usz i = 0;
	while (i < n)
	{
		char c = bytes[i];
		if (c < 0x80)
		{
			i++;
			continue;
		}
		usz left = n - i;
		if (c < 0xC2) return false; // continuation byte or overlong 2-byte lead (C0, C1)
		if (c < 0xE0)
		{
			if (left < 2 || bytes[i + 1] & 0xC0 != 0x80) return false;
			i += 2;
			continue;
		}
		if (c < 0xF0)
		{
			if (left < 3) return false;
			char b1 = bytes[i + 1];
			if (b1 & 0xC0 != 0x80 || bytes[i + 2] & 0xC0 != 0x80) return false;
			if (c == 0xE0 && b1 < 0xA0) return false; // overlong
			if (c == 0xED && b1 >= 0xA0) return false; // surrogate
			i += 3;
			continue;
		}
		if (c >= 0xF5 || left < 4) return false;
		char b1 = bytes[i + 1];
		if (b1 & 0xC0 != 0x80 || bytes[i + 2] & 0xC0 != 0x80 || bytes[i + 3] & 0xC0 != 0x80) return false;
		if (c == 0xF0 && b1 < 0x90) return false; // overlong
		if (c == 0xF4 && b1 >= 0x90) return false; // above U+10FFFF
		i += 4;
	}
	return true;
}
