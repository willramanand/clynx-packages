// C3 mirror of include/rhift.h (ground truth). abi_layout.c3 (generated from the header) asserts every size, offset,
// member type and signature here; any drift is a compile error. Plus the size-first desc reader every entry uses.
module rhift;
import rhift::pal, rhift::core::bytes;

// Header constants (API_VERSION_1, MAX_DESC_SIZE, BACKEND_NONE, BUFFER_USAGE_*, MAX_BUFFER_SIZE, STATUS_*) are
// generated into abi_layout.c3 from rhift.h.
const uint BUFFER_USAGE_ALL = BUFFER_USAGE_VERTEX | BUFFER_USAGE_INDEX | BUFFER_USAGE_UNIFORM | BUFFER_USAGE_STORAGE |
	BUFFER_USAGE_INDIRECT | BUFFER_USAGE_COPY_SRC | BUFFER_USAGE_COPY_DST;

// Handle type tags (bits 48-63 of every handle).
const ushort TYPE_DEVICE = 1;
const ushort TYPE_BUFFER = 2;
const ushort TYPE_COMMAND_LIST = 3;
const ushort TYPE_QUEUE = 4;
const ushort TYPE_TEXTURE = 5;
const ushort TYPE_TEXTURE_VIEW = 6;
const ushort TYPE_PIPELINE_LAYOUT = 7;
const ushort TYPE_PIPELINE = 8;
const ushort TYPE_COMMAND_POOL = 9;
const ushort TYPE_SWAPCHAIN = 10;
const ushort TYPE_SAMPLER = 11;
const ushort TYPE_BIND_GROUP = 12;

// v1 minimum desc sizes (the M0 structs): pre-freeze tail growth keeps an older host's smaller desc valid.
const uint INSTANCE_DESC_MIN_SIZE = 40;
const uint DEVICE_DESC_MIN_SIZE = 24;
const uint BUFFER_DESC_MIN_SIZE = 16;
const uint TEXTURE_DESC_MIN_SIZE = 64;   // H0c: clear_* tail after it
const uint TEXTURE_FLAGS_ALL = TEXTURE_FLAG_CLEAR_VALUE;  // 0x1 / 0x2 reserved (F6)
const uint TEXTURE_USAGE_ALL = TEXTURE_USAGE_SAMPLED | TEXTURE_USAGE_COLOR_ATTACHMENT | TEXTURE_USAGE_COPY_SRC |
	TEXTURE_USAGE_COPY_DST;
const uint FORMAT_LAST = FORMAT_RGBA32_FLOAT;  // formats 1..FORMAT_LAST are known
const uint INSTANCE_FLAGS_ALL = INSTANCE_FLAG_DEBUG | INSTANCE_FLAG_GPU_VALIDATION | INSTANCE_FLAG_GPU_CRASH_INFO |
	INSTANCE_FLAG_TEST_HOOKS | INSTANCE_FLAG_SYNC_VALIDATION;
const uint DEVICE_FLAGS_ALL = DEVICE_FLAG_LEGACY_BARRIERS;  // 0x1 NO_ROBUST reserved (F17): UNSUPPORTED
const uint INSTANCE_FLAGS_NEED_DEBUG = INSTANCE_FLAG_GPU_VALIDATION | INSTANCE_FLAG_SYNC_VALIDATION;  // else INVALID_ARG (H0e)
const uint SUBMIT_FLAGS_ALL = SUBMIT_FLAG_TEST_HOLD;
const uint ACCESS_BITS_ALL = ACCESS_BIT_HOST_READ * 2 - 1;  // ACCESS_BIT_* are contiguous from bit 0
const uint STAGES_ALL = STAGE_VERTEX | STAGE_FRAGMENT | STAGE_COMPUTE;

alias LogFn = fn void(void* user, uint level, char* msg, usz len);

struct Device { ulong v; }
struct Buffer { ulong v; }
struct CommandList { ulong v; }
struct Queue { ulong v; }
struct Fence { ulong v; }
struct Swapchain { ulong v; }
struct Texture { ulong v; }
struct TextureView { ulong v; }
struct PipelineLayout { ulong v; }
struct Pipeline { ulong v; }
struct CommandPool { ulong v; }
struct Sampler { ulong v; }
struct BindGroup { ulong v; }

struct InstanceDesc
{
	uint size;
	uint flags;
	uint backend;
	uint max_objects;
	pal::AllocFn alloc_fn;
	pal::FreeFn free_fn;
	void* alloc_user;
	LogFn log_fn;
	void* log_user;
}

struct AdapterInfo
{
	uint size;
	uint type;
	uint vendor_id;
	uint device_id;
	ulong driver_version;
	ulong vram_bytes;
	char[8] luid;
	uint luid_valid;
	uint flags;
	char[128] name;
	char[16] uuid;
	uint uuid_valid;
	uint reserved1;
}

struct DeviceDesc
{
	uint size;
	uint flags;
	ulong features;
	uint frames_in_flight;
	uint reserved0;
	uint adapter_index;
	uint mode;
	uint memory_strategy;
	uint reserved1;
	uint descriptor_capacity;
	uint sampler_capacity;
}

struct DeviceCaps
{
	uint size;
	uint max_texture_2d;
	uint max_push_bytes;
	uint uniform_offset_align;
	uint copy_row_pitch_align;
	uint copy_offset_align;
	uint max_color_attachments;
	uint storage_offset_align;
	uint flags;
	uint max_dynamic_uniform_buffers;
	uint max_memory_allocations;
	uint descriptor_capacity;
	uint sampler_capacity;
	uint max_pool_lists;
	uint max_list_objects;
	uint reserved0;
}

struct BufferDesc
{
	uint size;
	uint usage;
	ulong byte_size;
	uint memory;
	uint flags;
}

struct TextureDesc
{
	uint size;
	uint flags;
	uint dim;
	uint format;
	uint usage;
	uint width;
	uint height;
	uint depth_or_layers;
	uint mip_count;
	uint sample_count;
	uint memory;
	uint reserved0;
	uint[4] view_formats;
	float[4] clear_color;
	float clear_depth;
	uint clear_stencil;
}

struct TextureViewDesc
{
	uint size;
	uint flags;
	uint format;
	uint mip_base;
	uint mip_count;
	uint reserved0;
}

struct CommandPoolDesc
{
	uint size;
	uint flags;
	uint queue_type;
	uint max_lists;
	uint max_list_objects;
}

struct CommandListDesc
{
	uint size;
	uint flags;
}

struct FenceOp
{
	Fence fence;
	ulong value;
	uint stages;
	uint reserved0;
}

struct SubmitDesc
{
	uint size;
	uint flags;
	CommandList* lists;
	FenceOp* waits;
	FenceOp* signals;
	Swapchain* swapchains;
	uint list_count;
	uint wait_count;
	uint signal_count;
	uint swapchain_count;
}

struct LayoutBinding
{
	uint binding;
	uint kind;
	uint flags;
	uint shape;
	uint texel;
	uint texel_components;
	uint access;
	uint stride;
	uint filter;
	uint address;
	uint format;
	uint compare;
	uint max_anisotropy;
	uint count;
	uint stages;
	uint reserved0;
}

struct LayoutSet
{
	uint set;
	uint binding_count;
	LayoutBinding* bindings;
	uint flags;
	uint reserved0;
}

struct PushConstantsDesc
{
	uint size;
	uint d3d_space;
	uint d3d_register;
	uint reserved0;
}

struct PipelineLayoutDesc
{
	uint size;
	uint flags;
	PushConstantsDesc* push;
	LayoutSet* sets;
	uint set_count;
	uint reserved0;
}

struct SamplerDesc
{
	uint size;
	uint flags;
	uint mag_filter;
	uint min_filter;
	uint mip_filter;
	uint address_u;
	uint address_v;
	uint address_w;
}

struct BindEntry
{
	uint binding;
	uint array_index;
	ulong handle;
	ulong offset;
	ulong range;
	uint reserved0;
	uint reserved1;
}

struct BindGroupDesc
{
	uint size;
	uint flags;
	PipelineLayout layout;
	uint set;
	uint entry_count;
	BindEntry* entries;
	ulong reserved0;
}

struct ShaderBlob
{
	void* bytes;
	ulong byte_size;
	char* entry;
}

struct VertexStream
{
	uint stride;
	uint per_instance;
	uint reserved0;
}

struct VertexAttr
{
	uint location;
	uint semantic_index;
	char* semantic;
	uint format;
	uint offset;
	uint stream;
	uint reserved0;
}

struct ColorTarget
{
	uint format;
	uint blend;
	uint src_color;
	uint dst_color;
	uint color_op;
	uint src_alpha;
	uint dst_alpha;
	uint alpha_op;
	uint write_disable;
	uint reserved0;
}

struct GraphicsPipelineDesc
{
	uint size;
	uint flags;
	PipelineLayout layout;
	ShaderBlob vertex;
	ShaderBlob fragment;
	VertexStream* streams;
	VertexAttr* attrs;
	uint stream_count;
	uint attr_count;
	uint topology;
	uint cull_mode;
	uint front_face;
	uint fill_mode;
	uint color_count;
	uint depth_format;
	ColorTarget[8] colors;
	uint sample_count;
	uint reserved0;
}

struct Rect2D
{
	uint x;
	uint y;
	uint width;
	uint height;
}

struct Viewport
{
	float x;
	float y;
	float width;
	float height;
	float min_depth;
	float max_depth;
}

struct BufferTextureCopy
{
	uint size;
	uint flags;
	Texture texture;
	uint mip;
	uint layer_base;
	uint layer_count;
	uint aspect;
	uint x;
	uint y;
	uint z;
	uint width;
	uint height;
	uint depth;
	Buffer buffer;
	ulong offset;
	uint row_pitch;
	uint rows_per_layer;
}

struct ColorAttachment
{
	TextureView view;
	uint load_op;
	uint store_op;
	float[4] clear;
	uint reserved0;
	uint reserved1;
}

struct RenderingDesc
{
	uint size;
	uint flags;
	Rect2D area;
	ColorAttachment* colors;
	uint color_count;
	uint reserved0;
}

struct Barrier
{
	uint kind;
	uint flags;
	ulong handle;
	uint mip_base;
	uint mip_count;
	uint layer_base;
	uint layer_count;
	uint access_before;
	uint access_after;
	uint stages_before;
	uint stages_after;
	uint aspect;
	uint split_id;
	ushort queue_before;
	ushort queue_after;
	uint reserved0;
}

struct NativeWindow
{
	uint kind;
	uint reserved0;
	void* display;
	void* window;
	ulong window_id;
	ulong reserved1;
}

struct SwapchainDesc
{
	uint size;
	uint flags;
	NativeWindow window;
	uint width;
	uint height;
	uint format;
	uint view_format;
	uint[4] view_formats;
	uint usage;
	uint image_count;
	uint alpha;
	uint present_mode;
	uint composition;
	uint max_latency;
}

struct SwapchainImage
{
	uint size;
	uint index;
	Texture texture;
	TextureView view;
	ulong wait_ns;
	uint flags;
	uint image_count;
}

alias StatusNameFn = fn int(int status, char** out);
alias InstanceCreateFn = fn int(InstanceDesc* desc, Instance** out);
alias InstanceDestroyFn = fn int(Instance* instance);
alias DeviceCreateFn = fn int(Instance* instance, DeviceDesc* desc, Device* out);
alias DeviceDestroyFn = fn int(Instance* instance, Device device);
alias BufferCreateFn = fn int(Instance* instance, Device device, BufferDesc* desc, Buffer* out);
alias BufferDestroyFn = fn int(Instance* instance, Device device, Buffer buffer);
alias BufferByteSizeFn = fn int(Instance* instance, Device device, Buffer buffer, ulong* out);
alias CommandListBeginFn = fn int(Instance* instance, CommandPool pool, CommandListDesc* desc, CommandList* out);
alias CommandListEndFn = fn int(Instance* instance, CommandList list);
alias CommandListDestroyFn = fn int(Instance* instance, Device device, CommandList list);
alias AdapterCountFn = fn int(Instance* instance, uint* out);
alias AdapterInfoFn = fn int(Instance* instance, uint index, AdapterInfo* out);
alias DeviceCapsFn = fn int(Instance* instance, Device device, DeviceCaps* out);
alias DeviceQueueFn = fn int(Instance* instance, Device device, uint type, uint index, Queue* out);
alias QueueSubmitFn = fn int(Instance* instance, Queue queue, SubmitDesc* desc, ulong* out_serial);
alias QueueSerialCompletedFn = fn int(Instance* instance, Device device, Queue queue, ulong* out);
alias QueueWaitFn = fn int(Instance* instance, Device device, Queue queue, ulong serial, ulong timeout_ns);
alias DeviceWaitIdleFn = fn int(Instance* instance, Device device);
alias BufferMapFn = fn int(Instance* instance, Device device, Buffer buffer, void** out);
alias BufferWriteFn = fn int(Instance* instance, Device device, Buffer buffer, ulong offset, void* bytes, ulong byte_count);
alias TextureCreateFn = fn int(Instance* instance, Device device, TextureDesc* desc, Texture* out);
alias TextureDestroyFn = fn int(Instance* instance, Device device, Texture texture);
alias TextureViewCreateFn = fn int(Instance* instance, Device device, Texture texture, TextureViewDesc* desc, TextureView* out);
alias TextureViewDestroyFn = fn int(Instance* instance, Device device, TextureView view);
alias PipelineLayoutCreateFn = fn int(Instance* instance, Device device, PipelineLayoutDesc* desc, PipelineLayout* out);
alias PipelineLayoutDestroyFn = fn int(Instance* instance, Device device, PipelineLayout layout);
alias GraphicsPipelineCreateFn = fn int(Instance* instance, Device device, GraphicsPipelineDesc* desc, Pipeline* out);
alias PipelineDestroyFn = fn int(Instance* instance, Device device, Pipeline pipeline);
alias CommandPoolCreateFn = fn int(Instance* instance, Device device, CommandPoolDesc* desc, CommandPool* out);
alias CommandPoolDestroyFn = fn int(Instance* instance, Device device, CommandPool pool);
alias CmdBeginRenderingFn = fn int(Instance* instance, CommandList list, RenderingDesc* desc);
alias CmdEndRenderingFn = fn int(Instance* instance, CommandList list);
alias CmdSetPipelineFn = fn int(Instance* instance, CommandList list, Pipeline pipeline);
alias CmdSetViewportFn = fn int(Instance* instance, CommandList list, Viewport* viewport);
alias CmdSetScissorFn = fn int(Instance* instance, CommandList list, Rect2D* scissor);
alias CmdBindVertexBuffersFn = fn int(Instance* instance, CommandList list, uint first, uint count, Buffer* buffers, ulong* offsets);
alias CmdPushConstantsFn = fn int(Instance* instance, CommandList list, uint offset, uint size, void* bytes);
alias CmdDrawFn = fn int(Instance* instance, CommandList list, uint vertex_count, uint instance_count, uint first_vertex, uint first_instance);
alias CmdCopyTextureToBufferFn = fn int(Instance* instance, CommandList list, BufferTextureCopy* copy);
alias CmdBarrierFn = fn int(Instance* instance, CommandList list, Barrier* barriers, uint count);
alias SwapchainCreateFn = fn int(Instance* instance, Device device, Queue queue, SwapchainDesc* desc, Swapchain* out);
alias SwapchainDestroyFn = fn int(Instance* instance, Device device, Swapchain swapchain);
alias SwapchainAcquireFn = fn int(Instance* instance, Device device, Swapchain swapchain, ulong timeout_ns, SwapchainImage* out);
alias SwapchainPresentFn = fn int(Instance* instance, Device device, Swapchain swapchain);
alias SwapchainResizeFn = fn int(Instance* instance, Device device, Swapchain swapchain, uint width, uint height);
alias SwapchainWaitHandleFn = fn int(Instance* instance, Device device, Swapchain swapchain, ulong* out);
alias SamplerCreateFn = fn int(Instance* instance, Device device, SamplerDesc* desc, Sampler* out);
alias SamplerDestroyFn = fn int(Instance* instance, Device device, Sampler sampler);
alias BindGroupCreateFn = fn int(Instance* instance, Device device, BindGroupDesc* desc, BindGroup* out);
alias BindGroupDestroyFn = fn int(Instance* instance, Device device, BindGroup group);
alias CmdBindGroupFn = fn int(Instance* instance, CommandList list, uint set, BindGroup group, uint dynamic_offset_count, uint* dynamic_offsets);
alias CmdCopyBufferToTextureFn = fn int(Instance* instance, CommandList list, BufferTextureCopy* copy);
alias CmdCopyBufferFn = fn int(Instance* instance, CommandList list, Buffer src, ulong src_offset, Buffer dst, ulong dst_offset, ulong size);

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
	AdapterCountFn adapter_count;
	AdapterInfoFn adapter_info;
	DeviceCapsFn device_caps;
	DeviceQueueFn device_queue;
	QueueSubmitFn queue_submit;
	QueueSerialCompletedFn queue_serial_completed;
	QueueWaitFn queue_wait;
	DeviceWaitIdleFn device_wait_idle;
	BufferMapFn buffer_map;
	BufferWriteFn buffer_write;
	TextureCreateFn texture_create;
	TextureDestroyFn texture_destroy;
	TextureViewCreateFn texture_view_create;
	TextureViewDestroyFn texture_view_destroy;
	PipelineLayoutCreateFn pipeline_layout_create;
	PipelineLayoutDestroyFn pipeline_layout_destroy;
	GraphicsPipelineCreateFn graphics_pipeline_create;
	PipelineDestroyFn pipeline_destroy;
	CommandPoolCreateFn command_pool_create;
	CommandPoolDestroyFn command_pool_destroy;
	CmdBeginRenderingFn cmd_begin_rendering;
	CmdEndRenderingFn cmd_end_rendering;
	CmdSetPipelineFn cmd_set_pipeline;
	CmdSetViewportFn cmd_set_viewport;
	CmdSetScissorFn cmd_set_scissor;
	CmdBindVertexBuffersFn cmd_bind_vertex_buffers;
	CmdPushConstantsFn cmd_push_constants;
	CmdDrawFn cmd_draw;
	CmdCopyTextureToBufferFn cmd_copy_texture_to_buffer;
	CmdBarrierFn cmd_barrier;
	SwapchainCreateFn swapchain_create;
	SwapchainDestroyFn swapchain_destroy;
	SwapchainAcquireFn swapchain_acquire;
	SwapchainPresentFn swapchain_present;
	SwapchainResizeFn swapchain_resize;
	SwapchainWaitHandleFn swapchain_wait_handle;
	SamplerCreateFn sampler_create;
	SamplerDestroyFn sampler_destroy;
	BindGroupCreateFn bind_group_create;
	BindGroupDestroyFn bind_group_destroy;
	CmdBindGroupFn cmd_bind_group;
	CmdCopyBufferToTextureFn cmd_copy_buffer_to_texture;
	CmdCopyBufferFn cmd_copy_buffer;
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
	.adapter_count = &adapter_count,
	.adapter_info = &adapter_info,
	.device_caps = &device_caps,
	.device_queue = &device_queue,
	.queue_submit = &queue_submit,
	.queue_serial_completed = &queue_serial_completed,
	.queue_wait = &queue_wait,
	.device_wait_idle = &device_wait_idle,
	.buffer_map = &buffer_map,
	.buffer_write = &buffer_write,
	.texture_create = &texture_create,
	.texture_destroy = &texture_destroy,
	.texture_view_create = &texture_view_create,
	.texture_view_destroy = &texture_view_destroy,
	.pipeline_layout_create = &pipeline_layout_create,
	.pipeline_layout_destroy = &pipeline_layout_destroy,
	.graphics_pipeline_create = &graphics_pipeline_create,
	.pipeline_destroy = &pipeline_destroy,
	.command_pool_create = &command_pool_create,
	.command_pool_destroy = &command_pool_destroy,
	.cmd_begin_rendering = &cmd_begin_rendering,
	.cmd_end_rendering = &cmd_end_rendering,
	.cmd_set_pipeline = &cmd_set_pipeline,
	.cmd_set_viewport = &cmd_set_viewport,
	.cmd_set_scissor = &cmd_set_scissor,
	.cmd_bind_vertex_buffers = &cmd_bind_vertex_buffers,
	.cmd_push_constants = &cmd_push_constants,
	.cmd_draw = &cmd_draw,
	.cmd_copy_texture_to_buffer = &cmd_copy_texture_to_buffer,
	.cmd_barrier = &cmd_barrier,
	.swapchain_create = &swapchain_create,
	.swapchain_destroy = &swapchain_destroy,
	.swapchain_acquire = &swapchain_acquire,
	.swapchain_present = &swapchain_present,
	.swapchain_resize = &swapchain_resize,
	.swapchain_wait_handle = &swapchain_wait_handle,
	.sampler_create = &sampler_create,
	.sampler_destroy = &sampler_destroy,
	.bind_group_create = &bind_group_create,
	.bind_group_destroy = &bind_group_destroy,
	.cmd_bind_group = &cmd_bind_group,
	.cmd_copy_buffer_to_texture = &cmd_copy_buffer_to_texture,
	.cmd_copy_buffer = &cmd_copy_buffer,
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
	uint size = bytes::load_u32_le(src);  // host desc: any alignment (copied below, never read in place)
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

<*
 Sized out struct, step 1 (before any other check, so every later failure leaves it zeroed): `dst` starts with the
 host's `uint size`; size < 4 or > MAX_DESC_SIZE → INVALID_ARG (nothing written). Else bytes [4, size) are zeroed
 and `*host_size` = size.
*>
fn int out_begin(void* dst, uint* host_size)
{
	*host_size = 0;
	if (!dst) return STATUS_INVALID_ARG;
	uint size = bytes::load_u32_le(dst);
	if (size < uint::size || size > MAX_DESC_SIZE) return STATUS_INVALID_ARG;
	pal::mem_set((char*)dst + uint::size, 0, size - uint::size);
	*host_size = size;
	return STATUS_OK;
}

<*
 Sized out struct, step 2: copy bytes [4, min(host_size, known_size)) of the library's struct `src`. The host's `size`
 field stays as the host set it; a larger host struct keeps its zeroed tail.
*>
fn void out_finish(void* dst, uint host_size, void* src, uint known_size)
{
	uint n = host_size < known_size ? host_size : known_size;
	if (n > uint::size) pal::mem_copy((char*)dst + uint::size, (char*)src + uint::size, n - uint::size);
}
