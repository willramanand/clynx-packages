// Bounded text building without allocation (panic + diagnostics paths). Truncates, never overflows.
module rhift::core::text;

const usz TEXT_CAPACITY = 512;

struct TextBuf
{
	char[TEXT_CAPACITY] data;
	usz len;
	bool truncated;
}

fn char[] TextBuf.view(&self) @inline => self.data[:self.len];

fn void TextBuf.put(&self, char[] s)
{
	usz room = TEXT_CAPACITY - self.len;
	usz n = s.len;
	if (n > room)
	{
		n = room;
		self.truncated = true;
	}
	for (usz i = 0; i < n; i++) self.data[self.len + i] = s[i];
	self.len += n;
}

fn void TextBuf.put_char(&self, char c) => self.put((&c)[:1]);

// base outside 2 .. 16 prints "?" (explicit check, H.2e: a contract traps in safe builds, vanishes under --safe=no).
fn void TextBuf.put_uint(&self, ulong v, uint base = 10)
{
	if (base < 2 || base > 16)
	{
		self.put("?");
		return;
	}
	char[64] digits;
	usz n = 0;
	do
	{
		digits[63 - n] = "0123456789abcdef"[v % base];
		v /= base;
		n++;
	} while (v);
	self.put(digits[64 - n..]);
}

fn void TextBuf.put_int(&self, long v)
{
	if (v < 0)
	{
		self.put("-");
		self.put_uint((ulong)0 - (ulong)v);
		return;
	}
	self.put_uint((ulong)v);
}

fn void TextBuf.put_hex(&self, ulong v)
{
	self.put("0x");
	self.put_uint(v, 16);
}

<*
 UTF-16 (up to the first NUL or src.len units) → UTF-8 in `dst`, always NUL-terminated (dst.len >= 1), truncated on a
 code point boundary. An unpaired surrogate becomes U+FFFD. Returns the bytes written before the NUL (0 if dst is
 empty: nothing written).
*>
fn usz utf16_to_utf8(ushort[] src, char[] dst)
{
	if (!dst.len) return 0;
	usz n = 0;
	usz room = dst.len - 1;
	for (usz i = 0; i < src.len && src[i]; i++)
	{
		uint c = src[i];
		if (c >= 0xD800 && c <= 0xDBFF && i + 1 < src.len && src[i + 1] >= 0xDC00 && src[i + 1] <= 0xDFFF)
		{
			c = 0x10000 + ((c - 0xD800) << 10) + (src[i + 1] - 0xDC00);
			i++;
		}
		else if (c >= 0xD800 && c <= 0xDFFF)
		{
			c = 0xFFFD;
		}
		char[4] b;
		usz len;
		switch
		{
			case c < 0x80:
				b[0] = (char)c;
				len = 1;
			case c < 0x800:
				b[0] = (char)(0xC0 | c >> 6);
				b[1] = (char)(0x80 | (c & 0x3F));
				len = 2;
			case c < 0x10000:
				b[0] = (char)(0xE0 | c >> 12);
				b[1] = (char)(0x80 | (c >> 6 & 0x3F));
				b[2] = (char)(0x80 | (c & 0x3F));
				len = 3;
			default:
				b[0] = (char)(0xF0 | c >> 18);
				b[1] = (char)(0x80 | (c >> 12 & 0x3F));
				b[2] = (char)(0x80 | (c >> 6 & 0x3F));
				b[3] = (char)(0x80 | (c & 0x3F));
				len = 4;
		}
		if (len > room - n) break;
		for (usz k = 0; k < len; k++) dst[n + k] = b[k];
		n += len;
	}
	dst[n] = 0;
	return n;
}
