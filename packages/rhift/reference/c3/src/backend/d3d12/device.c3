// D3D12 native device: D3D12CreateDevice at FL11_0 on a snapshot adapter, T0 requirements (SM 6.0: lane S DXIL is
// sm_6_0; root signature 1.1), and under DEBUG the debug messages → log_fn: ID3D12InfoQueue1::RegisterMessageCallback
// when the runtime has it, else the stored messages are drained after each create / at close. Close runs the
// live-object report (ID3D12DebugDevice) and logs one ERROR line per leaked object + a summary.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::core::text, rhift::backend::d3d12::gen;

const usz MESSAGE_BUF_BYTES = 2048;

struct NativeDevice
{
	NativeInstance* inst;
	Log* log;
	void* device;        // ID3D12Device
	void* info_queue;    // ID3D12InfoQueue (DEBUG only)
	void* info_queue1;   // ID3D12InfoQueue1 when the callback is registered
	uint cookie;
	uint adapter_index;
	uint refs;           // RhiftDevices sharing this native device (see NativeInstance.devices)
	bool registered;     // one holder of `device` in the process-wide registry (registry.c3)
	LiveDevice* entry;   // that registry entry (while registered): its drain lock orders drain() across instances
	bool readback_cached; // READBACK heap CPU page property is WRITE_BACK (caps flag; read once at open)
	ulong va_limit;      // 2^MaxGPUVirtualAddressBitsPerResource (H.1 B9: buffer_create refuses >= this)
	bool mem_unknown_said; // H.2a OC6: INFO line for an adapter reporting 0 memory, once
	// H0b barrier model, fixed at open: enhanced = OPTIONS12.EnhancedBarriersSupported + ID3D12Device10 and the first
	// opener did not ask for LEGACY_BARRIERS. device10 (enhanced only) = CreateCommittedResource3 for textures.
	bool enhanced_supported;
	bool enhanced;
	void* device10;      // ID3D12Device10 (enhanced only)
	// Live-object report window (device_close).
	bool live_report;
	ulong report_thread;
	uint live_device;    // LIVE_DEVICE lines seen (the device itself: proves the report reached us)
	uint live_leaked;    // any other live object
	uint off_thread;     // report messages delivered on another thread than the closing one
	Descriptors* descriptors;  // CPU RTV / SRV heaps while any view lives (descriptor.c3)
	ShaderHeaps* shader_heaps; // shader-visible CBV / SRV / UAV + sampler heaps (bindgroup.c3)
}

fn int device_open(void* native_instance, uint adapter_index, DeviceDesc* desc, void** out)
{
	*out = null;
	NativeInstance* ni = native_instance;
	if (adapter_index >= ni.adapter_count) return rhift::STATUS_INVALID_ARG;
	NativeDevice* shared = ni.devices[adapter_index];
	bool legacy = (desc.flags & rhift::DEVICE_FLAG_LEGACY_BARRIERS) != 0;
	if (shared)
	{
		// One native device per adapter per instance: its barrier model is the first opener's (H0b). A device that
		// would resolve to the other model is refused rather than silently given the wrong one.
		if (shared.enhanced != (shared.enhanced_supported && !legacy))
		{
			say(shared.log, rhift::LOG_WARNING, shared.enhanced
				? "device_create UNSUPPORTED: LEGACY_BARRIERS asked while a live device of this instance + adapter uses enhanced barriers"
				: "device_create UNSUPPORTED: enhanced barriers asked while a live device of this instance + adapter uses LEGACY_BARRIERS");
			return rhift::STATUS_UNSUPPORTED;
		}
		shared.refs++;
		*out = shared;
		return rhift::STATUS_OK;
	}
	NativeDevice* d = pal::mem_alloc(ni.alloc, NativeDevice::size, NativeDevice::alignment) ?? null;
	if (!d) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(d, 0, NativeDevice::size);
	d.inst = ni;
	d.log = ni.log;
	d.adapter_index = adapter_index;
	d.refs = 1;
	int status = open_device(d, ni.adapters[adapter_index], legacy);
	if (status)
	{
		device_close(d);
		return status;
	}
	ni.devices[adapter_index] = d;
	*out = d;
	return rhift::STATUS_OK;
}

fn int open_device(NativeDevice* d, void* adapter, bool legacy) @private
{
	// H.1 B1: create + register under the registry lock, so no debug layer is switched on in between.
	reg_lock();
	int hr = d.inst.create_device(adapter, gen::D3D_FEATURE_LEVEL_11_0, &gen::iid_ID3D12Device, &d.device);
	bool dred_at_create;
	if (hr >= 0)
	{
		d.entry = reg_add(d.device, &dred_at_create);
		d.registered = d.entry != null;
	}
	reg_unlock();
	if (hr < 0) return fail(d.log, "D3D12CreateDevice(FL11_0)", hr);
	if (!d.registered)
	{
		say(d.log, rhift::LOG_ERROR, "device_create OUT_OF_MEMORY: process-wide D3D12 device registry full");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	adapter_fill(d.inst, d.adapter_index, d.device);  // lazy adapter probe (H0f): this device answers it for free
	if (d.inst.crash_info)
	{
		// GPU_CRASH_INFO (H0e, H.1 B7): DRED applies only to devices created after its settings, and D3D12CreateDevice
		// hands back another instance's live device on this adapter. The registry knows whether DRED was on when this
		// device was created; a device answering ID3D12DeviceRemovedExtendedData does not prove DRED was on at its creation.
		if (!dred_at_create)
		{
			say(d.log, rhift::LOG_WARNING, "device_create UNSUPPORTED: GPU_CRASH_INFO asked but this adapter's D3D12 device (shared with another live instance) was created without DRED");
			return rhift::STATUS_UNSUPPORTED;
		}
		say(d.log, rhift::LOG_INFO, "GPU crash info on (DRED)");
	}
	if (d.inst.debug) attach_debug(d);
	uint missing = t0_missing(d.device);
	if (missing & T0_NO_SM_6_0)
	{
		say(d.log, rhift::LOG_ERROR, "adapter lacks shader model 6.0 (T0 requirement)");
		return rhift::STATUS_UNSUPPORTED;
	}
	if (missing & T0_NO_RS_1_1)
	{
		say(d.log, rhift::LOG_ERROR, "adapter lacks root signature 1.1 (T0 requirement)");
		return rhift::STATUS_UNSUPPORTED;
	}
	gen::D3D12HeapProperties hp;
	((gen::FnID3D12Device_GetCustomHeapProperties)slot(d.device, gen::ID3D12DEVICE_GETCUSTOMHEAPPROPERTIES))(
		d.device, &hp, 0, gen::D3D12_HEAP_TYPE_READBACK);
	d.readback_cached = hp.cpuPageProperty == gen::D3D12_CPU_PAGE_PROPERTY_WRITE_BACK;
	gen::D3D12FeatureDataGpuVirtualAddressSupport va;
	hr = ((gen::FnID3D12Device_CheckFeatureSupport)slot(d.device, gen::ID3D12DEVICE_CHECKFEATURESUPPORT))(
		d.device, gen::D3D12_FEATURE_GPU_VIRTUAL_ADDRESS_SUPPORT, &va,
		(uint)gen::D3D12FeatureDataGpuVirtualAddressSupport::size);
	// 40 bits = the FL11_0 floor (D3D12 spec); a failed query keeps that floor.
	uint bits = hr >= 0 && va.maxGPUVirtualAddressBitsPerResource >= 40 && va.maxGPUVirtualAddressBitsPerResource < 64
		? va.maxGPUVirtualAddressBitsPerResource : 40;
	d.va_limit = (ulong)1 << bits;
	pick_barriers(d, legacy);
	if (!d.info_queue1) drain(d);
	return rhift::STATUS_OK;
}

<*
 H0b barrier model: enhanced when the device reports OPTIONS12.EnhancedBarriersSupported, answers ID3D12Device10
 (CreateCommittedResource3) and LEGACY_BARRIERS is off; else legacy ResourceBarrier. One INFO line names the choice.
*>
fn void pick_barriers(NativeDevice* d, bool legacy) @private
{
	gen::D3D12FeatureDataD3d12Options12 o12;
	int hr = ((gen::FnID3D12Device_CheckFeatureSupport)slot(d.device, gen::ID3D12DEVICE_CHECKFEATURESUPPORT))(
		d.device, gen::D3D12_FEATURE_D3D12_OPTIONS12, &o12, (uint)gen::D3D12FeatureDataD3d12Options12::size);
	if (hr >= 0 && o12.enhancedBarriersSupported)
	{
		d.device10 = query(d.device, &gen::iid_ID3D12Device10);
		d.enhanced_supported = d.device10 != null;
	}
	d.enhanced = d.enhanced_supported && !legacy;
	if (!d.enhanced) release(&d.device10);
	say(d.log, rhift::LOG_INFO, d.enhanced ? "barriers: enhanced (ID3D12GraphicsCommandList7::Barrier)"
		: legacy ? "barriers: legacy (LEGACY_BARRIERS flag)" : "barriers: legacy (adapter lacks enhanced barriers)");
}

const uint T0_NO_SM_6_0 = 1;
const uint T0_NO_RS_1_1 = 2;
// T0 caps floor: FL11_0 fixes these (device_caps reports the constants), so it holds on every D3D12 device.
$assert gen::D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION >= rhift::T0_MIN_TEXTURE_2D;
$assert gen::D3D12_SIMULTANEOUS_RENDER_TARGET_COUNT >= rhift::T0_MIN_COLOR_ATTACHMENTS;
// H0-18 / B7 (Vulkan checks these per device): viewport bounds = the core's, viewport size >= 16384. Draw-parameter
// ids (SV_VertexID / SV_InstanceID without the base) and 32-bit index range are FL11_0 behaviour.
$assert gen::D3D12_VIEWPORT_BOUNDS_MIN == (int)rhift::VIEWPORT_MIN && gen::D3D12_VIEWPORT_BOUNDS_MAX == (uint)rhift::VIEWPORT_MAX;
$assert gen::D3D12_REQ_RENDER_TO_BUFFER_WINDOW_WIDTH >= 16384;

<*
 T0 checks on an FL11_0 device beyond the feature level (snapshot probe + device_open share them): 0 = met.
*>
fn uint t0_missing(void* device)
{
	gen::FnID3D12Device_CheckFeatureSupport check = (gen::FnID3D12Device_CheckFeatureSupport)slot(device,
		gen::ID3D12DEVICE_CHECKFEATURESUPPORT);
	uint missing;
	gen::D3D12FeatureDataShaderModel sm = { .highestShaderModel = gen::D3D_SHADER_MODEL_6_0 };
	int hr = check(device, gen::D3D12_FEATURE_SHADER_MODEL, &sm, (uint)gen::D3D12FeatureDataShaderModel::size);
	if (hr < 0 || sm.highestShaderModel < gen::D3D_SHADER_MODEL_6_0) missing |= T0_NO_SM_6_0;
	gen::D3D12FeatureDataRootSignature rs = { .highestVersion = gen::D3D_ROOT_SIGNATURE_VERSION_1_1 };
	hr = check(device, gen::D3D12_FEATURE_ROOT_SIGNATURE, &rs, (uint)gen::D3D12FeatureDataRootSignature::size);
	if (hr < 0 || rs.highestVersion < gen::D3D_ROOT_SIGNATURE_VERSION_1_1) missing |= T0_NO_RS_1_1;
	return missing;
}

<*
 DEBUG: hook the info queue. Messages stored before the hook (device creation) are drained once.
*>
fn void attach_debug(NativeDevice* d) @private
{
	d.info_queue = query(d.device, &gen::iid_ID3D12InfoQueue);
	if (!d.info_queue)
	{
		say(d.log, rhift::LOG_WARNING, "debug layer on but no ID3D12InfoQueue: debug messages not forwarded");
		return;
	}
	drain(d);
	void* q1 = query(d.device, &gen::iid_ID3D12InfoQueue1);
	if (!q1) return;
	int hr = ((gen::FnID3D12InfoQueue1_RegisterMessageCallback)slot(q1, gen::ID3D12INFOQUEUE1_REGISTERMESSAGECALLBACK))(
		q1, (void*)&on_callback, gen::D3D12_MESSAGE_CALLBACK_FLAG_NONE, d, &d.cookie);
	if (hr < 0)
	{
		release(&q1);
		return;
	}
	d.info_queue1 = q1;
}

fn void on_callback(gen::D3D12MessageCategory category, gen::D3D12MessageSeverity severity, gen::D3D12MessageId id,
	char* description, void* context) @private
{
	usz len = 0;
	if (description) while (len < MESSAGE_BUF_BYTES && description[len]) len++;
	on_message((NativeDevice*)context, severity, id, description ? description[:len] : "");
}

fn void on_message(NativeDevice* d, gen::D3D12MessageSeverity severity, gen::D3D12MessageId id, char[] text) @private
{
	if (d.live_report)
	{
		if (pal::thread_id() != d.report_thread) d.off_thread++;
		if (id == gen::D3D12_MESSAGE_ID_LIVE_OBJECT_SUMMARY) return;
		if (id == gen::D3D12_MESSAGE_ID_LIVE_DEVICE)
		{
			d.live_device++;
			return;
		}
		d.live_leaked++;
		say(d.log, rhift::LOG_ERROR, "leaked: ", text);
		return;
	}
	uint level;
	switch (severity)
	{
		case gen::D3D12_MESSAGE_SEVERITY_CORRUPTION:
		case gen::D3D12_MESSAGE_SEVERITY_ERROR: level = rhift::LOG_ERROR;
		case gen::D3D12_MESSAGE_SEVERITY_WARNING: level = rhift::LOG_WARNING;
		default: return;  // INFO / MESSAGE: object-creation chatter
	}
	say(d.log, level, "debug layer: ", text);
}

<*
 Forward + clear every stored info-queue message (drain mode; also the pre-hook backlog in callback mode).
*>
fn void drain(NativeDevice* d) @private
{
	if (!d.info_queue || !d.entry) return;
	// H.2a OC5: the stored messages belong to the ID3D12Device, which other instances' NativeDevices share (present
	// drains outside the instance mutex too: H.1 B4), so the count / get / clear sequence locks the registry entry.
	d.entry.drain.lock();
	defer d.entry.drain.unlock();
	void* q = d.info_queue;
	ulong n = ((gen::FnID3D12InfoQueue_GetNumStoredMessages)slot(q, gen::ID3D12INFOQUEUE_GETNUMSTOREDMESSAGES))(q);
	gen::FnID3D12InfoQueue_GetMessage get = (gen::FnID3D12InfoQueue_GetMessage)slot(q, gen::ID3D12INFOQUEUE_GETMESSAGE);
	ulong[MESSAGE_BUF_BYTES / 8] buf;
	gen::D3D12Message* m = (gen::D3D12Message*)&buf;
	for (ulong i = 0; i < n; i++)
	{
		usz len;
		if (get(q, i, null, &len) < 0) continue;
		if (len > MESSAGE_BUF_BYTES)
		{
			say(d.log, rhift::LOG_WARNING, "debug layer message over the buffer bound: dropped");
			continue;
		}
		if (get(q, i, m, &len) < 0) continue;
		if (len < gen::D3D12Message::size || len > MESSAGE_BUF_BYTES) continue;  // H.2e: header not filled
		usz text_len = m.descriptionByteLength ? m.descriptionByteLength - 1 : 0;  // byte length includes the NUL
		// H.2e: the text must lie inside the bytes GetMessage wrote (it points into `buf`); else it is not read.
		uptr lo = (uptr)&buf + gen::D3D12Message::size;
		uptr hi = (uptr)&buf + len;
		uptr at = (uptr)m.pDescription;
		if (at < lo || at > hi || text_len > hi - at) text_len = 0;
		on_message(d, m.severity, m.id, text_len ? m.pDescription[:text_len] : "");
	}
	((gen::FnID3D12InfoQueue_ClearStoredMessages)slot(q, gen::ID3D12INFOQUEUE_CLEARSTOREDMESSAGES))(q);
}

fn void device_close(void* native)
{
	NativeDevice* d = native;
	if (!d) return;
	if (d.refs > 1)
	{
		d.refs--;  // another RhiftDevice still uses this native device
		return;
	}
	if (d.inst.devices[d.adapter_index] == d) d.inst.devices[d.adapter_index] = null;
	shader_heaps_close(d);  // before the live-object report: the heaps are not leaks
	release(&d.device10);
	// Registry lock across report + release + drop (H.1 B1 / B6): no other instance can open this device mid-report
	// (its objects would read as leaks), and no debug layer is switched on before the device is really gone.
	reg_lock();
	void* identity = d.device;
	uint holders = d.registered ? reg_holders(identity) : 0;
	if (d.info_queue && d.device)
	{
		if (holders <= 1)
		{
			report_live(d);
		}
		else
		{
			// H.1 B6: other instances' objects on this shared device are not this instance's leaks: only the last
			// holder reports (when it is a DEBUG instance; else the check is skipped).
			TextBuf t;
			t.put("rhift d3d12: live-objects report deferred: ");
			t.put_uint((ulong)(holders - 1));
			t.put(" other instance(s) still hold this adapter's D3D12 device");
			d.log.line(rhift::LOG_INFO, t.view());
		}
	}
	if (d.info_queue1)
	{
		((gen::FnID3D12InfoQueue1_UnregisterMessageCallback)slot(d.info_queue1, gen::ID3D12INFOQUEUE1_UNREGISTERMESSAGECALLBACK))(
			d.info_queue1, d.cookie);
		release(&d.info_queue1);
	}
	release(&d.info_queue);
	release(&d.device);
	if (d.registered) reg_drop(identity);
	d.entry = null;
	d.registered = false;
	reg_unlock();
	pal::mem_free(d.inst.alloc, d);
}

<*
 DEBUG: drop this device's own reference, then ReportLiveDeviceObjects through the debug device (the info queue keeps
 the device alive meanwhile). Every live object other than the device itself = a leak → ERROR line each + summary.
 No LIVE_DEVICE line at all = the report never reached the log path → ERROR (the check must not pass silently).
*>
fn void report_live(NativeDevice* d) @private
{
	void* debug_device = query(d.device, &gen::iid_ID3D12DebugDevice);
	if (!debug_device)
	{
		say(d.log, rhift::LOG_WARNING, "no ID3D12DebugDevice: live-object check skipped");
		return;
	}
	release(&d.device);
	d.live_report = true;
	d.report_thread = pal::thread_id();
	int hr = ((gen::FnID3D12DebugDevice_ReportLiveDeviceObjects)slot(debug_device, gen::ID3D12DEBUGDEVICE_REPORTLIVEDEVICEOBJECTS))(
		debug_device, gen::D3D12_RLDO_DETAIL | gen::D3D12_RLDO_IGNORE_INTERNAL);
	if (!d.info_queue1) drain(d);
	d.live_report = false;
	release(&debug_device);
	TextBuf t;
	t.put("rhift d3d12: live-object check: ");
	if (hr < 0 || !d.live_device)
	{
		t.put("report not received (hr ");
		t.put_hex((uint)hr);
		t.put(")");
		d.log.line(rhift::LOG_ERROR, t.view());
		return;
	}
	t.put_uint(d.live_leaked);
	t.put(" leaked (");
	t.put(d.info_queue1 ? "InfoQueue1 callback" : "drain");
	t.put(d.off_thread ? ", off the calling thread)" : ", on the calling thread)");
	d.log.line(d.live_leaked ? rhift::LOG_ERROR : rhift::LOG_INFO, t.view());
}

fn void device_caps(void* native, DeviceCaps* out)
{
	out.max_texture_2d = gen::D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION;
	out.max_push_bytes = 128;  // ABI T0 value (Vulkan's guaranteed minimum); D3D12 root constants fit it
	out.uniform_offset_align = gen::D3D12_CONSTANT_BUFFER_DATA_PLACEMENT_ALIGNMENT;
	out.copy_row_pitch_align = gen::D3D12_TEXTURE_DATA_PITCH_ALIGNMENT;
	out.copy_offset_align = gen::D3D12_TEXTURE_DATA_PLACEMENT_ALIGNMENT;
	out.max_color_attachments = gen::D3D12_SIMULTANEOUS_RENDER_TARGET_COUNT;
	out.storage_offset_align = 16;  // raw SRV firstElement is in 4-byte units; 16 = the portable floor
	// 2.4a tail. Wireframe / per-target blend / point lists are core at FL11_0. ENHANCED_BARRIERS: the model in use (H0b).
	NativeDevice* d = native;
	out.flags = rhift::CAPS_FLAG_WIREFRAME | rhift::CAPS_FLAG_INDEPENDENT_BLEND | rhift::CAPS_FLAG_POINT_LIST;
	if (d.readback_cached) out.flags |= rhift::CAPS_FLAG_READBACK_CACHED;
	if (d.enhanced) out.flags |= rhift::CAPS_FLAG_ENHANCED_BARRIERS;
	out.max_dynamic_uniform_buffers = rhift::MAX_DYNAMIC_OFFSETS;  // root CBVs, within the root budget
	out.max_memory_allocations = 0xFFFF_FFFF;                      // committed resources: no fixed count
	if (d.shader_heaps)  // granted sizes of the adapter's shared pair (first opener sized it, H0-26)
	{
		out.descriptor_capacity = d.shader_heaps.views.capacity;
		out.sampler_capacity = d.shader_heaps.samplers.capacity;
	}
	out.max_pool_lists = rhift::POOL_LISTS_LIMIT;
	out.max_list_objects = rhift::LIST_OBJECTS_LIMIT;
}
