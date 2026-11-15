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

<*
 @require base >= 2 && base <= 16
*>
fn void TextBuf.put_uint(&self, ulong v, uint base = 10)
{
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
