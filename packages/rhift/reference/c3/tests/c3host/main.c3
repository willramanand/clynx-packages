// C3-host link test: a C3 program with its own stdlib links a no-stdlib Rhift static lib and calls it through
// the C symbols only. Gate links rhift_nostd.lib (src/** + tests/nostd/checks.c3: the whole PAL) so a symbol
// clash between Rhift and the host's stdlib / CRT (memcpy, main, panic, ...) is a link error here.
module rhift_c3host;
import std::io;

// Host-side mirror of the rhift.h pieces used here; deliberately not imported from rhift: the host sees only C.
struct InstanceDesc
{
	uint size;
	uint flags;
	uint backend;
	uint max_objects;
	void* alloc_fn;
	void* free_fn;
	void* alloc_user;
}
alias InstanceCreateFn = fn CInt(InstanceDesc* desc, void** out);
alias InstanceDestroyFn = fn CInt(void* instance);
struct ApiPrefix  // RhiftApiV1 up to instance_destroy (the table only grows at its end)
{
	uint size;
	uint version;
	void* status_name;
	InstanceCreateFn instance_create;
	InstanceDestroyFn instance_destroy;
}

extern fn CInt rhift_get_api(uint version, ApiPrefix** out) @cname("rhift_get_api");
extern fn uint rhift_nostd_selftest() @cname("rhift_nostd_selftest");

const CInt STATUS_OK = 0;
const CInt STATUS_INVALID_ARG = 1;
const CInt STATUS_UNSUPPORTED = 6;

fn int main()
{
	ApiPrefix* table = (ApiPrefix*)(uptr)1;
	if (rhift_get_api(2, &table) != STATUS_UNSUPPORTED || table != null)
	{
		io::eprintn("rhift_get_api(2) != UNSUPPORTED + null");
		return 1;
	}
	if (rhift_get_api(1, null) != STATUS_INVALID_ARG)
	{
		io::eprintn("rhift_get_api(1, null) != INVALID_ARG");
		return 2;
	}
	if (rhift_get_api(1, &table) != STATUS_OK || !table || table.version != 1)
	{
		io::eprintn("rhift_get_api(1) != OK + v1 table");
		return 3;
	}
	InstanceDesc desc = { .size = InstanceDesc::size, .backend = 1 };
	void* inst;
	if (table.instance_create(&desc, &inst) != STATUS_OK || table.instance_destroy(inst) != STATUS_OK)
	{
		io::eprintn("instance create / destroy through the table failed");
		return 4;
	}
	uint failed = rhift_nostd_selftest();
	if (failed)
	{
		io::eprintfn("rhift_nostd_selftest: %d failed", failed);
		return 5;
	}
	io::printn("c3host: rhift_get_api table + instance round trip + no-stdlib selftest OK via static lib");
	return 0;
}
