// D3D12 native instance: dxgi.dll + d3d12.dll loaded through the PAL (no import libs: the lib imports KERNEL32 only),
// the debug layer (DEBUG) + GBV (GPU_VALIDATION) + DRED (GPU_CRASH_INFO), process-global, before any device, the DXGI factory and the adapter snapshot: hardware
// adapters by EnumAdapterByGpuPreference(HIGH_PERFORMANCE) minus software ones, then WARP once (EnumWarpAdapter).
// Hardware type + T0 flag need a device on the adapter (~155 ms each on hardware): probed lazily (H0f) on the first
// adapter_info, or filled from the real device at device_open, then cached; callers hold the instance mutex.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::core::text, rhift::backend::d3d12::gen;

const uint MAX_ADAPTERS = 16;
const uint MAX_ENUM_ADAPTERS = 64;  // H.2e: EnumAdapterByGpuPreference indices tried at most

struct NativeInstance
{
	pal::Allocator* alloc;
	Log* log;
	pal::Library dxgi_lib;
	pal::Library d3d12_lib;
	pal::Library dcomp_lib;  // dcomp.dll, loaded by the first DCOMP swapchain (H0d), closed with the instance
	gen::PfnD3D12CreateDevice create_device;
	void* factory;  // IDXGIFactory6
	bool debug;
	bool crash_info;  // GPU_CRASH_INFO: DRED settings applied (device_open checks the device has it)
	uint adapter_count;
	void*[MAX_ADAPTERS] adapters;  // IDXGIAdapter1
	AdapterInfo[MAX_ADAPTERS] info;
	bool[MAX_ADAPTERS] probed;  // info.type / info.flags final (adapter_probe / adapter_fill ran)
	ulong[MAX_ADAPTERS] mem_bytes;  // dedicated video + shared system memory: no resource can be larger (H.1 B9)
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

// Caller holds the registry lock. No Rhift holder and d3d12.dll not mapped -> the debug-tool state went with it.
fn void reset_tools_if_unloaded(uint holders) @private
{
	if (holders || pal::lib_resident("d3d12.dll")) return;
	g_debug_on = false;
	g_gbv_on = false;
	g_dred_on = false;
}

fn int open_native(NativeInstance* ni, uint flags) @private
{
	ni.dxgi_lib = pal::lib_open("dxgi.dll") ?? (pal::Library)null;
	// Debug-tool state lives in d3d12.dll (registry.c3 g_lib_holders): checked when the first holder opens it, in one
	// locked region with the open, so no other instance can load / close it in between. Not resident -> any state an
	// earlier instance switched on went with the unload (also one the host held past Rhift's last close and freed
	// later): the flags start over. Resident -> kept (instance_close already reset them if the DLL unloaded with the
	// last close; a host free + reload between Rhift's last close and this open is invisible: see rhift.h).
	reg_lock();
	reset_tools_if_unloaded(g_lib_holders);
	ni.d3d12_lib = pal::lib_open("d3d12.dll") ?? (pal::Library)null;
	if (ni.d3d12_lib) g_lib_holders++;
	reg_unlock();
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
	int status = enable_debug_tools(ni, get_debug, flags);
	if (status) return status;
	int hr = create_factory(0, &gen::iid_IDXGIFactory6, &ni.factory);
	if (hr < 0) return fail(ni.log, "CreateDXGIFactory2(IDXGIFactory6)", hr);
	// H.2e: the index is bounded too (a factory that never says NOT_FOUND for software adapters cannot spin forever).
	for (uint i = 0; ni.adapter_count < MAX_ADAPTERS - 1 && i < MAX_ENUM_ADAPTERS; i++)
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
	if (hr < 0)
	{
		// H.1 B8: WARP is optional (Server Core / stripped images lack it): the hardware adapters still serve.
		TextBuf t;
		t.put("rhift d3d12: IDXGIFactory4::EnumWarpAdapter failed (hr ");
		t.put_hex((uint)hr);
		t.put("): no WARP adapter");
		ni.log.line(rhift::LOG_WARNING, t.view());
		return rhift::STATUS_OK;
	}
	if (!add_adapter(ni, warp, true)) release(&warp);
	return rhift::STATUS_OK;
}

<*
 DEBUG / GPU_VALIDATION / GPU_CRASH_INFO (H0e): every interface fetched before any setter runs, so a refused
 instance_create leaves no process-global state behind. All three are process-global (M1-OC11): they apply to every
 later D3D12 device in the process until the last Rhift instance is destroyed and d3d12.dll unloads; a later instance
 then starts fresh (open_native, registry.c3 g_lib_holders). SYNC_VALIDATION: no D3D12 equivalent → UNSUPPORTED.
 H.1 B1: enabling the debug layer (or GPU-based validation) while a D3D12 device is alive removes that device, so a
 tool not yet on is switched on only while the registry (registry.c3) holds no live device; else UNSUPPORTED +
 WARNING. A tool Rhift already switched on is reused (no call). DRED never removes a device (it applies to devices
 created later), so GPU_CRASH_INFO is not gated here: device_open refuses a device created without it (B7).
*>
fn int enable_debug_tools(NativeInstance* ni, gen::PfnD3D12GetDebugInterface get_debug, uint flags) @private
{
	if (flags & rhift::INSTANCE_FLAG_SYNC_VALIDATION)
	{
		say(ni.log, rhift::LOG_WARNING, "SYNC_VALIDATION unsupported (Vulkan only)");
		return rhift::STATUS_UNSUPPORTED;
	}
	reg_lock();
	defer reg_unlock();
	bool need_debug = (flags & rhift::INSTANCE_FLAG_DEBUG) && !g_debug_on;
	bool need_gbv = (flags & rhift::INSTANCE_FLAG_GPU_VALIDATION) && !g_gbv_on;
	bool need_dred = (flags & rhift::INSTANCE_FLAG_GPU_CRASH_INFO) && !g_dred_on;
	if ((need_debug || need_gbv) && g_live_count)
	{
		TextBuf t;
		t.put("rhift d3d12: ");
		t.put(need_debug ? "DEBUG" : "GPU_VALIDATION");
		t.put(" unsupported: ");
		t.put_uint((ulong)g_live_count);
		t.put(" D3D12 device(s) of other instances alive (enabling the debug layer would remove them); create the debug instance first");
		ni.log.line(rhift::LOG_WARNING, t.view());
		return rhift::STATUS_UNSUPPORTED;
	}
	void* debug;
	void* debug1;
	void* dred;
	if (need_debug || need_gbv)
	{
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
		if (need_gbv)
		{
			debug1 = query(debug, &gen::iid_ID3D12Debug1);
			if (!debug1)
			{
				release(&debug);
				say(ni.log, rhift::LOG_WARNING, "GPU_VALIDATION unsupported: no ID3D12Debug1");
				return rhift::STATUS_UNSUPPORTED;
			}
		}
	}
	if (need_dred)
	{
		int hr = get_debug(&gen::iid_ID3D12DeviceRemovedExtendedDataSettings, &dred);
		if (hr < 0)
		{
			release(&debug1);
			release(&debug);
			TextBuf t;
			t.put("rhift d3d12: GPU_CRASH_INFO unsupported: no DRED settings (hr ");
			t.put_hex((uint)hr);
			t.put(")");
			ni.log.line(rhift::LOG_WARNING, t.view());
			return rhift::STATUS_UNSUPPORTED;
		}
	}
	if (need_debug)
	{
		// Process-global: every later device in this process is a debug device until d3d12.dll unloads.
		((gen::FnID3D12Debug_EnableDebugLayer)slot(debug, gen::ID3D12DEBUG_ENABLEDEBUGLAYER))(debug);
		g_debug_on = true;
	}
	release(&debug);
	if (flags & rhift::INSTANCE_FLAG_DEBUG) ni.debug = true;
	if (debug1)
	{
		((gen::FnID3D12Debug1_SetEnableGPUBasedValidation)slot(debug1, gen::ID3D12DEBUG1_SETENABLEGPUBASEDVALIDATION))(debug1, 1);
		release(&debug1);
		g_gbv_on = true;
		say(ni.log, rhift::LOG_INFO, "GPU-based validation on (process-global)");
	}
	if (flags & rhift::INSTANCE_FLAG_GPU_CRASH_INFO) ni.crash_info = true;
	if (dred)
	{
		((gen::FnID3D12DeviceRemovedExtendedDataSettings_SetAutoBreadcrumbsEnablement)slot(dred,
			gen::ID3D12DEVICEREMOVEDEXTENDEDDATASETTINGS_SETAUTOBREADCRUMBSENABLEMENT))(dred, gen::D3D12_DRED_ENABLEMENT_FORCED_ON);
		((gen::FnID3D12DeviceRemovedExtendedDataSettings_SetPageFaultEnablement)slot(dred,
			gen::ID3D12DEVICEREMOVEDEXTENDEDDATASETTINGS_SETPAGEFAULTENABLEMENT))(dred, gen::D3D12_DRED_ENABLEMENT_FORCED_ON);
		release(&dred);
		g_dred_on = true;
		say(ni.log, rhift::LOG_INFO, "DRED auto-breadcrumbs + page faults on (process-global)");
	}
	return rhift::STATUS_OK;
}

<*
 Take `adapter` into the snapshot (true) or refuse it (false: software adapter from the hardware list, or GetDesc1
 failed). Type + T0 flag: adapter_probe, on first need.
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
	ni.mem_bytes[ni.adapter_count] = (ulong)desc.dedicatedVideoMemory + (ulong)desc.sharedSystemMemory;
	pal::mem_copy(&info.luid, &desc.adapterLuid, 8);
	info.luid_valid = 1;
	text::utf16_to_utf8(&desc.description, &info.name);
	long umd;
	hr = ((gen::FnIDXGIAdapter_CheckInterfaceSupport)slot(adapter, gen::IDXGIADAPTER_CHECKINTERFACESUPPORT))(
		adapter, &gen::iid_IDXGIDevice, &umd);
	if (hr >= 0) info.driver_version = (ulong)umd;
	if (software || warp) info.type = rhift::ADAPTER_TYPE_SOFTWARE;
	ni.probed[ni.adapter_count] = false;
	ni.adapters[ni.adapter_count++] = adapter;
	return true;
}

<*
 Final type + T0 flag of adapter `index` from an FL11_0 device on it (the probe's or device_open's own): hardware kind
 = ARCHITECTURE.UMA (integrated) vs not (discrete); ADAPTER_FLAG_T0 when every T0 check holds (else device_create
 fails with the reason). Software / WARP keep type SOFTWARE. Caller holds the instance mutex.
*>
fn void adapter_fill(NativeInstance* ni, uint index, void* device)
{
	if (ni.probed[index]) return;
	AdapterInfo* info = &ni.info[index];
	if (!t0_missing(device)) info.flags |= rhift::ADAPTER_FLAG_T0;
	if (info.type != rhift::ADAPTER_TYPE_SOFTWARE)
	{
		gen::D3D12FeatureDataArchitecture arch;
		int hr = ((gen::FnID3D12Device_CheckFeatureSupport)slot(device, gen::ID3D12DEVICE_CHECKFEATURESUPPORT))(
			device, gen::D3D12_FEATURE_ARCHITECTURE, &arch, (uint)gen::D3D12FeatureDataArchitecture::size);
		if (hr >= 0) info.type = arch.uma ? rhift::ADAPTER_TYPE_INTEGRATED : rhift::ADAPTER_TYPE_DISCRETE;
	}
	ni.probed[index] = true;
}

<*
 Probe device (WARP ~4 ms, hardware ~155 ms) on first need: adapter_fill, then release (D3D12CreateDevice hands back
 the live device when one exists; release only drops the extra ref). No FL11_0 device → type stays UNKNOWN /
 SOFTWARE, no T0 flag (cached too: the same answer as the snapshot probe gave). Caller holds the instance mutex.
*>
fn void adapter_probe(NativeInstance* ni, uint index) @private
{
	if (ni.probed[index]) return;
	reg_lock();  // H.1 B1: no debug layer switched on while this transient device lives
	defer reg_unlock();
	void* device;
	int hr = ni.create_device(ni.adapters[index], gen::D3D_FEATURE_LEVEL_11_0, &gen::iid_ID3D12Device, &device);
	if (hr >= 0)
	{
		adapter_fill(ni, index, device);
		release(&device);
	}
	ni.probed[index] = true;
}

fn void instance_close(void* native)
{
	NativeInstance* ni = native;
	if (!ni) return;
	for (uint i = 0; i < ni.adapter_count; i++) release(&ni.adapters[i]);
	release(&ni.factory);
	// The core closes every device before this (instance_destroy), so no COM object outlives the DLLs.
	if (ni.dcomp_lib) pal::lib_close(ni.dcomp_lib);
	if (ni.d3d12_lib)
	{
		// Both ends check residency (registry.c3 g_lib_holders): here, the DLL unloaded with the last close -> reset
		// (else a host loading it again before the next instance would look like the tools are still on); open_native,
		// it was mapped past the last close (host, overlay, a debug device's pin) and unloaded later.
		reg_lock();
		pal::lib_close(ni.d3d12_lib);
		reset_tools_if_unloaded(--g_lib_holders);
		reg_unlock();
	}
	if (ni.dxgi_lib) pal::lib_close(ni.dxgi_lib);
	pal::mem_free(ni.alloc, ni);
}

fn uint adapter_count(void* native) => ((NativeInstance*)native).adapter_count;

fn void adapter_info(void* native, uint index, AdapterInfo* out)
{
	NativeInstance* ni = native;
	adapter_probe(ni, index);
	*out = ni.info[index];
}
