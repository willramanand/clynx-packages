// Feasibility probe (b), rebuilt in 0.2b on the no-stdlib PAL: pure C3 -> DXGI/D3D12 COM on WARP, no C shim, no
// C3 stdlib. Slots, IIDs, signatures and the queue desc come from generated/d3d12.c3 (tools/bindings/d3d12.py).
// dxgi.dll + d3d12.dll are loaded through pal::lib_open (no import libs → exe imports KERNEL32 only); the fence
// wait uses pal::Event. Exit 0 = device + queue + fence signal/wait OK.
module rhift_probe::d3d12_warp;
import rhift::pal, rhift::core::text, rhift_probe::d3d12;

const ulong WAIT_TIMEOUT_NS = 5_000_000_000;
const ulong FENCE_VALUE = 1;

// Pointer types of the generated exports; $Typeof never references the extern (no link dependency).
alias CreateFactoryFn = $Typeof(&d3d12::create_dxgi_factory2);
alias CreateDeviceFn = $Typeof(&d3d12::d3d12_create_device);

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
	((d3d12::FnIUnknown_Release)slot(*object, d3d12::IUNKNOWN_RELEASE))(*object);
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

fn int run()
{
	pal::Library dxgi_lib;
	pal::Library d3d12_lib;
	void* factory;
	void* adapter;
	void* device;
	void* queue;
	void* fence;
	pal::Event event;
	bool event_ok;
	defer
	{
		if (event_ok) event.destroy();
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
	CreateFactoryFn create_factory = (CreateFactoryFn)pal::lib_symbol(dxgi_lib, "CreateDXGIFactory2");
	CreateDeviceFn create_device = (CreateDeviceFn)pal::lib_symbol(d3d12_lib, "D3D12CreateDevice");
	if (!create_factory || !create_device) { say("lib_symbol(CreateDXGIFactory2 / D3D12CreateDevice) failed"); return 1; }

	if (failed("CreateDXGIFactory2", create_factory(0, &d3d12::iid_IDXGIFactory4, &factory))) return 1;
	int hr = ((d3d12::FnIDXGIFactory4_EnumWarpAdapter)slot(factory, d3d12::IDXGIFACTORY4_ENUMWARPADAPTER))(
		factory, &d3d12::iid_IDXGIAdapter1, &adapter);
	if (failed("IDXGIFactory4::EnumWarpAdapter", hr)) return 1;
	hr = create_device(adapter, d3d12::D3D_FEATURE_LEVEL_11_0, &d3d12::iid_ID3D12Device, &device);
	if (failed("D3D12CreateDevice(FL11_0, WARP)", hr)) return 1;

	d3d12::D3D12CommandQueueDesc desc = {
		.type = d3d12::D3D12_COMMAND_LIST_TYPE_DIRECT,
		.priority = d3d12::D3D12_COMMAND_QUEUE_PRIORITY_NORMAL,
		.flags = d3d12::D3D12_COMMAND_QUEUE_FLAG_NONE,
		.nodeMask = 0,
	};
	hr = ((d3d12::FnID3D12Device_CreateCommandQueue)slot(device, d3d12::ID3D12DEVICE_CREATECOMMANDQUEUE))(
		device, &desc, &d3d12::iid_ID3D12CommandQueue, &queue);
	if (failed("ID3D12Device::CreateCommandQueue", hr)) return 1;
	hr = ((d3d12::FnID3D12Device_CreateFence)slot(device, d3d12::ID3D12DEVICE_CREATEFENCE))(
		device, 0, d3d12::D3D12_FENCE_FLAG_NONE, &d3d12::iid_ID3D12Fence, &fence);
	if (failed("ID3D12Device::CreateFence", hr)) return 1;

	if (catch event.init(false)) { say("pal Event.init failed"); return 1; }
	event_ok = true;
	hr = ((d3d12::FnID3D12CommandQueue_Signal)slot(queue, d3d12::ID3D12COMMANDQUEUE_SIGNAL))(queue, fence, FENCE_VALUE);
	if (failed("ID3D12CommandQueue::Signal", hr)) return 1;
	hr = ((d3d12::FnID3D12Fence_SetEventOnCompletion)slot(fence, d3d12::ID3D12FENCE_SETEVENTONCOMPLETION))(
		fence, FENCE_VALUE, event.native());
	if (failed("ID3D12Fence::SetEventOnCompletion", hr)) return 1;
	pal::WaitResult? wait = event.wait(WAIT_TIMEOUT_NS);
	if (catch wait) { say("fence wait failed"); return 1; }
	if (wait != SIGNALED) { say("fence wait timed out"); return 1; }
	ulong completed = ((d3d12::FnID3D12Fence_GetCompletedValue)slot(fence, d3d12::ID3D12FENCE_GETCOMPLETEDVALUE))(fence);
	if (completed < FENCE_VALUE) { say("fence completed < ", "", (long)FENCE_VALUE); return 1; }
	say("WARP device FL11_0, queue, fence signal+wait ok via PAL event, completed=", "", (long)completed);
	return 0;
}

fn int main_entry(int argc, char** argv) @export("main") => run();
