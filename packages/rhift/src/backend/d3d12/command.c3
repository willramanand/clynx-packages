// D3D12 command lists (M1 1.8 P): one ID3D12CommandAllocator + one ID3D12GraphicsCommandList per core list entry, so
// an entry is reset only when its own submission completed (the core picks it). Created open; command_list_end =
// Close (its HRESULT surfaces there); a list abandoned open is Closed before the allocator + list Reset. Recording
// calls are void in D3D12: the core validated everything first. Dynamic rendering = OMSetRenderTargets + a
// ClearRenderTargetView per CLEAR attachment over the render area (M1-OC4: clear is a load op only) + viewport and
// scissor set to the area. Vertex buffers are (re)bound at the draw with the pipeline's strides (core vb_dirty).
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

struct NativeList
{
	NativeDevice* dev;
	void* allocator;  // ID3D12CommandAllocator
	void* list;       // ID3D12GraphicsCommandList
	void* list7;      // ID3D12GraphicsCommandList7 (enhanced-barrier devices only: Barrier, H0b)
	bool open;
	bool heaps_bound;  // SetDescriptorHeaps issued since the last Reset (bindgroup.c3)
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
	int hr = ((gen::FnID3D12Device_CreateCommandAllocator)slot(d.device, gen::ID3D12DEVICE_CREATECOMMANDALLOCATOR))(
		d.device, gen::D3D12_COMMAND_LIST_TYPE_DIRECT, &gen::iid_ID3D12CommandAllocator, &l.allocator);
	if (hr < 0)
	{
		list_destroy(l);
		return fail(d.log, "ID3D12Device::CreateCommandAllocator", hr);
	}
	hr = ((gen::FnID3D12Device_CreateCommandList)slot(d.device, gen::ID3D12DEVICE_CREATECOMMANDLIST))(
		d.device, 0, gen::D3D12_COMMAND_LIST_TYPE_DIRECT, l.allocator, null, &gen::iid_ID3D12GraphicsCommandList,
		&l.list);
	if (hr < 0)
	{
		list_destroy(l);
		return fail(d.log, "ID3D12Device::CreateCommandList", hr);
	}
	if (d.enhanced)
	{
		l.list7 = query(l.list, &gen::iid_ID3D12GraphicsCommandList7);
		if (!l.list7)  // OPTIONS12 said yes: a device without the interface is a broken runtime
		{
			list_destroy(l);
			say(d.log, rhift::LOG_ERROR, "enhanced barriers on but no ID3D12GraphicsCommandList7");
			return rhift::STATUS_INTERNAL;
		}
	}
	l.open = true;
	*out = l;
	return rhift::STATUS_OK;
}

fn int list_close(void* native)
{
	NativeList* l = native;
	int hr = ((gen::FnID3D12GraphicsCommandList_Close)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_CLOSE))(l.list);
	l.open = false;  // a failed Close still leaves the list closed (in error); Reset recovers it
	if (hr < 0) return fail(l.dev.log, "ID3D12GraphicsCommandList::Close", hr);
	return rhift::STATUS_OK;
}

<*
 Reopen: the core guarantees no submission of this list is still in flight.
*>
fn int list_reset(void* native)
{
	NativeList* l = native;
	if (l.open) list_close(l);
	int hr = ((gen::FnID3D12CommandAllocator_Reset)slot(l.allocator, gen::ID3D12COMMANDALLOCATOR_RESET))(l.allocator);
	if (hr < 0) return fail(l.dev.log, "ID3D12CommandAllocator::Reset", hr);
	hr = ((gen::FnID3D12GraphicsCommandList_Reset)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RESET))(
		l.list, l.allocator, null);
	if (hr < 0) return fail(l.dev.log, "ID3D12GraphicsCommandList::Reset", hr);
	l.open = true;
	l.heaps_bound = false;
	return rhift::STATUS_OK;
}

fn void list_destroy(void* native)
{
	NativeList* l = native;
	if (!l) return;
	release(&l.list7);
	release(&l.list);
	release(&l.allocator);
	pal::mem_free(l.dev.inst.alloc, l);
}

fn void set_viewport_scissor(NativeList* l, uint x, uint y, uint w, uint h) @private
{
	gen::D3D12Viewport vp = { .topLeftX = (float)x, .topLeftY = (float)y, .width = (float)w, .height = (float)h,
		.minDepth = 0.0f, .maxDepth = 1.0f };
	((gen::FnID3D12GraphicsCommandList_RSSetViewports)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RSSETVIEWPORTS))(
		l.list, 1, &vp);
	gen::D3D12Rect r = { .left = (int)x, .top = (int)y, .right = (int)(x + w), .bottom = (int)(y + h) };
	((gen::FnID3D12GraphicsCommandList_RSSetScissorRects)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RSSETSCISSORRECTS))(
		l.list, 1, &r);
}

fn void cmd_begin_rendering(void* native, void** views, ColorAttachment* colors, uint count, Rect2D* area)
{
	NativeList* l = native;
	gen::D3D12CpuDescriptorHandle[rhift::MAX_COLOR_TARGETS] rtvs;
	for (uint i = 0; i < count; i++)
	{
		NativeView* v = views[i];
		rtvs[i].ptr = v.rtv_cpu;
	}
	((gen::FnID3D12GraphicsCommandList_OMSetRenderTargets)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_OMSETRENDERTARGETS))(
		l.list, count, &rtvs, 0, null);
	gen::D3D12Rect r = { .left = (int)area.x, .top = (int)area.y, .right = (int)(area.x + area.width),
		.bottom = (int)(area.y + area.height) };
	for (uint i = 0; i < count; i++)
	{
		if (colors[i].load_op == rhift::LOAD_OP_DONT_CARE)
		{
			// The area of the view's one subresource (RENDER_TARGET: the host barriered it to COLOR_ATTACHMENT).
			NativeView* v = views[i];
			gen::D3D12DiscardRegion region = { .numRects = 1, .pRects = &r, .firstSubresource = v.mip,
				.numSubresources = 1 };
			((gen::FnID3D12GraphicsCommandList_DiscardResource)slot(l.list,
				gen::ID3D12GRAPHICSCOMMANDLIST_DISCARDRESOURCE))(l.list, v.resource, &region);
			continue;
		}
		if (colors[i].load_op != rhift::LOAD_OP_CLEAR) continue;
		((gen::FnID3D12GraphicsCommandList_ClearRenderTargetView)slot(l.list,
			gen::ID3D12GRAPHICSCOMMANDLIST_CLEARRENDERTARGETVIEW))(l.list, rtvs[i], &colors[i].clear, 1, &r);
	}
	set_viewport_scissor(l, area.x, area.y, area.width, area.height);
}

fn void cmd_end_rendering(void* native) {}

fn void cmd_set_pipeline(void* native, void* pipeline)
{
	NativeList* l = native;
	NativePipeline* p = pipeline;
	((gen::FnID3D12GraphicsCommandList_SetGraphicsRootSignature)slot(l.list,
		gen::ID3D12GRAPHICSCOMMANDLIST_SETGRAPHICSROOTSIGNATURE))(l.list, p.root_sig);
	((gen::FnID3D12GraphicsCommandList_SetPipelineState)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_SETPIPELINESTATE))(
		l.list, p.pso);
	((gen::FnID3D12GraphicsCommandList_IASetPrimitiveTopology)slot(l.list,
		gen::ID3D12GRAPHICSCOMMANDLIST_IASETPRIMITIVETOPOLOGY))(l.list, p.topology);
}

fn void cmd_set_viewport(void* native, Viewport* v)
{
	NativeList* l = native;
	gen::D3D12Viewport vp = { .topLeftX = v.x, .topLeftY = v.y, .width = v.width, .height = v.height,
		.minDepth = v.min_depth, .maxDepth = v.max_depth };
	((gen::FnID3D12GraphicsCommandList_RSSetViewports)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RSSETVIEWPORTS))(
		l.list, 1, &vp);
}

fn void cmd_set_scissor(void* native, Rect2D* s)
{
	NativeList* l = native;
	gen::D3D12Rect r = { .left = (int)s.x, .top = (int)s.y, .right = (int)(s.x + s.width),
		.bottom = (int)(s.y + s.height) };  // core: x + width, y + height <= int.max
	((gen::FnID3D12GraphicsCommandList_RSSetScissorRects)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_RSSETSCISSORRECTS))(
		l.list, 1, &r);
}

fn void cmd_push_constants(void* native, void* pipeline, uint offset, uint size, void* bytes)
{
	NativeList* l = native;
	NativePipeline* p = pipeline;
	if (p.push_param == NO_PARAM) return;  // unreachable: the core checked the push block's size
	((gen::FnID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants)slot(l.list,
		gen::ID3D12GRAPHICSCOMMANDLIST_SETGRAPHICSROOT32BITCONSTANTS))(l.list, p.push_param, size / 4, bytes, offset / 4);
}

fn void cmd_draw(void* native, VertexBinding* vbs, uint vb_count, uint vertex_count, uint instance_count,
	uint first_vertex, uint first_instance)
{
	NativeList* l = native;
	if (vb_count)
	{
		gen::D3D12VertexBufferView[rhift::MAX_VERTEX_STREAMS] views;
		for (uint i = 0; i < vb_count; i++)
		{
			NativeBuffer* b = vbs[i].buffer;
			ulong va = ((gen::FnID3D12Resource_GetGPUVirtualAddress)slot(b.resource,
				gen::ID3D12RESOURCE_GETGPUVIRTUALADDRESS))(b.resource);
			views[i] = { .bufferLocation = va + vbs[i].offset,
				.sizeInBytes = vbs[i].size > uint::max ? uint::max : (uint)vbs[i].size, .strideInBytes = vbs[i].stride };
		}
		((gen::FnID3D12GraphicsCommandList_IASetVertexBuffers)slot(l.list,
			gen::ID3D12GRAPHICSCOMMANDLIST_IASETVERTEXBUFFERS))(l.list, 0, vb_count, &views);
	}
	((gen::FnID3D12GraphicsCommandList_DrawInstanced)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_DRAWINSTANCED))(
		l.list, vertex_count, instance_count, first_vertex, first_instance);
}

fn void cmd_copy_texture_to_buffer(void* native, void* texture, uint format, uint mip, Rect2D* rect, void* buffer,
	ulong offset, uint row_pitch)
{
	NativeList* l = native;
	NativeTexture* t = texture;
	NativeBuffer* b = buffer;
	gen::D3D12TextureCopyLocation dst = { .pResource = b.resource, .type = gen::D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT };
	dst.placedFootprint = { .offset = offset, .footprint = { .format = dxgi_format(format), .width = rect.width,
		.height = rect.height, .depth = 1, .rowPitch = row_pitch } };
	gen::D3D12TextureCopyLocation src = { .pResource = t.resource, .type = gen::D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX };
	src.subresourceIndex = mip;  // one layer, so subresource = mip
	gen::D3D12Box box = { .left = rect.x, .top = rect.y, .front = 0, .right = rect.x + rect.width,
		.bottom = rect.y + rect.height, .back = 1 };
	((gen::FnID3D12GraphicsCommandList_CopyTextureRegion)slot(l.list, gen::ID3D12GRAPHICSCOMMANDLIST_COPYTEXTUREREGION))(
		l.list, &dst, 0, 0, 0, &src, &box);
}
