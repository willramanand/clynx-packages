// D3D12 native instance: dxgi.dll + d3d12.dll loaded through the PAL (no import libs: the lib imports KERNEL32 only),
// the debug layer (DEBUG, process-global, before any device), the DXGI factory and the adapter snapshot: hardware
// adapters by EnumAdapterByGpuPreference(HIGH_PERFORMANCE) minus software ones, then WARP once (EnumWarpAdapter).
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::core::text, rhift::backend::d3d12::gen;

const uint MAX_ADAPTERS = 16;

struct NativeInstance
{
	pal::Allocator* alloc;
	Log* log;
	pal::Library dxgi_lib;
	pal::Library d3d12_lib;
	gen::PfnD3D12CreateDevice create_device;
	void* factory;  // IDXGIFactory6
	bool debug;
	uint adapter_count;
	void*[MAX_ADAPTERS] adapters;  // IDXGIAdapter1
	AdapterInfo[MAX_ADAPTERS] info;
	// D3D12CreateDevice hands back the SAME ID3D12Device for an adapter while one is alive, so a second RhiftDevice on
	// an adapter shares the first one's NativeDevice (refs); the live-object check runs when the last one closes.
	NativeDevice*[MAX_ADAPTERS] devices;
	gen::PfnD3D12SerializeVersionedRootSignature serialize_root;  // null → pipeline layouts UNSUPPORTED (1.7 P)
}

fn int instance_open(pal::Allocator* a, Log* log, uint flags, void** out)
{
	*out = null;
	NativeInstance* ni = pal::mem_alloc(a, NativeInstance::size, NativeInstance::alignment) ?? null;
	if (!ni) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(ni, 0, NativeInstance::size);
	ni.alloc = a;
	ni.log = log;
	int status = open_native(ni, flags);
	if (status)
	{
		instance_close(ni);
		return status;
	}
	*out = ni;
	return rhift::STATUS_OK;
}

fn int open_native(NativeInstance* ni, uint flags) @private
{
	ni.dxgi_lib = pal::lib_open("dxgi.dll") ?? (pal::Library)null;
	ni.d3d12_lib = pal::lib_open("d3d12.dll") ?? (pal::Library)null;
	if (!ni.dxgi_lib || !ni.d3d12_lib)
	{
		say(ni.log, rhift::LOG_ERROR, "dxgi.dll / d3d12.dll not loadable");
		return rhift::STATUS_UNSUPPORTED;
	}
	gen::PfnCreateDXGIFactory2 create_factory = (gen::PfnCreateDXGIFactory2)pal::lib_symbol(ni.dxgi_lib, "CreateDXGIFactory2");
	ni.create_device = (gen::PfnD3D12CreateDevice)pal::lib_symbol(ni.d3d12_lib, "D3D12CreateDevice");
	gen::PfnD3D12GetDebugInterface get_debug = (gen::PfnD3D12GetDebugInterface)pal::lib_symbol(ni.d3d12_lib, "D3D12GetDebugInterface");
	ni.serialize_root = (gen::PfnD3D12SerializeVersionedRootSignature)pal::lib_symbol(ni.d3d12_lib,
		"D3D12SerializeVersionedRootSignature");
	if (!create_factory || !ni.create_device || !get_debug)
	{
		say(ni.log, rhift::LOG_ERROR, "CreateDXGIFactory2 / D3D12CreateDevice / D3D12GetDebugInterface missing");
		return rhift::STATUS_UNSUPPORTED;
	}
	if (flags & rhift::INSTANCE_FLAG_DEBUG)
	{
		// Process-global and one-way: every later device in this process is a debug device.
		void* debug;
		int hr = get_debug(&gen::iid_ID3D12Debug, &debug);
		if (hr < 0)
		{
			// WARNING, not ERROR: a missing optional tool is the host's SKIP path, not a failure (Vulkan parity).
			TextBuf t;
			t.put("rhift d3d12: DEBUG unsupported: D3D12GetDebugInterface failed (hr ");
			t.put_hex((uint)hr);
			t.put("; debug layer not installed?)");
			ni.log.line(rhift::LOG_WARNING, t.view());
			return rhift::STATUS_UNSUPPORTED;
		}
		((gen::FnID3D12Debug_EnableDebugLayer)slot(debug, gen::ID3D12DEBUG_ENABLEDEBUGLAYER))(debug);
		release(&debug);
		ni.debug = true;
	}
	int hr = create_factory(0, &gen::iid_IDXGIFactory6, &ni.factory);
	if (hr < 0) return fail(ni.log, "CreateDXGIFactory2(IDXGIFactory6)", hr);
	for (uint i = 0; ni.adapter_count < MAX_ADAPTERS - 1; i++)
	{
		void* adapter;
		hr = ((gen::FnIDXGIFactory6_EnumAdapterByGpuPreference)slot(ni.factory, gen::IDXGIFACTORY6_ENUMADAPTERBYGPUPREFERENCE))(
			ni.factory, i, gen::DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE, &gen::iid_IDXGIAdapter1, &adapter);
		if (hr == gen::DXGI_ERROR_NOT_FOUND) break;
		if (hr < 0) return fail(ni.log, "IDXGIFactory6::EnumAdapterByGpuPreference", hr);
		if (!add_adapter(ni, adapter, false)) release(&adapter);
	}
	void* warp;
	hr = ((gen::FnIDXGIFactory4_EnumWarpAdapter)slot(ni.factory, gen::IDXGIFACTORY4_ENUMWARPADAPTER))(
		ni.factory, &gen::iid_IDXGIAdapter1, &warp);
	if (hr < 0) return fail(ni.log, "IDXGIFactory4::EnumWarpAdapter", hr);
	if (!add_adapter(ni, warp, true)) release(&warp);
	return rhift::STATUS_OK;
}

<*
 Take `adapter` into the snapshot (true) or refuse it (false: software adapter from the hardware list, or GetDesc1
 failed). Hardware type: a probe device's ARCHITECTURE.UMA (integrated) vs not (discrete); UNKNOWN when no FL11_0
 device can be made on it. ADAPTER_FLAG_T0 when the probe meets every T0 check (else device_create fails with the
 reason).
*>
fn bool add_adapter(NativeInstance* ni, void* adapter, bool warp) @private
{
	gen::DXGIAdapterDesc1 desc;
	int hr = ((gen::FnIDXGIAdapter1_GetDesc1)slot(adapter, gen::IDXGIADAPTER1_GETDESC1))(adapter, &desc);
	if (hr < 0) return false;
	bool software = (desc.flags & gen::DXGI_ADAPTER_FLAG_SOFTWARE) != 0;
	if (software && !warp) return false;
	AdapterInfo* info = &ni.info[ni.adapter_count];
	pal::mem_set(info, 0, AdapterInfo::size);
	info.size = AdapterInfo::size;
	info.vendor_id = desc.vendorId;
	info.device_id = desc.deviceId;
	info.vram_bytes = desc.dedicatedVideoMemory;
	pal::mem_copy(&info.luid, &desc.adapterLuid, 8);
	info.luid_valid = 1;
	text::utf16_to_utf8(&desc.description, &info.name);
	long umd;
	hr = ((gen::FnIDXGIAdapter_CheckInterfaceSupport)slot(adapter, gen::IDXGIADAPTER_CHECKINTERFACESUPPORT))(
		adapter, &gen::iid_IDXGIDevice, &umd);
	if (hr >= 0) info.driver_version = (ulong)umd;
	if (software || warp) info.type = rhift::ADAPTER_TYPE_SOFTWARE;
	// Probe device (WARP too, ~4 ms): hardware kind + the T0 flag (FL11_0 + t0_missing, as device_open checks).
	void* device;
	hr = ni.create_device(adapter, gen::D3D_FEATURE_LEVEL_11_0, &gen::iid_ID3D12Device, &device);
	if (hr >= 0)
	{
		if (!t0_missing(device)) info.flags = rhift::ADAPTER_FLAG_T0;
		if (!software && !warp)
		{
			gen::D3D12FeatureDataArchitecture arch;
			hr = ((gen::FnID3D12Device_CheckFeatureSupport)slot(device, gen::ID3D12DEVICE_CHECKFEATURESUPPORT))(
				device, gen::D3D12_FEATURE_ARCHITECTURE, &arch, (uint)gen::D3D12FeatureDataArchitecture::size);
			if (hr >= 0) info.type = arch.uma ? rhift::ADAPTER_TYPE_INTEGRATED : rhift::ADAPTER_TYPE_DISCRETE;
		}
		release(&device);
	}
	ni.adapters[ni.adapter_count++] = adapter;
	return true;
}

fn void instance_close(void* native)
{
	NativeInstance* ni = native;
	if (!ni) return;
	for (uint i = 0; i < ni.adapter_count; i++) release(&ni.adapters[i]);
	release(&ni.factory);
	// The core closes every device before this (instance_destroy), so no COM object outlives the DLLs.
	if (ni.d3d12_lib) pal::lib_close(ni.d3d12_lib);
	if (ni.dxgi_lib) pal::lib_close(ni.dxgi_lib);
	pal::mem_free(ni.alloc, ni);
}

fn uint adapter_count(void* native) => ((NativeInstance*)native).adapter_count;

fn void adapter_info(void* native, uint index, AdapterInfo* out)
{
	NativeInstance* ni = native;
	*out = ni.info[index];
}
