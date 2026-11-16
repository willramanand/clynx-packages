// Vulkan command lists (VK-1.8, mirror of D3D12 1.8 P): one VkCommandPool + one primary VkCommandBuffer per core list
// entry (= the D3D12 allocator + list pair), so an entry is reset (vkResetCommandPool) only when its own submission
// completed (the core picks it) and every pool is touched by one thread at a time (the core's pool thread, or teardown
// under the instance mutex). Begun at create / reset (ONE_TIME_SUBMIT: each recording is submitted once);
// command_list_end = vkEndCommandBuffer (its VkResult surfaces there). Recording calls are void: the core validated
// everything first. Dynamic rendering = vkCmdBeginRendering (load / store ops 1:1, clear = load op CLEAR; image layout
// COLOR_ATTACHMENT_OPTIMAL = the barrier table's COLOR_ATTACHMENT layout) + viewport and scissor set to the area.
// Viewport (VK-1.7 convention): the ABI is D3D (NDC y up) → a negative-height viewport (y = top + h, height = -h),
// so clip → framebuffer mapping equals D3D12's. Vertex buffers are (re)bound at the draw (core vb_dirty); strides
// live in the pipeline. Each pool counts in live_children (its buffer is freed with it).
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::backend::vulkan::gen;

struct NativeList
{
	NativeDevice* dev;
	gen::VkCommandPool pool;
	gen::VkCommandBuffer cb;
	bool open;  // recording (vkBeginCommandBuffer done, vkEndCommandBuffer not yet)
}

fn int list_create(void* native_device, uint queue_type, void** out)
{
	*out = null;
	NativeDevice* d = native_device;
	if (queue_type != rhift::QUEUE_GRAPHICS) return rhift::STATUS_UNSUPPORTED;
	NativeList* l = pal::mem_alloc(d.inst.alloc, NativeList::size, NativeList::alignment) ?? null;
	if (!l) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(l, 0, NativeList::size);
	l.dev = d;
	gen::VkCommandPoolCreateInfo pool_info = {
		.sType = gen::VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
		.flags = gen::VK_COMMAND_POOL_CREATE_TRANSIENT_BIT,
		.queueFamilyIndex = d.graphics_family,
	};
	gen::VkResult r = d.vkd.createCommandPool(d.device, &pool_info, null, &l.pool);
	if (r != gen::VK_SUCCESS)
	{
		l.pool = (gen::VkCommandPool)0;
		list_destroy(l);
		return vk_status(d, "vkCreateCommandPool", r);
	}
	d.live_children++;
	gen::VkCommandBufferAllocateInfo alloc_info = {
		.sType = gen::VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
		.commandPool = l.pool,
		.level = gen::VK_COMMAND_BUFFER_LEVEL_PRIMARY,
		.commandBufferCount = 1,
	};
	r = d.vkd.allocateCommandBuffers(d.device, &alloc_info, &l.cb);
	if (r != gen::VK_SUCCESS)
	{
		l.cb = (gen::VkCommandBuffer)null;
		list_destroy(l);
		return vk_status(d, "vkAllocateCommandBuffers", r);
	}
	int status = begin(l);
	if (status)
	{
		list_destroy(l);
		return status;
	}
	*out = l;
	return rhift::STATUS_OK;
}

<*
 OOM → OUT_OF_MEMORY quiet (D3D12 rule); anything else → ERROR line + mapped status.
*>
fn int vk_status(NativeDevice* d, char[] what, gen::VkResult r) @private
{
	if (status_of(r) == rhift::STATUS_OUT_OF_MEMORY) return rhift::STATUS_OUT_OF_MEMORY;  // C9: every OOM-class code
	return fail(d.log, what, r);
}

fn int begin(NativeList* l) @private
{
	gen::VkCommandBufferBeginInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
		.flags = gen::VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
	};
	gen::VkResult r = l.dev.vkd.beginCommandBuffer(l.cb, &info);
	if (r != gen::VK_SUCCESS) return vk_status(l.dev, "vkBeginCommandBuffer", r);
	l.open = true;
	return rhift::STATUS_OK;
}

fn int list_close(void* native)
{
	NativeList* l = native;
	gen::VkResult r = l.dev.vkd.endCommandBuffer(l.cb);
	l.open = false;  // a failed end leaves the buffer invalid; the pool reset recovers it
	if (r != gen::VK_SUCCESS) return vk_status(l.dev, "vkEndCommandBuffer", r);
	return rhift::STATUS_OK;
}

<*
 Reopen: the core guarantees no submission of this list is still in flight. A buffer still recording is reset too
 (vkResetCommandPool returns every buffer of the pool to the initial state).
*>
fn int list_reset(void* native)
{
	NativeList* l = native;
	l.open = false;
	gen::VkResult r = l.dev.vkd.resetCommandPool(l.dev.device, l.pool, 0);
	if (r != gen::VK_SUCCESS) return vk_status(l.dev, "vkResetCommandPool", r);
	return begin(l);
}

fn void list_destroy(void* native)
{
	NativeList* l = native;
	if (!l) return;
	NativeDevice* d = l.dev;
	if (l.pool)
	{
		d.vkd.destroyCommandPool(d.device, l.pool, null);  // frees the buffer (never pending: the core drained it)
		d.live_children--;
	}
	pal::mem_free(d.inst.alloc, l);
}

<*
 D3D-convention viewport (y down from the top-left, NDC y up) → Vulkan: y = top + h, height = -h.
*>
fn void set_viewport_flipped(NativeList* l, float x, float y, float w, float h, float min_depth, float max_depth) @private
{
	gen::VkViewport vp = { .x = x, .y = y + h, .width = w, .height = -h, .minDepth = min_depth, .maxDepth = max_depth };
	l.dev.vkd.cmdSetViewport(l.cb, 0, 1, &vp);
}

fn void set_scissor(NativeList* l, uint x, uint y, uint w, uint h) @private
{
	gen::VkRect2D r = { .offset = { .x = (int)x, .y = (int)y }, .extent = { .width = w, .height = h } };
	l.dev.vkd.cmdSetScissor(l.cb, 0, 1, &r);  // core: x + width, y + height <= int max
}

fn gen::VkAttachmentLoadOp load_op(uint op) @private
{
	switch (op)
	{
		case rhift::LOAD_OP_CLEAR: return gen::VK_ATTACHMENT_LOAD_OP_CLEAR;
		case rhift::LOAD_OP_DONT_CARE: return gen::VK_ATTACHMENT_LOAD_OP_DONT_CARE;
		default: return gen::VK_ATTACHMENT_LOAD_OP_LOAD;
	}
}

<*
 H.1 C1: RhiftColorAttachment.clear for a view format, by the D3D12 rule for integer formats (ClearRenderTargetView
 on a UINT target): truncate toward zero, clamp to the range, NaN -> 0. Float / UNORM / sRGB formats pass through.
*>
fn void clear_color(uint format, float[4]* clear, gen::VkClearColorValue* out)
{
	switch (rhift::format_texel(format))
	{
		case rhift::TEXEL_UINT:
			for (uint c = 0; c < 4; c++) out.uint32[c] = clear_uint((*clear)[c]);
		case rhift::TEXEL_INT:
			for (uint c = 0; c < 4; c++) out.int32[c] = clear_int((*clear)[c]);
		default:
			out.float32 = *clear;
	}
}

fn int clear_int(float f)
{
	if (f != f) return 0;                     // NaN
	if (f >= 2147483648.0f) return 0x7FFF_FFFF;
	if (f <= -2147483648.0f) return (int)0x8000_0000u;
	return (int)f;                            // in range: truncates toward zero
}

fn uint clear_uint(float f)
{
	if (!(f > 0.0f)) return 0;               // NaN, negative, zero
	if (f >= 4294967296.0f) return 0xFFFF_FFFF;
	return (uint)f;                          // in range: truncates toward zero
}

fn void cmd_begin_rendering(void* native, void** views, ColorAttachment* colors, uint count, Rect2D* area)
{
	NativeList* l = native;
	gen::VkRenderingAttachmentInfo[rhift::MAX_COLOR_TARGETS] atts;
	for (uint i = 0; i < count; i++)
	{
		NativeView* v = views[i];
		atts[i] = {
			.sType = gen::VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
			.imageView = v.view,
			.imageLayout = gen::VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
			.resolveMode = gen::VK_RESOLVE_MODE_NONE,
			.resolveImageLayout = gen::VK_IMAGE_LAYOUT_UNDEFINED,
			.loadOp = load_op(colors[i].load_op),
			.storeOp = colors[i].store_op == rhift::STORE_OP_DONT_CARE ? gen::VK_ATTACHMENT_STORE_OP_DONT_CARE
				: gen::VK_ATTACHMENT_STORE_OP_STORE,
		};
		clear_color(v.format, &colors[i].clear, &atts[i].clearValue.color);
	}
	gen::VkRenderingInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_RENDERING_INFO,
		.renderArea = { .offset = { .x = (int)area.x, .y = (int)area.y },
			.extent = { .width = area.width, .height = area.height } },
		.layerCount = 1,
		.colorAttachmentCount = count,
		.pColorAttachments = &atts,
	};
	l.dev.vkd.cmdBeginRendering(l.cb, &info);
	set_viewport_flipped(l, (float)area.x, (float)area.y, (float)area.width, (float)area.height, 0.0f, 1.0f);
	set_scissor(l, area.x, area.y, area.width, area.height);
}

fn void cmd_end_rendering(void* native)
{
	NativeList* l = native;
	l.dev.vkd.cmdEndRendering(l.cb);
}

fn void cmd_set_pipeline(void* native, void* pipeline)
{
	NativeList* l = native;
	NativePipeline* p = pipeline;
	l.dev.vkd.cmdBindPipeline(l.cb, gen::VK_PIPELINE_BIND_POINT_GRAPHICS, p.pipeline);
}

fn void cmd_set_viewport(void* native, Viewport* v)
{
	set_viewport_flipped(native, v.x, v.y, v.width, v.height, v.min_depth, v.max_depth);
}

fn void cmd_set_scissor(void* native, Rect2D* s)
{
	set_scissor(native, s.x, s.y, s.width, s.height);
}

fn void cmd_push_constants(void* native, void* pipeline, uint offset, uint size, void* bytes)
{
	NativeList* l = native;
	NativePipeline* p = pipeline;
	if (!p.push_bytes) return;  // unreachable: the core checked the push block's size
	l.dev.vkd.cmdPushConstants(l.cb, p.layout, p.push_stages, offset, size, bytes);
}

fn void cmd_draw(void* native, VertexBinding* vbs, uint vb_count, uint vertex_count, uint instance_count,
	uint first_vertex, uint first_instance)
{
	NativeList* l = native;
	if (vb_count)
	{
		gen::VkBuffer[rhift::MAX_VERTEX_STREAMS] buffers;
		ulong[rhift::MAX_VERTEX_STREAMS] offsets;
		for (uint i = 0; i < vb_count; i++)
		{
			buffers[i] = ((NativeBuffer*)vbs[i].buffer).buffer;
			offsets[i] = vbs[i].offset;
		}
		l.dev.vkd.cmdBindVertexBuffers(l.cb, 0, vb_count, &buffers, &offsets);
	}
	l.dev.vkd.cmdDraw(l.cb, vertex_count, instance_count, first_vertex, first_instance);
}

<*
 Texture (TRANSFER_SRC_OPTIMAL = the barrier table's COPY_SRC layout) → buffer. The core checked row_pitch and offset
 are texel-size multiples, so bufferRowLength = row_pitch / texel bytes is exact.
*>
fn void cmd_copy_texture_to_buffer(void* native, void* texture, uint format, uint mip, Rect2D* rect, void* buffer,
	ulong offset, uint row_pitch)
{
	NativeList* l = native;
	NativeTexture* t = texture;
	NativeBuffer* b = buffer;
	gen::VkBufferImageCopy region = {
		.bufferOffset = offset,
		.bufferRowLength = row_pitch / rhift::texel_bytes(format),
		.bufferImageHeight = 0,  // tightly packed rows of rect.height
		.imageSubresource = { .aspectMask = gen::VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = mip, .baseArrayLayer = 0,
			.layerCount = 1 },
		.imageOffset = { .x = (int)rect.x, .y = (int)rect.y, .z = 0 },
		.imageExtent = { .width = rect.width, .height = rect.height, .depth = 1 },
	};
	l.dev.vkd.cmdCopyImageToBuffer(l.cb, t.image, gen::VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, b.buffer, 1, &region);
}
