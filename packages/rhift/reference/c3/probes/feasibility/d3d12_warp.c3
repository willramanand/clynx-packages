// Feasibility probe (b), rebuilt in 0.2b on the no-stdlib PAL, retargeted in 0.4 to the production bindings
// (src/backend/d3d12/gen, tools/bindings/d3d12.py): pure C3 -> DXGI/D3D12 COM on WARP, no C shim, no C3 stdlib.
// dxgi.dll + d3d12.dll are loaded through pal::lib_open (no import libs -> exe imports KERNEL32 only); fence waits
// use pal::Event. Exercises the binding shapes a layout check cannot run: struct return through the hidden RetVal
// pointer (GetResourceAllocationInfo, GetCPUDescriptorHandleForHeapStart), a by-value struct parameter
// (ClearRenderTargetView's handle), union members (barrier, texture copy locations) and a CPU readback of the
// cleared pixel. Exit 0 = device + queue + fence + clear / copy / readback OK.
module rhift_probe::d3d12_warp;
import rhift::pal, rhift::core::text, rhift::backend::d3d12::gen;

const ulong WAIT_TIMEOUT_NS = 5_000_000_000;
const uint SIZE = 4;  // 4x4 RGBA8 render target
const char[4] WANT = { 64, 128, 191, 255 };  // UNORM of the clear color below (round to nearest)

struct ComObject { void** vtbl; }

macro void* slot(void* object, usz index) => ((ComObject*)object).vtbl[index];

fn void say(char[] a, char[] b = "", long n = -1)
{
	TextBuf t;
	t.put("d3d12_warp: ");
	t.put(a);
	t.put(b);
	if (n >= 0) t.put_int(n);
	t.put("\n");
	pal::stderr_write(t.view());
}

fn void release(void** object)
{
	if (!*object) return;
	((gen::FnIUnknown_Release)slot(*object, gen::IUNKNOWN_RELEASE))(*object);
	*object = null;
}

fn bool failed(char[] what, int hr)
{
	if (hr >= 0) return false;
	TextBuf t;
	t.put("d3d12_warp: ");
	t.put(what);
	t.put(" failed hr=");
	t.put_hex((uint)hr);
	t.put("\n");
	pal::stderr_write(t.view());
	return true;
}

fn bool wait_fence(void* queue, void* fence, pal::Event* event, ulong value)
{
	int hr = ((gen::FnID3D12CommandQueue_Signal)slot(queue, gen::ID3D12COMMANDQUEUE_SIGNAL))(queue, fence, value);
	if (failed("ID3D12CommandQueue::Signal", hr)) return false;
	hr = ((gen::FnID3D12Fence_SetEventOnCompletion)slot(fence, gen::ID3D12FENCE_SETEVENTONCOMPLETION))(
		fence, value, event.native());
	if (failed("ID3D12Fence::SetEventOnCompletion", hr)) return false;
	pal::WaitResult? wait = event.wait(WAIT_TIMEOUT_NS);
	if (catch wait) { say("fence wait failed"); return false; }
	if (wait != SIGNALED) { say("fence wait timed out"); return false; }
	ulong completed = ((gen::FnID3D12Fence_GetCompletedValue)slot(fence, gen::ID3D12FENCE_GETCOMPLETEDVALUE))(fence);
	if (completed < value) { say("fence completed < ", "", (long)value); return false; }
	return true;
}

fn int run()
{
	pal::Library dxgi_lib;
	pal::Library d3d12_lib;
	void* factory;
	void* adapter;
	void* device;
	void* queue;
	void* fence;
	void* rtv_heap;
	void* target;
	void* readback;
	void* allocator;
	void* list;
	pal::Event event;
	bool event_ok;
	defer
	{
		if (event_ok) event.destroy();
		release(&list);
		release(&allocator);
		release(&readback);
		release(&target);
		release(&rtv_heap);
		release(&fence);
		release(&queue);
		release(&device);
		release(&adapter);
		release(&factory);
		pal::lib_close(d3d12_lib);
		pal::lib_close(dxgi_lib);
	}

	dxgi_lib = pal::lib_open("dxgi.dll") ?? (pal::Library)null;
	d3d12_lib = pal::lib_open("d3d12.dll") ?? (pal::Library)null;
	if (!dxgi_lib || !d3d12_lib) { say("lib_open(dxgi.dll / d3d12.dll) failed"); return 1; }
	gen::PfnCreateDXGIFactory2 create_factory = (gen::PfnCreateDXGIFactory2)pal::lib_symbol(dxgi_lib, "CreateDXGIFactory2");
	gen::PfnD3D12CreateDevice create_device = (gen::PfnD3D12CreateDevice)pal::lib_symbol(d3d12_lib, "D3D12CreateDevice");
	if (!create_factory || !create_device) { say("lib_symbol(CreateDXGIFactory2 / D3D12CreateDevice) failed"); return 1; }

	if (failed("CreateDXGIFactory2", create_factory(0, &gen::iid_IDXGIFactory4, &factory))) return 1;
	int hr = ((gen::FnIDXGIFactory4_EnumWarpAdapter)slot(factory, gen::IDXGIFACTORY4_ENUMWARPADAPTER))(
		factory, &gen::iid_IDXGIAdapter1, &adapter);
	if (failed("IDXGIFactory4::EnumWarpAdapter", hr)) return 1;
	hr = create_device(adapter, gen::D3D_FEATURE_LEVEL_11_0, &gen::iid_ID3D12Device, &device);
	if (failed("D3D12CreateDevice(FL11_0, WARP)", hr)) return 1;

	gen::D3D12CommandQueueDesc queue_desc = {
		.type = gen::D3D12_COMMAND_LIST_TYPE_DIRECT,
		.priority = gen::D3D12_COMMAND_QUEUE_PRIORITY_NORMAL,
		.flags = gen::D3D12_COMMAND_QUEUE_FLAG_NONE,
	};
	hr = ((gen::FnID3D12Device_CreateCommandQueue)slot(device, gen::ID3D12DEVICE_CREATECOMMANDQUEUE))(
		device, &queue_desc, &gen::iid_ID3D12CommandQueue, &queue);
	if (failed("ID3D12Device::CreateCommandQueue", hr)) return 1;
	hr = ((gen::FnID3D12Device_CreateFence)slot(device, gen::ID3D12DEVICE_CREATEFENCE))(
		device, 0, gen::D3D12_FENCE_FLAG_NONE, &gen::iid_ID3D12Fence, &fence);
	if (failed("ID3D12Device::CreateFence", hr)) return 1;
	if (catch event.init(false)) { say("pal Event.init failed"); return 1; }
	event_ok = true;
	if (!wait_fence(queue, fence, &event, 1)) return 1;

	// Struct return (hidden RetVal pointer): allocation info for the render target.
	gen::D3D12ResourceDesc tex_desc = {
		.dimension = gen::D3D12_RESOURCE_DIMENSION_TEXTURE2D,
		.width = SIZE,
		.height = SIZE,
		.depthOrArraySize = 1,
		.mipLevels = 1,
		.format = gen::DXGI_FORMAT_R8G8B8A8_UNORM,
		.sampleDesc = { .count = 1 },
		.layout = gen::D3D12_TEXTURE_LAYOUT_UNKNOWN,
		.flags = gen::D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET,
	};
	gen::D3D12ResourceAllocationInfo info;
	gen::D3D12ResourceAllocationInfo* info_ret = ((gen::FnID3D12Device_GetResourceAllocationInfo)slot(device,
		gen::ID3D12DEVICE_GETRESOURCEALLOCATIONINFO))(device, &info, 0, 1, &tex_desc);
	if (info_ret != &info || info.sizeInBytes < SIZE * SIZE * 4 || info.alignment == 0) {
		say("GetResourceAllocationInfo: bad struct return, size=", "", (long)info.sizeInBytes);
		return 1;
	}

	gen::D3D12HeapProperties default_heap = { .type = gen::D3D12_HEAP_TYPE_DEFAULT };
	hr = ((gen::FnID3D12Device_CreateCommittedResource)slot(device, gen::ID3D12DEVICE_CREATECOMMITTEDRESOURCE))(
		device, &default_heap, gen::D3D12_HEAP_FLAG_NONE, &tex_desc, gen::D3D12_RESOURCE_STATE_RENDER_TARGET, null,
		&gen::iid_ID3D12Resource, &target);
	if (failed("CreateCommittedResource(render target)", hr)) return 1;

	gen::D3D12PlacedSubresourceFootprint footprint;
	ulong total;
	((gen::FnID3D12Device_GetCopyableFootprints)slot(device, gen::ID3D12DEVICE_GETCOPYABLEFOOTPRINTS))(
		device, &tex_desc, 0, 1, 0, &footprint, null, null, &total);
	if (footprint.footprint.width != SIZE || footprint.footprint.rowPitch < SIZE * 4 || total == 0) {
		say("GetCopyableFootprints: bad footprint, rowPitch=", "", (long)footprint.footprint.rowPitch);
		return 1;
	}
	gen::D3D12ResourceDesc buf_desc = {
		.dimension = gen::D3D12_RESOURCE_DIMENSION_BUFFER,
		.width = total,
		.height = 1,
		.depthOrArraySize = 1,
		.mipLevels = 1,
		.format = gen::DXGI_FORMAT_UNKNOWN,
		.sampleDesc = { .count = 1 },
		.layout = gen::D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
	};
	gen::D3D12HeapProperties readback_heap = { .type = gen::D3D12_HEAP_TYPE_READBACK };
	hr = ((gen::FnID3D12Device_CreateCommittedResource)slot(device, gen::ID3D12DEVICE_CREATECOMMITTEDRESOURCE))(
		device, &readback_heap, gen::D3D12_HEAP_FLAG_NONE, &buf_desc, gen::D3D12_RESOURCE_STATE_COPY_DEST, null,
		&gen::iid_ID3D12Resource, &readback);
	if (failed("CreateCommittedResource(readback)", hr)) return 1;

	gen::D3D12DescriptorHeapDesc heap_desc = { .type = gen::D3D12_DESCRIPTOR_HEAP_TYPE_RTV, .numDescriptors = 1 };
	hr = ((gen::FnID3D12Device_CreateDescriptorHeap)slot(device, gen::ID3D12DEVICE_CREATEDESCRIPTORHEAP))(
		device, &heap_desc, &gen::iid_ID3D12DescriptorHeap, &rtv_heap);
	if (failed("CreateDescriptorHeap(RTV)", hr)) return 1;
	gen::D3D12CpuDescriptorHandle rtv;
	((gen::FnID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart)slot(rtv_heap,
		gen::ID3D12DESCRIPTORHEAP_GETCPUDESCRIPTORHANDLEFORHEAPSTART))(rtv_heap, &rtv);
	if (!rtv.ptr) { say("GetCPUDescriptorHandleForHeapStart returned a null handle"); return 1; }
	((gen::FnID3D12Device_CreateRenderTargetView)slot(device, gen::ID3D12DEVICE_CREATERENDERTARGETVIEW))(
		device, target, null, rtv);

	hr = ((gen::FnID3D12Device_CreateCommandAllocator)slot(device, gen::ID3D12DEVICE_CREATECOMMANDALLOCATOR))(
		device, gen::D3D12_COMMAND_LIST_TYPE_DIRECT, &gen::iid_ID3D12CommandAllocator, &allocator);
	if (failed("CreateCommandAllocator", hr)) return 1;
	hr = ((gen::FnID3D12Device_CreateCommandList)slot(device, gen::ID3D12DEVICE_CREATECOMMANDLIST))(
		device, 0, gen::D3D12_COMMAND_LIST_TYPE_DIRECT, allocator, null, &gen::iid_ID3D12GraphicsCommandList, &list);
	if (failed("CreateCommandList", hr)) return 1;

	float[4] color = { 0.25, 0.5, 0.75, 1.0 };
	((gen::FnID3D12GraphicsCommandList_ClearRenderTargetView)slot(list,
		gen::ID3D12GRAPHICSCOMMANDLIST_CLEARRENDERTARGETVIEW))(list, rtv, &color[0], 0, null);
	gen::D3D12ResourceBarrier barrier = {
		.type = gen::D3D12_RESOURCE_BARRIER_TYPE_TRANSITION,
		.transition = {
			.pResource = target,
			.subresource = gen::D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,
			.stateBefore = gen::D3D12_RESOURCE_STATE_RENDER_TARGET,
			.stateAfter = gen::D3D12_RESOURCE_STATE_COPY_SOURCE,
		},
	};
	((gen::FnID3D12GraphicsCommandList_ResourceBarrier)slot(list, gen::ID3D12GRAPHICSCOMMANDLIST_RESOURCEBARRIER))(
		list, 1, &barrier);
	gen::D3D12TextureCopyLocation dst = {
		.pResource = readback,
		.type = gen::D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
		.placedFootprint = footprint,
	};
	gen::D3D12TextureCopyLocation src = {
		.pResource = target,
		.type = gen::D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX,
		.subresourceIndex = 0,
	};
	((gen::FnID3D12GraphicsCommandList_CopyTextureRegion)slot(list, gen::ID3D12GRAPHICSCOMMANDLIST_COPYTEXTUREREGION))(
		list, &dst, 0, 0, 0, &src, null);
	hr = ((gen::FnID3D12GraphicsCommandList_Close)slot(list, gen::ID3D12GRAPHICSCOMMANDLIST_CLOSE))(list);
	if (failed("ID3D12GraphicsCommandList::Close", hr)) return 1;
	((gen::FnID3D12CommandQueue_ExecuteCommandLists)slot(queue, gen::ID3D12COMMANDQUEUE_EXECUTECOMMANDLISTS))(
		queue, 1, &list);
	if (!wait_fence(queue, fence, &event, 2)) return 1;

	gen::D3D12Range read = { 0, (usz)total };
	char* data;
	hr = ((gen::FnID3D12Resource_Map)slot(readback, gen::ID3D12RESOURCE_MAP))(readback, 0, &read, (void**)&data);
	if (failed("ID3D12Resource::Map(readback)", hr)) return 1;
	// Last pixel of the last row: offset + row pitch reach through the placed footprint layout.
	char* px = data + footprint.offset + (usz)(SIZE - 1) * footprint.footprint.rowPitch + (SIZE - 1) * 4;
	bool ok = px[0] == WANT[0] && px[1] == WANT[1] && px[2] == WANT[2] && px[3] == WANT[3];
	gen::D3D12Range none = { 0, 0 };
	((gen::FnID3D12Resource_Unmap)slot(readback, gen::ID3D12RESOURCE_UNMAP))(readback, 0, &none);
	if (!ok) { say("readback pixel mismatch, r=", "", (long)px[0]); return 1; }
	say("WARP FL11_0: queue + fence, struct returns, RTV clear + barrier + copy + readback ok, alloc=", "",
		(long)info.sizeInBytes);
	return 0;
}

fn int main_entry(int argc, char** argv) @export("main") => run();
