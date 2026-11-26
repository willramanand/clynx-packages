// Ptah framework bundle: little-endian read/write, checked u64 math, byte buffer, UTF-8 and float checks, CRC.
// Framework layer (R1): std only.
module fw::bundle;
import std::hash::crc32;

excuse { WRITE_INVALID_SPEC, WRITE_TOO_LARGE, WRITE_OUT_OF_MEMORY, INVALID_UTF8, NON_FINITE, OUT_OF_RANGE }

// ---- Little-endian reads (callers prove the range first) ------------------

fn ushort rd16(char[] b, usz o) => (ushort)b[o] | (ushort)b[o + 1] << 8;
fn uint rd32(char[] b, usz o) => (uint)b[o] | (uint)b[o + 1] << 8 | (uint)b[o + 2] << 16 | (uint)b[o + 3] << 24;
fn ulong rd64(char[] b, usz o) => (ulong)rd32(b, o) | (ulong)rd32(b, o + 4) << 32;

fn void wr16(char[] b, usz o, ushort v)
{
	b[o] = (char)v;
	b[o + 1] = (char)(v >> 8);
}

fn void wr32(char[] b, usz o, uint v)
{
	for (usz i = 0; i < 4; i++) b[o + i] = (char)(v >> (8 * i));
}

fn void wr64(char[] b, usz o, ulong v)
{
	for (usz i = 0; i < 8; i++) b[o + i] = (char)(v >> (8 * i));
}

// ---- Checked u64 math ----------------------------------------------------

<* a + b into *out; false (out untouched) on u64 overflow. *>
fn bool add_u64(ulong a, ulong b, ulong* out)
{
	if (a > ulong::max - b) return false;
	*out = a + b;
	return true;
}

<* a × b into *out; false (out untouched) on u64 overflow. *>
fn bool mul_u64(ulong a, ulong b, ulong* out)
{
	if (a != 0 && b > ulong::max / a) return false;
	*out = a * b;
	return true;
}

fn bool is_aligned(ulong v, ulong a) => v % a == 0;

fn ulong align_up(ulong v, ulong a) => (v + a - 1) / a * a;

fn bool all_zero(char[] b)
{
	foreach (c : b) if (c) return false;
	return true;
}

// ---- Float bit checks ----------------------------------------------------

fn bool f64_bits_finite(ulong bits) => ((bits >> 52) & 0x7FF) != 0x7FF;
fn bool f32_bits_finite(uint bits) => ((bits >> 23) & 0xFF) != 0xFF;

// ---- UTF-8 (strict: no overlongs, no surrogates, ≤ U+10FFFF) --------------

<* Index of the first byte of the first invalid sequence, or s.len when s is valid UTF-8. *>
fn usz utf8_invalid_at(char[] s)
{
	usz i = 0;
	usz n = s.len;
	while (i < n)
	{
		char c = s[i];
		if (c < 0x80)
		{
			i++;
			continue;
		}
		usz need;
		char lo = 0x80;
		char hi = 0xBF;
		switch
		{
			case c >= 0xC2 && c <= 0xDF: need = 1;
			case c == 0xE0: need = 2; lo = 0xA0;
			case c >= 0xE1 && c <= 0xEC: need = 2;
			case c == 0xED: need = 2; hi = 0x9F;
			case c >= 0xEE && c <= 0xEF: need = 2;
			case c == 0xF0: need = 3; lo = 0x90;
			case c >= 0xF1 && c <= 0xF3: need = 3;
			case c == 0xF4: need = 3; hi = 0x8F;
			default: return i;
		}
		if (n - i - 1 < need) return i;
		char c1 = s[i + 1];
		if (c1 < lo || c1 > hi) return i;
		for (usz k = 2; k <= need; k++)
		{
			char ck = s[i + k];
			if (ck < 0x80 || ck > 0xBF) return i;
		}
		i += need + 1;
	}
	return n;
}

fn bool utf8_valid(char[] s) => utf8_invalid_at(s) == s.len;

// ---- CRC (corruption detection only; not authentication) -----------------

<* CRC-32 (IEEE, std::hash::crc32) over all bytes with the header crc32 field read as zero. Needs len ≥ 64. *>
fn uint bundle_crc(char[] bytes)
{
	Crc32 crc;
	crc.init();
	crc.update(bytes[:OFF_CRC32]);
	char[4] zero;
	crc.update(&zero);
	crc.update(bytes[OFF_CRC32 + 4..]);
	return crc.final();
}

<* Recompute and store the header CRC (writer, tools, test fixtures). Needs len ≥ 64. *>
fn void restamp_crc(char[] bytes) => wr32(bytes, OFF_CRC32, bundle_crc(bytes));

// ---- Growable byte buffer (writer side) ----------------------------------

struct ByteBuf
{
	Allocator alloc;
	char* ptr;
	usz len;
	usz cap;
	bool oom;
}

fn void ByteBuf.init(&self, Allocator allocator)
{
	*self = {};
	self.alloc = allocator;
}

fn void ByteBuf.free(&self)
{
	if (self.ptr) alloc::free(self.alloc, self.ptr);
	Allocator a = self.alloc;
	*self = {};
	self.alloc = a;
}

<* Ensure room for `extra` more bytes. Sets `oom` and returns false on overflow or allocation failure. *>
fn bool ByteBuf.reserve(&self, usz extra)
{
	if (self.oom) return false;
	if (extra > usz::max - self.len)
	{
		self.oom = true;
		return false;
	}
	usz need = self.len + extra;
	if (need <= self.cap) return true;
	usz cap = self.cap ? self.cap : 64;
	while (cap < need)
	{
		if (cap > usz::max / 2)
		{
			cap = need;
			break;
		}
		cap *= 2;
	}
	char*? grown = alloc::realloc_try(self.alloc, self.ptr, (sz)cap);
	if (catch grown)
	{
		self.oom = true;
		return false;
	}
	self.ptr = grown;
	self.cap = cap;
	return true;
}

fn void ByteBuf.put(&self, char[] data)
{
	if (!data.len || !self.reserve(data.len)) return;
	self.ptr[self.len:data.len] = data[..];
	self.len += data.len;
}

fn void ByteBuf.zeros(&self, usz n)
{
	if (!n || !self.reserve(n)) return;
	self.ptr[self.len:n] = 0;
	self.len += n;
}

fn void ByteBuf.u8(&self, char v) => self.put({ v });

fn void ByteBuf.u16(&self, ushort v)
{
	char[2] b;
	wr16(&b, 0, v);
	self.put(&b);
}

fn void ByteBuf.u32(&self, uint v)
{
	char[4] b;
	wr32(&b, 0, v);
	self.put(&b);
}

fn void ByteBuf.u64(&self, ulong v)
{
	char[8] b;
	wr64(&b, 0, v);
	self.put(&b);
}

fn void ByteBuf.align(&self, usz a)
{
	usz pad = (a - self.len % a) % a;
	self.zeros(pad);
}

fn char[] ByteBuf.view(&self) => self.ptr ? self.ptr[:self.len] : (char[]){};

<* Hand the bytes to the caller (free with alloc::free(allocator, result.ptr)); the buffer resets. *>
fn char[] ByteBuf.take(&self)
{
	if (!self.len && self.ptr) self.free();
	char[] out = self.view();
	Allocator a = self.alloc;
	*self = {};
	self.alloc = a;
	return out;
}
