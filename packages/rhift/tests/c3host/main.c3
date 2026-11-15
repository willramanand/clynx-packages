// C3-host link test: a C3 program with its own stdlib links a no-stdlib Rhift static lib and calls it through
// the C symbols only. Gate links rhift_nostd.lib (src/** + tests/nostd/checks.c3: the whole PAL) so a symbol
// clash between Rhift and the host's stdlib / CRT (memcpy, main, panic, ...) is a link error here.
module rhift_c3host;
import std::io;

extern fn CInt rhift_get_api(uint version, void** out) @cname("rhift_get_api");
extern fn uint rhift_nostd_selftest() @cname("rhift_nostd_selftest");

// RhiftStatus values (m0-foundation.md §Step 0.3); deliberately not imported from rhift: the host sees only C.
const CInt STATUS_INVALID_ARG = 1;
const CInt STATUS_UNSUPPORTED = 6;

fn int main()
{
	void* table = (void*)(uptr)1;
	CInt status = rhift_get_api(1, &table);
	if (status != STATUS_UNSUPPORTED || table != null)
	{
		io::eprintfn("rhift_get_api(1): status=%d table=%p (want UNSUPPORTED, null)", status, table);
		return 1;
	}
	if (rhift_get_api(1, null) != STATUS_INVALID_ARG)
	{
		io::eprintn("rhift_get_api(1, null) != INVALID_ARG");
		return 2;
	}
	uint failed = rhift_nostd_selftest();
	if (failed)
	{
		io::eprintfn("rhift_nostd_selftest: %d failed", failed);
		return 3;
	}
	io::printn("c3host: rhift_get_api stub + no-stdlib selftest OK via static lib");
	return 0;
}
