<*
 Small integer hash helpers: finalizers, folding and field combination for `.hash()` methods.

 For raw bytes use std `a5hash::hash`. These helpers are not cryptographic and not seeded;
 do not rely on them against adversarial keys (bound untrusted input with `max_entries`).
*>
module stdx::hash;

<*
 Murmur3 32-bit finalizer: full avalanche, bijective, `mix32(0) == 0`.

 @param x : "Value to mix"
 @return "Mixed 32-bit value"
*>
fn uint mix32(uint x) @inline
{
	x ^= x >> 16;
	x *= 0x85eb_ca6b;
	x ^= x >> 13;
	x *= 0xc2b2_ae35;
	x ^= x >> 16;
	return x;
}

<*
 Splitmix64 finalizer: full avalanche, bijective, `mix64(0) == 0`.

 @param x : "Value to mix"
 @return "Mixed 64-bit value"
*>
fn ulong mix64(ulong x) @inline
{
	x = (x ^ (x >> 30)) * 0xbf58_476d_1ce4_e5b9;
	x = (x ^ (x >> 27)) * 0x94d0_49bb_1331_11eb;
	return x ^ (x >> 31);
}

<*
 Fold a 64-bit hash to 32 bits by xor of both halves.

 @param h : "64-bit hash"
 @return "32-bit hash"
*>
fn uint fold(ulong h) @inline => (uint)h ^ (uint)(h >> 32);

<*
 Combine a running seed with one more 32-bit hash (boost `hash_combine` scheme). Order sensitive.

 @param seed : "Running hash"
 @param value : "Hash of the next field"
 @return "New running hash"
*>
fn uint combine(uint seed, uint value) @inline => seed ^ (value + 0x9e37_79b9 + (seed << 6) + (seed >> 2));

<*
 Hash every argument with its `.hash()` and combine them in order, starting from seed 0.
 Equivalent to `combine(...combine(combine(0, a.hash()), b.hash())..., z.hash())`.

 Example: `fn uint GlyphKey.hash(self) => hash::@fields(self.font, self.glyph, self.size_q8);`

 @require $vaarg.len > 0 : "need at least one field"
 @return "Combined hash of all fields"
*>
macro uint @fields(...)
{
	uint h = 0;
	$for var $i = 0; $i < $vaarg.len; $i++:
		h = combine(h, $vaarg[$i].hash());
	$endfor
	return h;
}
