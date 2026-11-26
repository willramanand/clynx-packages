<*
 Always-on checked slice access for trust-boundary code (untrusted indices, lengths, offsets).

 Every check is a plain `if` that returns a fault, so it survives `--safe=no` (contracts and
 `assert` compiled out). Use these where an index comes from input you do not control; keep plain
 `slice[i]` for indices your own code derives.

 ```
 int v = checked::at(table, untrusted_index)!;
 char[] body = checked::sub(packet, header_len, payload_len)!;
 checked::copy_into(checked::sub(out, offset, src.len)!, src)!;
 ```

 Arguments are slices, including typedef'd ones like `String` (`sub` on a `String` returns a
 `String`). Fixed arrays and vectors are rejected at compile time: the macro would copy them and
 `at_ref` / `set` would touch the copy; pass `arr[..]`.
 Indices are `sz`; negative values fail like too-large ones.

 Cost: one compare + predicted branch per call, but a per-element check in a loop blocks
 auto-vectorization (measured ~2.7x a vectorized raw sum, ~1.3x a raw gather). For bulk access
 validate the range once with `sub`, then loop over the returned slice (parity with raw).
*>
module stdx::checked;

excuse
{
	<* Index, offset or length outside the slice. *>
	INDEX_OUT_OF_BOUNDS,
	<* Source and destination lengths differ. *>
	LENGTH_MISMATCH,
}

<*
 @param slice : "Slice to read"
 @param index : "Element index; may be untrusted"
 @return "slice[index]"
 @return? INDEX_OUT_OF_BOUNDS
*>
macro at(slice, sz index)
{
	$assert @kindof(slice) != ARRAY && @kindof(slice) != VECTOR : "checked::at: fixed arrays / vectors would be copied; pass arr[..]";
	if ((usz)index >= (usz)slice.len) return INDEX_OUT_OF_BOUNDS~;
	return slice[index];
}

<*
 @param slice : "Slice to point into"
 @param index : "Element index; may be untrusted"
 @return "&slice[index], valid as long as the slice's memory is"
 @return? INDEX_OUT_OF_BOUNDS
*>
macro at_ref(slice, sz index)
{
	$assert @kindof(slice) != ARRAY && @kindof(slice) != VECTOR : "checked::at_ref: fixed arrays / vectors would be copied; pass arr[..]";
	if ((usz)index >= (usz)slice.len) return INDEX_OUT_OF_BOUNDS~;
	return &slice[index];
}

<*
 Store `value` at `index`.

 @param slice : "Slice to write"
 @param index : "Element index; may be untrusted"
 @param value : "Value to store (must convert to the element type)"
 @return? INDEX_OUT_OF_BOUNDS
*>
macro void? set(slice, sz index, value)
{
	$assert @kindof(slice) != ARRAY && @kindof(slice) != VECTOR : "checked::set: fixed arrays / vectors would be copied; pass arr[..]";
	if ((usz)index >= (usz)slice.len) return INDEX_OUT_OF_BOUNDS~;
	slice[index] = value;
}

<*
 Sub-slice `slice[start:len]`. Overflow-safe: checks `start <= slice.len` and
 `len <= slice.len - start`, never `start + len`.

 @param slice : "Slice to cut"
 @param start : "First element; may be untrusted"
 @param len : "Element count; may be untrusted"
 @return "slice[start:len], sharing memory with slice"
 @return? INDEX_OUT_OF_BOUNDS
*>
macro sub(slice, sz start, sz len)
{
	$assert @kindof(slice) != ARRAY && @kindof(slice) != VECTOR : "checked::sub: fixed arrays / vectors would be copied; pass arr[..]";
	if ((usz)start > (usz)slice.len || (usz)len > (usz)slice.len - (usz)start) return INDEX_OUT_OF_BOUNDS~;
	return slice[start:len];
}

<*
 Copy `src` into `dst` (memmove: overlap allowed). Lengths must be equal; cut `dst` with
 `checked::sub` first to copy into part of it.

 @param dst : "Destination slice"
 @param src : "Source slice of the same element type"
 @return? LENGTH_MISMATCH
*>
macro void? copy_into(dst, src)
{
	$assert @kindof(dst) != ARRAY && @kindof(dst) != VECTOR && @kindof(src) != ARRAY && @kindof(src) != VECTOR
		: "checked::copy_into: fixed arrays / vectors would be copied; pass arr[..]";
	$assert $Typeof(dst[0]) == $Typeof(src[0]) : "checked::copy_into: element types differ";
	if (dst.len != src.len) return LENGTH_MISMATCH~;
	if (src.len) mem::move(dst.ptr, src.ptr, (usz)src.len * @sizeof(src[0]));
}
