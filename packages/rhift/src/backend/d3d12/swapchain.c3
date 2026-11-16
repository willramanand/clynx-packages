// D3D12 presentation (M1 1.10 P): a flip-model (FLIP_DISCARD) DXGI swapchain on the host's HWND, made on the
// swapchain's ID3D12CommandQueue. Images = NativeTextures wrapping GetBuffer's ID3D12Resources (released before a
// ResizeBuffers / the swapchain release; rhift/swapchain.c3 frees them first). Present(1, 0) = FIFO. Occlusion:
// DXGI_STATUS_OCCLUDED (a success code) -> NOT_READY, then Present(0, TEST) polls before the next acquire. Callers
// hold the instance mutex. P: OPAQUE (ALPHA_MODE_IGNORE), no DComp, no waitable object (F).
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::backend::d3d12::gen;

struct NativeSwapchain
{
	NativeDevice* dev;
	void* swapchain;  // IDXGISwapChain3
}

fn int swapchain_create(void* native_device, void* native_queue, SwapchainDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeQueue* q = native_queue;
	NativeSwapchain* s = pal::mem_alloc(dev.inst.alloc, NativeSwapchain::size, NativeSwapchain::alignment) ?? null;
	if (!s) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(s, 0, NativeSwapchain::size);
	s.dev = dev;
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
		.alphaMode = gen::DXGI_ALPHA_MODE_IGNORE,
		.flags = 0,
	};
	void* factory = dev.inst.factory;
	void* sc1;
	int hr = ((gen::FnIDXGIFactory2_CreateSwapChainForHwnd)slot(factory, gen::IDXGIFACTORY2_CREATESWAPCHAINFORHWND))(
		factory, q.queue, d.window.window, &desc, null, null, &sc1);
	if (hr < 0)
	{
		pal::mem_free(dev.inst.alloc, s);
		return fail(dev.log, "IDXGIFactory2::CreateSwapChainForHwnd", hr);
	}
	s.swapchain = query(sc1, &gen::iid_IDXGISwapChain3);
	release(&sc1);
	if (!s.swapchain)
	{
		pal::mem_free(dev.inst.alloc, s);
		say(dev.log, rhift::LOG_ERROR, "IDXGISwapChain3 missing (needs Windows 10)");
		return rhift::STATUS_UNSUPPORTED;
	}
	// Rhift does not own fullscreen: keep DXGI's Alt+Enter toggle off the host's window.
	hr = ((gen::FnIDXGIFactory_MakeWindowAssociation)slot(factory, gen::IDXGIFACTORY_MAKEWINDOWASSOCIATION))(factory,
		d.window.window, gen::DXGI_MWA_NO_ALT_ENTER);
	if (hr < 0) say(dev.log, rhift::LOG_WARNING, "IDXGIFactory::MakeWindowAssociation failed: Alt+Enter stays on");
	*out = s;
	return rhift::STATUS_OK;
}

fn void swapchain_destroy(void* native)
{
	NativeSwapchain* s = native;
	if (!s) return;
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

fn int swapchain_acquire(void* native, bool test, uint* index)
{
	NativeSwapchain* s = native;
	*index = 0;
	if (test)
	{
		int hr = ((gen::FnIDXGISwapChain_Present)slot(s.swapchain, gen::IDXGISWAPCHAIN_PRESENT))(s.swapchain, 0,
			gen::DXGI_PRESENT_TEST);
		if (hr == gen::DXGI_STATUS_OCCLUDED) return rhift::STATUS_NOT_READY;
		if (hr < 0) return fail(s.dev.log, "IDXGISwapChain::Present(TEST)", hr);
	}
	*index = ((gen::FnIDXGISwapChain3_GetCurrentBackBufferIndex)slot(s.swapchain,
		gen::IDXGISWAPCHAIN3_GETCURRENTBACKBUFFERINDEX))(s.swapchain);
	return rhift::STATUS_OK;
}

<*
 Present(1, 0) under the queue's lock (it queues on the ID3D12CommandQueue after the submitted work, ordered with
 submits from other threads), then signal the next serial: the present's own GPU work (reading the back buffer) joins
 the queue's timeline, so the blocking-destroy drain before a resize / destroy also covers it (else ResizeBuffers /
 the final release race an in-flight present).
*>
fn int swapchain_present(void* native, void* native_queue)
{
	NativeSwapchain* s = native;
	NativeQueue* q = native_queue;
	q.lock.lock();
	int hr = ((gen::FnIDXGISwapChain_Present)slot(s.swapchain, gen::IDXGISWAPCHAIN_PRESENT))(s.swapchain, 1, 0);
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
	// 0 buffers / UNKNOWN format = keep the count + format given at create.
	int hr = ((gen::FnIDXGISwapChain_ResizeBuffers)slot(s.swapchain, gen::IDXGISWAPCHAIN_RESIZEBUFFERS))(s.swapchain,
		0, width, height, gen::DXGI_FORMAT_UNKNOWN, 0);
	if (!s.dev.info_queue1) drain(s.dev);
	if (hr < 0) return fail(s.dev.log, "IDXGISwapChain::ResizeBuffers", hr);
	return rhift::STATUS_OK;
}

