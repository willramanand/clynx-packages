// D3D12 presentation (M1 1.10 P, H0d): a flip-model (FLIP_DISCARD) DXGI swapchain made on the swapchain's
// ID3D12CommandQueue, either on the host's HWND (CreateSwapChainForHwnd) or, composition DCOMP, as the content of a
// DirectComposition visual this backend roots on the HWND (CreateSwapChainForComposition + dcomp.dll device / target /
// visual). Images = NativeTextures wrapping GetBuffer's ID3D12Resources (released before a ResizeBuffers / the
// swapchain release; rhift/swapchain.c3 frees them first).
// Present: FIFO = Present(1, 0); MAILBOX = Present(0, 0) (windowed flip model: DWM shows the newest frame, no tear);
// IMMEDIATE = Present(0, ALLOW_TEARING) on a swapchain made with the ALLOW_TEARING flag (only when
// IDXGIFactory5::CheckFeatureSupport says tearing works; never with DCOMP). WAITABLE = FRAME_LATENCY_WAITABLE_OBJECT +
// SetMaximumFrameLatency(max_latency); the waitable HANDLE is fetched once and closed at destroy; acquire waits on it
// (pal::handle_wait) only when the core says so (timeout_ns != 0). Creation flags go back into every ResizeBuffers.
// Pacing (non-WAITABLE MAILBOX / IMMEDIATE): SyncInterval 0 presents faster than vblank make a plain swapchain block
// inside Present for ~2 s at a time once its queue fills (measured: RTX 5090 + WARP, windowed, HWND + DCOMP; gone with
// a frame-latency object or an 8 ms host sleep). So those modes get an internal frame-latency object too
// (PACE_LATENCY frames) and acquire always waits on it, bounded by timeout_ns (TIMEOUT), wait_ns reported.
// Alpha: OPAQUE = ALPHA_MODE_IGNORE; PREMULTIPLIED = ALPHA_MODE_PREMULTIPLIED, composition swapchains only (an HWND
// swapchain cannot carry alpha). Occlusion: DXGI_STATUS_OCCLUDED (a success code) -> NOT_READY, then Present(0, TEST)
// polls before the next acquire (and before any frame-latency wait). Callers hold the instance mutex.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

const uint PACE_LATENCY = 2; // frames queued ahead for a paced (non-WAITABLE MAILBOX / IMMEDIATE) swapchain

struct NativeSwapchain
{
	NativeDevice* dev;
	void* swapchain;   // IDXGISwapChain3
	uint sync;         // Present SyncInterval
	uint present_flags;
	uint sc_flags;     // DXGI_SWAP_CHAIN_FLAG_* given at create (ResizeBuffers must repeat them)
	void* waitable;    // frame-latency waitable object (WAITABLE or paced), owned
	bool paced;        // internal frame-latency object (non-WAITABLE sync-0 mode): acquire always waits
	bool waited;       // the image acquired now took a frame-latency slot (H.1 A3)
	bool credit;       // a dropped acquire's slot: the next acquire that would wait takes it instead
	void* dcomp;       // IDCompositionDevice (DCOMP)
	void* target;      // IDCompositionTarget
	void* visual;      // IDCompositionVisual
}

fn int unsupported(Log* log, char[] why) @private
{
	say(log, rhift::LOG_INFO, "swapchain_create UNSUPPORTED: ", why);
	return rhift::STATUS_UNSUPPORTED;
}

<*
 Shape refusals before anything is made (create = query). `tearing` = DXGI reports tearing support.
*>
fn int shape_check(NativeDevice* dev, SwapchainDesc* d) @private
{
	bool dcomp = d.composition == rhift::COMPOSITION_DCOMP;
	if (d.alpha == rhift::ALPHA_PREMULTIPLIED && !dcomp)
	{
		return unsupported(dev.log, "PREMULTIPLIED alpha needs composition DCOMP on D3D12");
	}
	if (d.present_mode == rhift::PRESENT_IMMEDIATE)
	{
		if (dcomp) return unsupported(dev.log, "IMMEDIATE (tearing) is not available with composition DCOMP");
		int allow;
		void* factory = dev.inst.factory;  // IDXGIFactory6 (inherits IDXGIFactory5)
		int hr = ((gen::FnIDXGIFactory5_CheckFeatureSupport)slot(factory, gen::IDXGIFACTORY5_CHECKFEATURESUPPORT))(
			factory, gen::DXGI_FEATURE_PRESENT_ALLOW_TEARING, &allow, int::size);
		if (hr < 0 || !allow) return unsupported(dev.log, "IMMEDIATE: DXGI reports no tearing support (PRESENT_ALLOW_TEARING)");
	}
	return rhift::STATUS_OK;
}

fn int swapchain_create(void* native_device, void* native_queue, SwapchainDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeQueue* q = native_queue;
	int status = shape_check(dev, d);
	if (status) return status;
	NativeSwapchain* s = pal::mem_alloc(dev.inst.alloc, NativeSwapchain::size, NativeSwapchain::alignment) ?? null;
	if (!s) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(s, 0, NativeSwapchain::size);
	s.dev = dev;
	bool dcomp = d.composition == rhift::COMPOSITION_DCOMP;
	bool waitable = (d.flags & rhift::SWAPCHAIN_FLAG_WAITABLE) != 0;
	switch (d.present_mode)
	{
		case rhift::PRESENT_MAILBOX: s.sync = 0;
		case rhift::PRESENT_IMMEDIATE:
			s.sync = 0;
			s.present_flags = gen::DXGI_PRESENT_ALLOW_TEARING;
			s.sc_flags |= gen::DXGI_SWAP_CHAIN_FLAG_ALLOW_TEARING;
		default: s.sync = 1;
	}
	s.paced = !waitable && s.sync == 0;
	if (waitable || s.paced) s.sc_flags |= gen::DXGI_SWAP_CHAIN_FLAG_FRAME_LATENCY_WAITABLE_OBJECT;
	gen::DXGISwapChainDesc1 desc = {
		.width = d.width,
		.height = d.height,
		.format = dxgi_format(d.format),  // UNORM images; an sRGB view is an RTV format (flip model forbids sRGB buffers)
		.stereo = 0,
		.sampleDesc = { .count = 1, .quality = 0 },
		.bufferUsage = gen::DXGI_USAGE_RENDER_TARGET_OUTPUT,
		.bufferCount = d.image_count,
		.scaling = gen::DXGI_SCALING_STRETCH,
		.swapEffect = gen::DXGI_SWAP_EFFECT_FLIP_DISCARD,
		.alphaMode = d.alpha == rhift::ALPHA_PREMULTIPLIED ? gen::DXGI_ALPHA_MODE_PREMULTIPLIED : gen::DXGI_ALPHA_MODE_IGNORE,
		.flags = s.sc_flags,
	};
	void* factory = dev.inst.factory;
	void* sc1;
	int hr;
	if (dcomp)
	{
		hr = ((gen::FnIDXGIFactory2_CreateSwapChainForComposition)slot(factory,
			gen::IDXGIFACTORY2_CREATESWAPCHAINFORCOMPOSITION))(factory, q.queue, &desc, null, &sc1);
	}
	else
	{
		hr = ((gen::FnIDXGIFactory2_CreateSwapChainForHwnd)slot(factory, gen::IDXGIFACTORY2_CREATESWAPCHAINFORHWND))(
			factory, q.queue, d.window.window, &desc, null, null, &sc1);
	}
	if (hr < 0)
	{
		pal::mem_free(dev.inst.alloc, s);
		if (!dcomp && hr == gen::E_ACCESSDENIED)
		{
			// H.2d: the HWND already has a swapchain / another presenter (any device, any API): the host's argument error,
			// same as Vulkan's NATIVE_WINDOW_IN_USE. WARNING, not ERROR: nothing in rhift went wrong.
			say(dev.log, rhift::LOG_WARNING, "swapchain: the window already has a swapchain (E_ACCESSDENIED): INVALID_ARG");
			return rhift::STATUS_INVALID_ARG;
		}
		return fail(dev.log, dcomp ? "IDXGIFactory2::CreateSwapChainForComposition" : "IDXGIFactory2::CreateSwapChainForHwnd", hr);
	}
	s.swapchain = query(sc1, &gen::iid_IDXGISwapChain3);
	release(&sc1);
	if (!s.swapchain)
	{
		pal::mem_free(dev.inst.alloc, s);
		say(dev.log, rhift::LOG_ERROR, "IDXGISwapChain3 missing (needs Windows 10)");
		return rhift::STATUS_UNSUPPORTED;
	}
	if (waitable || s.paced)
	{
		hr = ((gen::FnIDXGISwapChain2_SetMaximumFrameLatency)slot(s.swapchain, gen::IDXGISWAPCHAIN2_SETMAXIMUMFRAMELATENCY))(
			s.swapchain, waitable ? d.max_latency : PACE_LATENCY);
		if (hr < 0)
		{
			status = fail(dev.log, "IDXGISwapChain2::SetMaximumFrameLatency", hr);
			swapchain_destroy(s);
			return status;
		}
		s.waitable = ((gen::FnIDXGISwapChain2_GetFrameLatencyWaitableObject)slot(s.swapchain,
			gen::IDXGISWAPCHAIN2_GETFRAMELATENCYWAITABLEOBJECT))(s.swapchain);
		if (!s.waitable)
		{
			say(dev.log, rhift::LOG_ERROR, "IDXGISwapChain2::GetFrameLatencyWaitableObject returned no handle");
			swapchain_destroy(s);
			return rhift::STATUS_INTERNAL;
		}
	}
	if (dcomp)
	{
		status = dcomp_attach(s, d.window.window);
		if (status)
		{
			swapchain_destroy(s);
			return status;
		}
	}
	else
	{
		// Rhift does not own fullscreen: keep DXGI's Alt+Enter toggle off the host's window.
		hr = ((gen::FnIDXGIFactory_MakeWindowAssociation)slot(factory, gen::IDXGIFACTORY_MAKEWINDOWASSOCIATION))(factory,
			d.window.window, gen::DXGI_MWA_NO_ALT_ENTER);
		if (hr < 0) say(dev.log, rhift::LOG_WARNING, "IDXGIFactory::MakeWindowAssociation failed: Alt+Enter stays on");
	}
	*out = s;
	return rhift::STATUS_OK;
}

<*
 DComp device (dcomp.dll, loaded once per instance) + target on `hwnd` (topmost: above the window's redirection
 surface) + visual whose content is the swapchain, committed. dcomp.dll / DCompositionCreateDevice missing ->
 UNSUPPORTED; a window that already has a DComp target -> the DComp error (INTERNAL, logged).
*>
fn int dcomp_attach(NativeSwapchain* s, void* hwnd) @private
{
	NativeDevice* dev = s.dev;
	NativeInstance* ni = dev.inst;
	if (!ni.dcomp_lib) ni.dcomp_lib = pal::lib_open("dcomp.dll") ?? (pal::Library)null;
	if (!ni.dcomp_lib) return unsupported(dev.log, "DCOMP: dcomp.dll not loadable");
	gen::PfnDCompositionCreateDevice create = (gen::PfnDCompositionCreateDevice)pal::lib_symbol(ni.dcomp_lib,
		"DCompositionCreateDevice");
	if (!create) return unsupported(dev.log, "DCOMP: DCompositionCreateDevice missing");
	// No DXGI device: Rhift never makes DComp surfaces, only a visual whose content is the swapchain (Windows 8.1+).
	int hr = create(null, &gen::iid_IDCompositionDevice, &s.dcomp);
	if (hr < 0) return fail(dev.log, "DCompositionCreateDevice", hr);
	hr = ((gen::FnIDCompositionDevice_CreateTargetForHwnd)slot(s.dcomp, gen::IDCOMPOSITIONDEVICE_CREATETARGETFORHWND))(
		s.dcomp, hwnd, 1, &s.target);
	if (hr < 0) return fail(dev.log, "IDCompositionDevice::CreateTargetForHwnd", hr);
	hr = ((gen::FnIDCompositionDevice_CreateVisual)slot(s.dcomp, gen::IDCOMPOSITIONDEVICE_CREATEVISUAL))(s.dcomp, &s.visual);
	if (hr < 0) return fail(dev.log, "IDCompositionDevice::CreateVisual", hr);
	hr = ((gen::FnIDCompositionVisual_SetContent)slot(s.visual, gen::IDCOMPOSITIONVISUAL_SETCONTENT))(s.visual, s.swapchain);
	if (hr < 0) return fail(dev.log, "IDCompositionVisual::SetContent", hr);
	hr = ((gen::FnIDCompositionTarget_SetRoot)slot(s.target, gen::IDCOMPOSITIONTARGET_SETROOT))(s.target, s.visual);
	if (hr < 0) return fail(dev.log, "IDCompositionTarget::SetRoot", hr);
	hr = ((gen::FnIDCompositionDevice_Commit)slot(s.dcomp, gen::IDCOMPOSITIONDEVICE_COMMIT))(s.dcomp);
	if (hr < 0) return fail(dev.log, "IDCompositionDevice::Commit", hr);
	return rhift::STATUS_OK;
}

<*
 Detach + release the DComp tree (root cleared + committed first, so the window stops showing the swapchain), then
 the waitable handle, then the swapchain. Safe on a partly made swapchain.
*>
fn void swapchain_destroy(void* native)
{
	NativeSwapchain* s = native;
	if (!s) return;
	if (s.target)
	{
		((gen::FnIDCompositionTarget_SetRoot)slot(s.target, gen::IDCOMPOSITIONTARGET_SETROOT))(s.target, null);
	}
	if (s.visual)
	{
		((gen::FnIDCompositionVisual_SetContent)slot(s.visual, gen::IDCOMPOSITIONVISUAL_SETCONTENT))(s.visual, null);
	}
	if (s.dcomp)
	{
		((gen::FnIDCompositionDevice_Commit)slot(s.dcomp, gen::IDCOMPOSITIONDEVICE_COMMIT))(s.dcomp);
		((gen::FnIDCompositionDevice_WaitForCommitCompletion)slot(s.dcomp,
			gen::IDCOMPOSITIONDEVICE_WAITFORCOMMITCOMPLETION))(s.dcomp);
	}
	release(&s.visual);
	release(&s.target);
	release(&s.dcomp);
	pal::handle_close(s.waitable);
	s.waitable = null;
	release(&s.swapchain);
	NativeDevice* dev = s.dev;
	pal::mem_free(dev.inst.alloc, s);
	if (!dev.info_queue1) drain(dev);
}

<*
 NativeTexture over buffer `index` (one reference on the ID3D12Resource; texture_destroy drops it).
*>
fn int swapchain_image(void* native_device, void* native, uint index, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeSwapchain* s = native;
	NativeTexture* t = pal::mem_alloc(dev.inst.alloc, NativeTexture::size, NativeTexture::alignment) ?? null;
	if (!t) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(t, 0, NativeTexture::size);
	t.dev = dev;
	int hr = ((gen::FnIDXGISwapChain_GetBuffer)slot(s.swapchain, gen::IDXGISWAPCHAIN_GETBUFFER))(s.swapchain, index,
		&gen::iid_ID3D12Resource, &t.resource);
	if (hr < 0)
	{
		pal::mem_free(dev.inst.alloc, t);
		return fail(dev.log, "IDXGISwapChain::GetBuffer", hr);
	}
	*out = t;
	return rhift::STATUS_OK;
}

const ulong ACQUIRE_SLICE_NS = 100_000_000;  // H.1 B4: removal re-check period of the frame-latency wait

<*
 Occlusion test first (`test`), then the frame-latency wait (`wait`: <= timeout_ns, TIMEOUT takes nothing), so no
 early return follows a successful wait (it would burn a frame slot).
*>
fn int swapchain_acquire(void* native, bool test, ulong timeout_ns, bool wait, uint* index, ulong* wait_ns)
{
	NativeSwapchain* s = native;
	*index = 0;
	*wait_ns = 0;
	if (test)
	{
		int hr = ((gen::FnIDXGISwapChain_Present)slot(s.swapchain, gen::IDXGISWAPCHAIN_PRESENT))(s.swapchain, 0,
			gen::DXGI_PRESENT_TEST);
		if (hr == gen::DXGI_STATUS_OCCLUDED) return rhift::STATUS_NOT_READY;
		if (hr < 0) return fail(s.dev.log, "IDXGISwapChain::Present(TEST)", hr);
	}
	bool slot_taken = (wait || s.paced) && s.waitable;
	if (slot_taken && s.credit)
	{
		s.credit = false;  // H.1 A3: the slot a dropped acquire took is still free
	}
	else if (slot_taken)
	{
		// H.1 B4: a removed device never releases the frame-latency object, so the wait runs in <= 100 ms slices and
		// checks for removal before each (LOST instead of hanging an INFINITE acquire, and device_destroy behind it).
		ulong t0 = pal::time_now_ns();
		bool infinite = timeout_ns == rhift::TIMEOUT_INFINITE;
		ulong deadline = infinite || timeout_ns > ulong::max - t0 ? ulong::max : t0 + timeout_ns;
		gen::FnID3D12Device_GetDeviceRemovedReason removed = (gen::FnID3D12Device_GetDeviceRemovedReason)slot(
			s.dev.device, gen::ID3D12DEVICE_GETDEVICEREMOVEDREASON);
		while (true)
		{
			int why = removed(s.dev.device);
			if (why < 0)
			{
				*wait_ns = pal::time_now_ns() - t0;
				fail(s.dev.log, "acquire: device removed (GetDeviceRemovedReason), frame-latency wait", why);
				return rhift::STATUS_LOST;
			}
			ulong now = pal::time_now_ns();
			ulong left = infinite ? ACQUIRE_SLICE_NS : now < deadline ? deadline - now : 0;
			pal::WaitResult? r = pal::handle_wait(s.waitable, left < ACQUIRE_SLICE_NS ? left : ACQUIRE_SLICE_NS);
			if (catch r)
			{
				*wait_ns = pal::time_now_ns() - t0;
				say(s.dev.log, rhift::LOG_ERROR, "frame-latency wait failed (WaitForSingleObject)");
				return rhift::STATUS_INTERNAL;
			}
			if (r != pal::WaitResult.TIMEOUT) break;
			if (!infinite && pal::time_now_ns() >= deadline)
			{
				*wait_ns = pal::time_now_ns() - t0;
				return rhift::STATUS_TIMEOUT;
			}
		}
		*wait_ns = pal::time_now_ns() - t0;
	}
	*index = ((gen::FnIDXGISwapChain3_GetCurrentBackBufferIndex)slot(s.swapchain,
		gen::IDXGISWAPCHAIN3_GETCURRENTBACKBUFFERINDEX))(s.swapchain);
	s.waited = slot_taken;
	return rhift::STATUS_OK;
}

<*
 Drop the acquired, never presented image (H.1 A3): the frame-latency slot its acquire waited for comes back only
 with a present, so it is credited to the next acquire that would wait. A host that waited on the handle itself
 (timeout_ns 0) skips its next wait instead (rhift.h swapchain_resize).
*>
fn void swapchain_drop(void* native)
{
	NativeSwapchain* s = native;
	if (s.waited) s.credit = true;
	s.waited = false;
}

<*
 Present (mode's interval + flags) under the queue's lock (it queues on the ID3D12CommandQueue after the submitted
 work, ordered with submits from other threads; a vsync'd present may hold it up to one vblank), then signal the
 next serial: the present's own GPU work (reading the back buffer) joins the queue's timeline, so the blocking-destroy
 drain before a resize / destroy also covers it (else ResizeBuffers / the final release race an in-flight present).
*>
fn int swapchain_present(void* native, void* native_queue)
{
	NativeSwapchain* s = native;
	NativeQueue* q = native_queue;
	s.waited = false;  // the present returns the frame-latency slot
	q.lock.lock();
	int hr = ((gen::FnIDXGISwapChain_Present)slot(s.swapchain, gen::IDXGISWAPCHAIN_PRESENT))(s.swapchain, s.sync,
		s.present_flags);
	ulong next = q.submitted + 1;
	int shr = ((gen::FnID3D12CommandQueue_Signal)slot(q.queue, gen::ID3D12COMMANDQUEUE_SIGNAL))(q.queue, q.fence, next);
	if (shr >= 0) pal::atomic_store(&q.submitted, next, pal::Ordering.RELEASE);
	q.lock.unlock();
	if (shr < 0) return fail(s.dev.log, "ID3D12CommandQueue::Signal (present)", shr);
	if (!s.dev.info_queue1) drain(s.dev);
	if (hr == gen::DXGI_STATUS_OCCLUDED) return rhift::STATUS_NOT_READY;
	if (hr < 0) return fail(s.dev.log, "IDXGISwapChain::Present", hr);
	return rhift::STATUS_OK;
}

fn int swapchain_resize(void* native, uint width, uint height)
{
	NativeSwapchain* s = native;
	// 0 buffers / UNKNOWN format = keep the count + format given at create; the creation flags must be repeated
	// (WAITABLE / ALLOW_TEARING cannot change after create).
	int hr = ((gen::FnIDXGISwapChain_ResizeBuffers)slot(s.swapchain, gen::IDXGISWAPCHAIN_RESIZEBUFFERS))(s.swapchain,
		0, width, height, gen::DXGI_FORMAT_UNKNOWN, s.sc_flags);
	if (!s.dev.info_queue1) drain(s.dev);
	if (hr == gen::E_ACCESSDENIED)
	{
		// H.2d: the HWND was destroyed before its swapchain (host contract broken). Same answer as Vulkan's SURFACE_LOST:
		// OUT_OF_DATE (acquire stays OUT_OF_DATE; destroy works).
		say(s.dev.log, rhift::LOG_WARNING, "swapchain: ResizeBuffers refused (E_ACCESSDENIED: window gone?): OUT_OF_DATE");
		return rhift::STATUS_OUT_OF_DATE;
	}
	if (hr < 0) return fail(s.dev.log, "IDXGISwapChain::ResizeBuffers", hr);
	return rhift::STATUS_OK;
}

fn int swapchain_wait_handle(void* native, ulong* out)
{
	NativeSwapchain* s = native;
	if (!s.waitable) return rhift::STATUS_INTERNAL;  // core only asks for WAITABLE swapchains
	*out = (ulong)(uptr)s.waitable;
	return rhift::STATUS_OK;
}
