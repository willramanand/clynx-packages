// Diagnostics sink (RhiftInstanceDesc.log_fn): one bounded, NUL-terminated line per call. Backends log through the
// instance's Log; a missing log_fn makes every call a no-op. Lines carry Rhift / API object names only.
module rhift;
import rhift::pal;

struct Log
{
	LogFn sink;
	void* user;
}

<*
 Emit `text` at `level` (LOG_*). Longer than MAX_LOG_BYTES - 1 → truncated on a UTF-8 code point boundary.
*>
fn void Log.line(&self, uint level, char[] text)
{
	if (!self.sink) return;
	char[MAX_LOG_BYTES] buf;
	usz n = text.len;
	if (n > MAX_LOG_BYTES - 1)
	{
		n = MAX_LOG_BYTES - 1;
		while (n && (text[n] & 0xC0) == 0x80) n--;  // never split a multi-byte sequence
	}
	pal::mem_copy(&buf, text.ptr, n);
	buf[n] = 0;
	self.sink(self.user, level, &buf, n);
}
