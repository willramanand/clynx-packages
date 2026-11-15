// 0.2 C3-host link test: a C3 program (own stdlib copy) links the Rhift static lib and calls rhift_get_api
// through the C symbol. Both images carry C3 stdlib code; duplicates must resolve (weak_odr / comdat).
module rhift_c3host;
import std::io;

extern fn CInt rhift_get_api(uint version, void** out) @cname("rhift_get_api");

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
	io::printn("c3host: rhift_get_api stub OK via static lib");
	return 0;
}
