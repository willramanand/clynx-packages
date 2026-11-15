// C3 mirror of include/rhift.h (ground truth). Same layout numbers as the header's _Static_asserts; any drift is a
// compile error on one side. Plus the size-first desc reader every entry uses.
module rhift;
import rhift::pal;

const uint API_VERSION_1 = 1;
const uint MAX_DESC_SIZE = 4096;
const uint BACKEND_NONE = 1;

const uint BUFFER_USAGE_ALL = 0x7F;  // VERTEX | INDEX | UNIFORM | STORAGE | INDIRECT | COPY_SRC | COPY_DST
const ulong MAX_BUFFER_SIZE = 1UL << 40;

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

// Layout pins: same literals as include/rhift.h.
$assert Device::size == 8 && Buffer::size == 8 && CommandList::size == 8;
$assert InstanceDesc::size == 40;
$assert $reflect(InstanceDesc.max_objects).offset == 12;
$assert $reflect(InstanceDesc.alloc_fn).offset == 16;
$assert $reflect(InstanceDesc.free_fn).offset == 24;
$assert $reflect(InstanceDesc.alloc_user).offset == 32;
$assert DeviceDesc::size == 24;
$assert $reflect(DeviceDesc.features).offset == 8;
$assert $reflect(DeviceDesc.frames_in_flight).offset == 16;
$assert $reflect(DeviceDesc.reserved0).offset == 20;
$assert BufferDesc::size == 16;
$assert $reflect(BufferDesc.byte_size).offset == 8;
$assert CommandListDesc::size == 8;
$assert $reflect(ApiV1.status_name).offset == 8;
$assert $reflect(ApiV1.command_list_destroy).offset == 8 + 10 * 8;
$assert ApiV1::size == 8 + 11 * 8;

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
