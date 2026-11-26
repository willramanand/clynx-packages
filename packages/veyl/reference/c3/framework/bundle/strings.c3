// Ptah framework bundle: STRS (strings) and CNST (constants), writer pools + load validation.
// Writer sorts + dedups for determinism; reader checks shape, caps, UTF-8 and finiteness (stage 4).
// Framework layer (R1): std only.
module fw::bundle;

// ---- Deterministic stable merge sort over indices ------------------------

alias IndexLess = fn bool(void* ctx, uint a, uint b);

<* Stable bottom-up merge sort of `idx` using `tmp` (same length) as scratch. *>
fn void sort_indices(uint[] idx, uint[] tmp, IndexLess less, void* ctx)
{
	usz n = idx.len;
	uint[] src = idx;
	uint[] dst = tmp;
	for (usz width = 1; width < n; width *= 2)
	{
		for (usz lo = 0; lo < n; lo += 2 * width)
		{
			usz mid = lo + width < n ? lo + width : n;
			usz hi = mid + width < n ? mid + width : n;
			usz a = lo;
			usz b = mid;
			usz k = lo;
			while (a < mid && b < hi) dst[k++] = less(ctx, src[b], src[a]) ? src[b++] : src[a++];
			while (a < mid) dst[k++] = src[a++];
			while (b < hi) dst[k++] = src[b++];
		}
		uint[] t = src;
		src = dst;
		dst = t;
	}
	if (src.ptr != idx.ptr) idx[..] = src[..];
}

macro uint[]? alloc_u32(Allocator a, usz n)
{
	if (!n) return (uint[]){};
	if (n > usz::max / 4) return WRITE_TOO_LARGE~;
	uint* p = alloc::malloc_try(a, (sz)(n * 4)) ?? WRITE_OUT_OF_MEMORY~!;
	return p[:n];
}

macro void free_slice(Allocator a, slice)
{
	if (slice.len) alloc::free(a, slice.ptr);
}

// ---- String pool (writer) ------------------------------------------------

<* Collects strings with provisional ids; build() sorts bytewise, dedups and remaps. Id 0 is always "". *>
struct StringPool
{
	Allocator alloc;
	ByteBuf data;
	ByteBuf spans;      // per provisional id: u32 offset, u32 length
	uint count;
}

fn void StringPool.init(&self, Allocator allocator)
{
	self.alloc = allocator;
	self.data.init(allocator);
	self.spans.init(allocator);
	self.count = 0;
	(void)self.add("");  // OOM stays sticky in spans.oom; build() reports it
}

fn void StringPool.free(&self)
{
	self.data.free();
	self.spans.free();
	self.count = 0;
}

<* Provisional id for `s`. Fails on invalid UTF-8, a string over MAX_ONE_STRING, or pool overflow. *>
fn uint? StringPool.add(&self, String s)
{
	if (!utf8_valid((char[])s)) return INVALID_UTF8~;
	if (s.len > MAX_ONE_STRING) return WRITE_TOO_LARGE~;
	if (self.count == uint::max || self.data.len + s.len > uint::max) return WRITE_TOO_LARGE~;
	uint off = (uint)self.data.len;
	self.data.put((char[])s);
	self.spans.u32(off);
	self.spans.u32((uint)s.len);
	if (self.data.oom || self.spans.oom) return WRITE_OUT_OF_MEMORY~;
	return self.count++;
}

fn char[] StringPool.bytes_of(&self, uint id)
{
	char[] spans = self.spans.view();
	uint off = rd32(spans, (usz)id * 8);
	uint len = rd32(spans, (usz)id * 8 + 4);
	return self.data.view()[off:len];
}

fn bool string_less(void* ctx, uint a, uint b) @private
{
	StringPool* pool = ctx;
	char[] x = pool.bytes_of(a);
	char[] y = pool.bytes_of(b);
	usz n = x.len < y.len ? x.len : y.len;
	for (usz i = 0; i < n; i++)
	{
		if (x[i] != y[i]) return x[i] < y[i];
	}
	return x.len < y.len;
}

<* Output of StringPool.build: STRS subtables + provisional→final id map. Owns its memory. *>
struct BuiltStrings
{
	Allocator alloc;
	uint count;         // final string count (incl. id 0)
	char[] offs;        // u32[count + 1]
	char[] bytes;
	uint[] remap;       // provisional id → final id
}

fn void BuiltStrings.free(&self)
{
	free_slice(self.alloc, self.offs);
	free_slice(self.alloc, self.bytes);
	free_slice(self.alloc, self.remap);
	*self = {};
}

fn BuiltStrings? StringPool.build(&self)
{
	// Sticky OOM from init (the id-0 add) or any add: report it here, never build a partial pool.
	if (self.data.oom || self.spans.oom || self.count == 0) return WRITE_OUT_OF_MEMORY~;
	BuiltStrings out = { .alloc = self.alloc };
	uint[] idx = alloc_u32(self.alloc, self.count)!;
	defer free_slice(self.alloc, idx);
	uint[] tmp = alloc_u32(self.alloc, self.count)!;
	defer free_slice(self.alloc, tmp);
	for (uint i = 0; i < self.count; i++) idx[i] = i;
	sort_indices(idx, tmp, &string_less, self);
	out.remap = alloc_u32(self.alloc, self.count)!;
	defer catch out.free();
	ByteBuf offs;
	offs.init(self.alloc);
	defer catch offs.free();
	ByteBuf bytes;
	bytes.init(self.alloc);
	defer catch bytes.free();
	char[] prev;
	for (usz k = 0; k < idx.len; k++)
	{
		char[] cur = self.bytes_of(idx[k]);
		if (k == 0 || cur != prev)
		{
			if (bytes.len > MAX_STRING_BYTES) return WRITE_TOO_LARGE~;
			offs.u32((uint)bytes.len);
			bytes.put(cur);
			out.count++;
			prev = cur;
		}
		out.remap[idx[k]] = out.count - 1;
	}
	offs.u32((uint)bytes.len);
	if (offs.oom || bytes.oom) return WRITE_OUT_OF_MEMORY~;
	if (out.count > MAX_STRINGS || bytes.len > MAX_STRING_BYTES) return WRITE_TOO_LARGE~;
	out.offs = offs.take();
	out.bytes = bytes.take();
	return out;
}

<* STRS section spec over `b` (views; `b` must outlive the write). *>
fn SectionSpec BuiltStrings.section(&self)
{
	SectionSpec s = { .id = SECTION_STRS, .flags = SECTION_REQUIRED, .sub_count = 2 };
	s.subs[0] = { SUB_STRS_OFFS, 4, self.count + 1, self.offs };
	s.subs[1] = { SUB_STRS_BYTES, 1, (uint)self.bytes.len, self.bytes };
	return s;
}

// ---- Constant pool (writer) ----------------------------------------------

<* I64 and F64 constants, separate index spaces. build() sorts (i64 signed; f64 by bit pattern), dedups, remaps. *>
struct ConstPool
{
	Allocator alloc;
	ByteBuf i64;
	ByteBuf f64;
	uint i64_count;
	uint f64_count;
}

fn void ConstPool.init(&self, Allocator allocator)
{
	*self = { .alloc = allocator };
	self.i64.init(allocator);
	self.f64.init(allocator);
}

fn void ConstPool.free(&self)
{
	self.i64.free();
	self.f64.free();
	self.i64_count = 0;
	self.f64_count = 0;
}

fn uint? ConstPool.add_i64(&self, long v)
{
	if (self.i64_count == uint::max) return WRITE_TOO_LARGE~;
	self.i64.u64((ulong)v);
	if (self.i64.oom) return WRITE_OUT_OF_MEMORY~;
	return self.i64_count++;
}

<* Non-finite values are rejected: the reader would refuse them. -0.0 and 0.0 stay distinct (bit patterns). *>
fn uint? ConstPool.add_f64(&self, double v)
{
	ulong bits = bitcast(v, ulong);
	if (!f64_bits_finite(bits)) return NON_FINITE~;
	if (self.f64_count == uint::max) return WRITE_TOO_LARGE~;
	self.f64.u64(bits);
	if (self.f64.oom) return WRITE_OUT_OF_MEMORY~;
	return self.f64_count++;
}

struct BuiltConsts
{
	Allocator alloc;
	uint i64_count;
	uint f64_count;
	char[] i64;         // u64 LE records
	char[] f64;
	uint[] i64_remap;
	uint[] f64_remap;
}

fn void BuiltConsts.free(&self)
{
	free_slice(self.alloc, self.i64);
	free_slice(self.alloc, self.f64);
	free_slice(self.alloc, self.i64_remap);
	free_slice(self.alloc, self.f64_remap);
	*self = {};
}

struct WordSort @private
{
	char[] words;
	bool signed;
}

fn bool word_less(void* ctx, uint a, uint b) @private
{
	WordSort* w = ctx;
	ulong x = rd64(w.words, (usz)a * 8);
	ulong y = rd64(w.words, (usz)b * 8);
	if (w.signed) return (long)x < (long)y;
	return x < y;
}

fn void? build_words(Allocator a, char[] words, uint count, bool signed, char[]* out, uint* out_count, uint[]* remap) @private
{
	uint[] idx = alloc_u32(a, count)!;
	defer free_slice(a, idx);
	uint[] tmp = alloc_u32(a, count)!;
	defer free_slice(a, tmp);
	for (uint i = 0; i < count; i++) idx[i] = i;
	WordSort ws = { words, signed };
	sort_indices(idx, tmp, &word_less, &ws);
	*remap = alloc_u32(a, count)!;
	ByteBuf buf;
	buf.init(a);
	uint n = 0;
	ulong prev;
	for (usz k = 0; k < idx.len; k++)
	{
		ulong v = rd64(words, (usz)idx[k] * 8);
		if (k == 0 || v != prev)
		{
			buf.u64(v);
			n++;
			prev = v;
		}
		(*remap)[idx[k]] = n - 1;
	}
	if (buf.oom)
	{
		buf.free();
		free_slice(a, *remap);
		*remap = {};
		return WRITE_OUT_OF_MEMORY~;
	}
	*out = buf.take();
	*out_count = n;
}

fn BuiltConsts? ConstPool.build(&self)
{
	BuiltConsts out = { .alloc = self.alloc };
	defer catch out.free();
	build_words(self.alloc, self.i64.view(), self.i64_count, true, &out.i64, &out.i64_count, &out.i64_remap)!;
	build_words(self.alloc, self.f64.view(), self.f64_count, false, &out.f64, &out.f64_count, &out.f64_remap)!;
	if ((ulong)out.i64_count + out.f64_count > MAX_CONSTANTS) return WRITE_TOO_LARGE~;
	return out;
}

fn SectionSpec BuiltConsts.section(&self)
{
	SectionSpec s = { .id = SECTION_CNST, .flags = SECTION_REQUIRED, .sub_count = 2 };
	s.subs[0] = { SUB_CNST_I64, 8, self.i64_count, self.i64 };
	s.subs[1] = { SUB_CNST_F64, 8, self.f64_count, self.f64 };
	return s;
}

// ---- Decoded tables (reader; views into the validated copy) -------------

struct StringTable
{
	uint count;
	SubtableView offs;
	SubtableView bytes;
}

<* String `id` as a view into the bundle copy (already UTF-8 checked). *>
fn String? StringTable.get(&self, uint id)
{
	if (id >= self.count) return OUT_OF_RANGE~;
	if (!self.offs.count) return "";    // absent STRS: only id 0 = ""
	uint a = rd32(self.offs.record(id), 0);
	uint b = rd32(self.offs.record(id + 1), 0);
	return (String)self.bytes.data[a:b - a];
}

struct ConstTable
{
	SubtableView i64;
	SubtableView f64;
}

fn long? ConstTable.get_i64(&self, uint i)
{
	if (i >= self.i64.count) return OUT_OF_RANGE~;
	return (long)rd64(self.i64.record(i), 0);
}

fn double? ConstTable.get_f64(&self, uint i)
{
	if (i >= self.f64.count) return OUT_OF_RANGE~;
	return bitcast(rd64(self.f64.record(i), 0), double);
}

// ---- Stage 4 validation ---------------------------------------------------

<* STRS: OFFS[n+1] starts 0, 0 (id 0 = ""), monotonic, ends at BYTES count; caps; each string UTF-8 once. *>
fn LoadStatus decode_strings(SectionView* s, StringTable* out, Diag* d)
{
	*out = { .count = 1 };
	if (!s) return OK;
	SubtableView offs = s.sub(SUB_STRS_OFFS);
	SubtableView bytes = s.sub(SUB_STRS_BYTES);
	const uint STRS = SECTION_STRS;
	if (active(STRS_SHAPE) && offs.count < 2)
	{
		return d.fail(BUNDLE_INVALID, UI5120_STRINGS, STRS, SUB_STRS_OFFS, NONE, NONE, "OFFS needs n+1 >= 2 entries");
	}
	if (active(STRING_COUNT_CAP) && offs.count - 1 > MAX_STRINGS)
	{
		return d.fail(BUNDLE_INVALID, UI5130_CAP, STRS, SUB_STRS_OFFS, NONE, NONE, "string count over cap");
	}
	if (active(STRING_BYTES_CAP) && bytes.count > MAX_STRING_BYTES)
	{
		return d.fail(BUNDLE_INVALID, UI5130_CAP, STRS, SUB_STRS_BYTES, NONE, NONE, "string bytes over cap");
	}
	if (offs.count < 2) return OK;  // only reachable with STRS_SHAPE disabled (mutation build)
	if (active(STRS_OFFSETS) && (rd32(offs.record(0), 0) != 0 || rd32(offs.record(1), 0) != 0))
	{
		return d.fail(BUNDLE_INVALID, UI5120_STRINGS, STRS, SUB_STRS_OFFS, 0, 0, "string id 0 must be empty");
	}
	uint prev = 0;
	for (uint i = 1; i < offs.count; i++)
	{
		uint cur = rd32(offs.record(i), 0);
		if (active(STRS_OFFSETS) && (cur < prev || cur > bytes.count))
		{
			return d.fail(BUNDLE_INVALID, UI5120_STRINGS, STRS, SUB_STRS_OFFS, i, 0, "string offsets not monotonic within BYTES");
		}
		if (active(ONE_STRING_CAP) && cur - prev > MAX_ONE_STRING)
		{
			return d.fail(BUNDLE_INVALID, UI5130_CAP, STRS, SUB_STRS_OFFS, i - 1, 0, "string over 1 MiB");
		}
		if (cur >= prev && cur <= bytes.count)
		{
			char[] str = bytes.data[prev:cur - prev];
			usz bad = utf8_invalid_at(str);
			if (active(UTF8) && bad != str.len)
			{
				d.fail(BUNDLE_INVALID, UI5121_UTF8, STRS, SUB_STRS_BYTES, i - 1, NONE, "invalid UTF-8 near: ");
				usz end = bad + 16 < str.len ? bad + 16 : str.len;
				d.put_sanitized(str[bad..end - 1]);
				return BUNDLE_INVALID;
			}
		}
		prev = cur;
	}
	if (active(STRS_OFFSETS) && prev != bytes.count)
	{
		return d.fail(BUNDLE_INVALID, UI5120_STRINGS, STRS, SUB_STRS_OFFS, offs.count - 1, 0, "last offset != BYTES count");
	}
	out.count = offs.count - 1;
	out.offs = offs;
	out.bytes = bytes;
	return OK;
}

<* CNST: I64 + F64 count ≤ cap (checked add); every F64 finite. *>
fn LoadStatus decode_constants(SectionView* s, ConstTable* out, Diag* d)
{
	*out = {};
	if (!s) return OK;
	SubtableView i64 = s.sub(SUB_CNST_I64);
	SubtableView f64 = s.sub(SUB_CNST_F64);
	ulong total;
	if (active(CONSTANT_CAP) && (!add_u64(i64.count, f64.count, &total) || total > MAX_CONSTANTS))
	{
		return d.fail(BUNDLE_INVALID, UI5130_CAP, SECTION_CNST, NONE, NONE, NONE, "constant count over cap");
	}
	for (uint i = 0; i < f64.count; i++)
	{
		if (active(CONSTANT_FINITE) && !f64_bits_finite(rd64(f64.record(i), 0)))
		{
			return d.fail(BUNDLE_INVALID, UI5122_CONSTANT, SECTION_CNST, SUB_CNST_F64, i, 0, "non-finite f64 constant");
		}
	}
	out.i64 = i64;
	out.f64 = f64;
	return OK;
}
