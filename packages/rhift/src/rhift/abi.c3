// C3 mirror of include/rhift.h (ground truth). abi_layout.c3 (generated from the header) asserts every size, offset,
// member type and signature here; any drift is a compile error. Plus the size-first desc reader every entry uses.
module rhift;
import rhift::pal;

// Header constants (API_VERSION_1, MAX_DESC_SIZE, BACKEND_NONE, BUFFER_USAGE_*, MAX_BUFFER_SIZE, STATUS_*) are
// generated into abi_layout.c3 from rhift.h.
const uint BUFFER_USAGE_ALL = BUFFER_USAGE_VERTEX | BUFFER_USAGE_INDEX | BUFFER_USAGE_UNIFORM | BUFFER_USAGE_STORAGE |
	BUFFER_USAGE_INDIRECT | BUFFER_USAGE_COPY_SRC | BUFFER_USAGE_COPY_DST;

// Handle type tags (bits 48-63 of every handle).
const ushort TYPE_DEVICE = 1;
const ushort TYPE_BUFFER = 2;
const ushort TYPE_COMMAND_LIST = 3;

struct Device { ulong v; }
struct Buffer { ulong v; }
struct CommandList { ulong v; }

struct InstanceDesc
{
	uint size;
	uint flags;
	uint backend;
	uint max_objects;
	pal::AllocFn alloc_fn;
	pal::FreeFn free_fn;
	void* alloc_user;
}

struct DeviceDesc
{
	uint size;
	uint flags;
	ulong features;
	uint frames_in_flight;
	uint reserved0;
}

struct BufferDesc
{
	uint size;
	uint usage;
	ulong byte_size;
}

struct CommandListDesc
{
	uint size;
	uint flags;
}

alias StatusNameFn = fn int(int status, char** out);
alias InstanceCreateFn = fn int(InstanceDesc* desc, Instance** out);
alias InstanceDestroyFn = fn int(Instance* instance);
alias DeviceCreateFn = fn int(Instance* instance, DeviceDesc* desc, Device* out);
alias DeviceDestroyFn = fn int(Instance* instance, Device device);
alias BufferCreateFn = fn int(Instance* instance, Device device, BufferDesc* desc, Buffer* out);
alias BufferDestroyFn = fn int(Instance* instance, Device device, Buffer buffer);
alias BufferByteSizeFn = fn int(Instance* instance, Device device, Buffer buffer, ulong* out);
alias CommandListBeginFn = fn int(Instance* instance, Device device, CommandListDesc* desc, CommandList* out);
alias CommandListEndFn = fn int(Instance* instance, CommandList list);
alias CommandListDestroyFn = fn int(Instance* instance, Device device, CommandList list);

struct ApiV1
{
	uint size;
	uint version;
	StatusNameFn status_name;
	InstanceCreateFn instance_create;
	InstanceDestroyFn instance_destroy;
	DeviceCreateFn device_create;
	DeviceDestroyFn device_destroy;
	BufferCreateFn buffer_create;
	BufferDestroyFn buffer_destroy;
	BufferByteSizeFn buffer_byte_size;
	CommandListBeginFn command_list_begin;
	CommandListEndFn command_list_end;
	CommandListDestroyFn command_list_destroy;
}

ApiV1 api_v1 @private = {
	.size = ApiV1::size,
	.version = API_VERSION_1,
	.status_name = &status_name,
	.instance_create = &instance_create,
	.instance_destroy = &instance_destroy,
	.device_create = &device_create,
	.device_destroy = &device_destroy,
	.buffer_create = &buffer_create,
	.buffer_destroy = &buffer_destroy,
	.buffer_byte_size = &buffer_byte_size,
	.command_list_begin = &command_list_begin,
	.command_list_end = &command_list_end,
	.command_list_destroy = &command_list_destroy,
};

<*
 C entry point: `*out` = the table for `version`, or null + UNSUPPORTED. Null out → INVALID_ARG.
*>
fn int get_api(uint version, ApiV1** out) @export("rhift_get_api")
{
	if (!out) return STATUS_INVALID_ARG;
	*out = null;
	if (version != API_VERSION_1) return STATUS_UNSUPPORTED;
	*out = &api_v1;
	return STATUS_OK;
}

<*
 Size-first desc read: `src` starts with `uint size`. size < min_size or > MAX_DESC_SIZE → INVALID_ARG. `dst`
 (known_size bytes) = zero-filled copy of the first min(size, known_size) bytes; a tail past known_size must be all
 zero (fields this library does not know) else UNSUPPORTED. `min_size` <= known_size: older hosts may send less.
*>
fn int read_desc(void* src, uint min_size, uint known_size, void* dst)
{
	if (!src) return STATUS_INVALID_ARG;
	uint size = *(uint*)src;
	if (size < min_size || size < uint::size || size > MAX_DESC_SIZE) return STATUS_INVALID_ARG;
	pal::mem_set(dst, 0, known_size);
	pal::mem_copy(dst, src, size < known_size ? size : known_size);
	char* bytes = src;
	for (uint i = known_size; i < size; i++)
	{
		if (bytes[i]) return STATUS_UNSUPPORTED;
	}
	return STATUS_OK;
}
