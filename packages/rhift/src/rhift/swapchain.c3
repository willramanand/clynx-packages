// Presentation entries (M1 1.10 P): swapchain create / destroy / acquire / present / resize / wait_handle. A swapchain
// slot (type TYPE_SWAPCHAIN, owner = device) holds a SwapchainObj; its images are ordinary device-owned TEXTURE slots
// (TextureObj.swapchain = swapchain slot + 1) each with one TEXTURE_VIEW slot in view_format (ViewObj.swapchain set),
// so command lists, barriers and submit re-checks treat them like any texture and a resize / destroy turns every old
// handle STALE (the slots are released and re-made). Host destroy on those slots -> INVALID_ARG (resource.c3).
// Frame protocol (state): IDLE -acquire-> ACQUIRED -submit listing it (queue.c3)-> SUBMITTED -present-> IDLE.
// Every entry runs under the instance mutex, except the backend acquire / present waits (SC_ACQUIRING / SC_PRESENTING
// pin the swapchain meanwhile: H.1 B4 / C7).
// H0d: optional shape (modes / DCOMP / PREMULTIPLIED / WAITABLE) is the backend's call at create (UNSUPPORTED =
// query); core keeps the SUBOPTIMAL latch (a present's suboptimal is reported at the next acquire, cleared by resize)
// and the WAITABLE rule (acquire waits on the frame-latency object only when timeout_ns != 0).
module rhift;
import rhift::pal, rhift::core::handle;

const uint SC_IDLE = 0;
const uint SC_ACQUIRED = 1;
const uint SC_SUBMITTED = 2;
const uint SC_ACQUIRING = 3;   // backend acquire running without the instance mutex (H.1 B4 / C7)
const uint SC_PRESENTING = 4;  // backend present running without the instance mutex

struct SwapchainObj
{
	uint queue;      // queue slot index (same device; queues live as long as their device)
	uint width;
	uint height;
	uint format;
	uint view_format;
	uint[4] view_formats;
	uint usage;
	uint count;      // image count
	uint state;      // SC_*
	uint flags;      // SWAPCHAIN_FLAG_* from the desc
	uint current;    // acquired image index
	bool zero;       // zero extent (resize 0): acquire -> NOT_READY
	bool occluded;   // last present said occluded: acquire tests first
	bool broken;     // image re-make failed after a resize: acquire -> OUT_OF_DATE until a good resize
	bool has_images;
	bool suboptimal; // a present reported suboptimal: the next acquire sets SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL
	uint[MAX_SWAPCHAIN_IMAGES] textures;  // image texture slot indices (valid while has_images)
	uint[MAX_SWAPCHAIN_IMAGES] views;     // their view slot indices
	NativeWindow window;  // as created (one swapchain per window per device)
	void* native;
}

<*
 Window check shared by every backend: reserved zero (else UNSUPPORTED), kind known, fields the kind does not use zero (shape first), then the
 backend's kinds: D3D12 / NONE take WIN32_HWND only; Vulkan (VK-1.10) takes WIN32_HWND (+ display = HINSTANCE),
 WAYLAND, XLIB, XCB, VK_SURFACE (whether this OS's loader has the platform surface is the backend's call:
 UNSUPPORTED). METAL_LAYER / DCOMP_VISUAL: UNSUPPORTED everywhere in T0.
*>
fn int window_check(uint backend, NativeWindow* w) @private
{
	bool vk = backend == BACKEND_VULKAN;
	switch (w.kind)
	{
		case WINDOW_WIN32_HWND:
			if (!w.window || w.window_id) return STATUS_INVALID_ARG;
			if (vk && !w.display) return STATUS_INVALID_ARG;  // vkCreateWin32SurfaceKHR needs the HINSTANCE
			return STATUS_OK;
		case WINDOW_WAYLAND:
			if (!w.display || !w.window || w.window_id) return STATUS_INVALID_ARG;
			return vk ? STATUS_OK : STATUS_UNSUPPORTED;
		case WINDOW_XLIB:
		case WINDOW_XCB:
			if (!w.display || w.window || !w.window_id) return STATUS_INVALID_ARG;
			if (w.kind == WINDOW_XCB && w.window_id > 0xFFFF_FFFF) return STATUS_INVALID_ARG;  // xcb_window_t = uint32_t
			return vk ? STATUS_OK : STATUS_UNSUPPORTED;
		case WINDOW_METAL_LAYER:
		case WINDOW_DCOMP_VISUAL:
			if (w.display || !w.window || w.window_id) return STATUS_INVALID_ARG;
			return STATUS_UNSUPPORTED;
		case WINDOW_VK_SURFACE:
			if (w.display || w.window || !w.window_id) return STATUS_INVALID_ARG;
			return vk ? STATUS_OK : STATUS_UNSUPPORTED;
		default: return STATUS_INVALID_ARG;
	}
}

fn bool same_window(NativeWindow* a, NativeWindow* b) @private
{
	return a.kind == b.kind && a.display == b.display && a.window == b.window && a.window_id == b.window_id;
}

fn int swapchain_create(Instance* inst, Device device, Queue queue, SwapchainDesc* desc, Swapchain* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = {};
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	SwapchainDesc d;
	int status = read_desc(desc, SwapchainDesc::size, SwapchainDesc::size, &d);
	if (status) return status;
	// Window reserved fields first (rhift.h NativeWindow): reserved -> UNSUPPORTED like every desc (H.2b).
	if (d.window.reserved0 || d.window.reserved1) return STATUS_UNSUPPORTED;
	// DCOMP builds its own target on an HWND (a host visual is the DCOMP_VISUAL window kind, not this): a shape rule,
	// so before the backend's window-kind support.
	if (d.composition == COMPOSITION_DCOMP && d.window.kind != WINDOW_WIN32_HWND) return STATUS_INVALID_ARG;
	status = window_check(inst.backend, &d.window);
	if (status) return status;
	if (d.flags & ~(SWAPCHAIN_FLAG_WAITABLE | SWAPCHAIN_FLAG_TEST_SUBOPTIMAL)) return STATUS_UNSUPPORTED;
	if ((d.flags & SWAPCHAIN_FLAG_TEST_SUBOPTIMAL) && !(inst.flags & INSTANCE_FLAG_TEST_HOOKS)) return STATUS_UNSUPPORTED;
	if (!(d.flags & SWAPCHAIN_FLAG_WAITABLE) && d.max_latency) return STATUS_INVALID_ARG;
	if ((d.flags & SWAPCHAIN_FLAG_WAITABLE) && (!d.max_latency || d.max_latency > 16)) return STATUS_INVALID_ARG;
	switch (d.format)
	{
		case FORMAT_BGRA8_UNORM:
		case FORMAT_RGBA8_UNORM: break;
		case FORMAT_RGBA16_FLOAT: return STATUS_UNSUPPORTED;  // HDR: F
		default: return STATUS_INVALID_ARG;
	}
	foreach (f : d.view_formats)
	{
		if (f && format_class(f) != format_class(d.format)) return STATUS_INVALID_ARG;
	}
	if (!d.view_format) d.view_format = d.format;
	if (d.view_format != d.format)
	{
		bool listed = false;
		foreach (f : d.view_formats) if (f == d.view_format) listed = true;
		if (!listed) return STATUS_INVALID_ARG;
	}
	if (!(d.usage & TEXTURE_USAGE_COLOR_ATTACHMENT)) return STATUS_INVALID_ARG;
	if (d.usage & ~TEXTURE_USAGE_ALL || d.usage & TEXTURE_USAGE_SAMPLED) return STATUS_UNSUPPORTED;
	if (!d.width || !d.height) return STATUS_INVALID_ARG;
	if (!d.image_count) d.image_count = 2;
	if (d.image_count < 2 || d.image_count > MAX_SWAPCHAIN_IMAGES) return STATUS_INVALID_ARG;
	if (d.alpha > ALPHA_PREMULTIPLIED || d.present_mode > PRESENT_IMMEDIATE || d.composition > COMPOSITION_DCOMP)
	{
		return STATUS_INVALID_ARG;
	}
	// Modes / alpha / composition / WAITABLE: the backend refuses what it cannot do (UNSUPPORTED = query).
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* dev;
	status = inst.device_slot(device, &dev);
	if (status) return status;
	Slot* q;
	status = inst.owned_slot(device, queue.v, TYPE_QUEUE, &q);
	if (status) return status;
	if (q.state >> 8 != QUEUE_GRAPHICS) return STATUS_INVALID_ARG;
	DeviceCaps caps;
	backend_device_caps(inst, dev, &caps);
	if (d.width > caps.max_texture_2d || d.height > caps.max_texture_2d) return STATUS_INVALID_ARG;
	uint owner = handle::index_of(device.v);
	// H.2d: one swapchain per window per device. DXGI / the NVIDIA ICD refuse a second one (E_ACCESSDENIED /
	// NATIVE_WINDOW_IN_USE -> INVALID_ARG in the backends, which also covers other devices / APIs); Mesa's X11 WSI
	// (lavapipe) makes it, so the rule lives here.
	for (uint i = 0; i < inst.table.high_water; i++)
	{
		Slot* other = &inst.table.slots[i];
		if (other.type != TYPE_SWAPCHAIN || other.owner != owner || !other.data) continue;
		if (same_window(&((SwapchainObj*)(uptr)other.data).window, &d.window)) return STATUS_INVALID_ARG;
	}
	ulong h = inst.table.alloc(TYPE_SWAPCHAIN, owner);
	if (!h) return STATUS_OUT_OF_MEMORY;
	uint index = handle::index_of(h);
	SwapchainObj* sc = inst.obj_alloc(SwapchainObj::size, SwapchainObj::alignment);
	if (!sc)
	{
		inst.table.release(index);
		return STATUS_OUT_OF_MEMORY;
	}
	sc.queue = handle::index_of(queue.v);
	sc.width = d.width;
	sc.height = d.height;
	sc.format = d.format;
	sc.view_format = d.view_format;
	sc.view_formats = d.view_formats;
	sc.usage = d.usage;
	sc.count = d.image_count;
	sc.flags = d.flags;
	sc.window = d.window;
	status = backend_swapchain_create(inst, dev, q, &d, &sc.native, &sc.count);
	if (!status && (!sc.count || sc.count > MAX_SWAPCHAIN_IMAGES)) status = STATUS_INTERNAL;
	if (!status) status = images_make(inst, dev, index, sc);
	if (status)
	{
		images_free(inst, sc);
		if (sc.native) backend_swapchain_destroy(inst, sc.native);
		pal::mem_free(&inst.alloc, sc);
		inst.table.release(index);
		return status;
	}
	inst.table.slots[index].data = (ulong)(uptr)sc;
	out.v = h;
	return STATUS_OK;
}

fn int swapchain_destroy(Instance* inst, Device device, Swapchain swapchain)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, swapchain.v, TYPE_SWAPCHAIN, &s);
	if (status) return status;
	uint state = ((SwapchainObj*)(uptr)s.data).state;
	if (state == SC_ACQUIRING || state == SC_PRESENTING) return STATUS_INVALID_ARG;  // in flight on another thread
	device_drain(inst, s.owner);
	resource_free(inst, s);
	inst.table.release(handle::index_of(swapchain.v));
	return STATUS_OK;
}

<*
 H.1 B4 / C7: the backend acquire (frame-latency / semaphore waits, up to timeout_ns, INFINITE allowed) runs without the
 instance mutex, so other threads' submits / recording go on meanwhile (a submit on another thread can be what frees
 the image). The swapchain is pinned in SC_ACQUIRING (destroy / resize / a second acquire -> INVALID_ARG) and the
 device in its in-call count (device_destroy waits for it, up to its 10 s bound).
*>
fn int swapchain_acquire(Instance* inst, Device device, Swapchain swapchain, ulong timeout_ns, SwapchainImage* out)
{
	uint host_size;
	int status = out_begin(out, &host_size);
	if (status) return status;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	SwapchainObj* sc;
	Slot* dev;
	status = acquire_begin(inst, device, swapchain, &sc, &dev);
	if (status) return status;
	uint index;
	ulong wait_ns;
	bool suboptimal;
	bool wait = (sc.flags & SWAPCHAIN_FLAG_WAITABLE) && timeout_ns;  // 0: the host waited (or does not pace)
	status = backend_swapchain_acquire(inst, sc.native, sc.occluded, timeout_ns, wait, &index, &wait_ns, &suboptimal);
	inst.lock.lock();
	defer inst.lock.unlock();
	dev.thread--;  // device_leave, under the mutex already held
	sc.state = SC_IDLE;
	if (status == STATUS_NOT_READY) return status;  // still occluded
	sc.occluded = false;
	if (status) return status;
	if (index >= sc.count)
	{
		// H.1 A6: the backend holds an acquired image the core cannot name: give it back (state stays IDLE).
		backend_swapchain_drop(inst, sc.native);
		return STATUS_INTERNAL;
	}
	sc.state = SC_ACQUIRED;
	sc.current = index;
	SwapchainImage img;
	img.index = index;
	Slot* t = &inst.table.slots[sc.textures[index]];
	Slot* v = &inst.table.slots[sc.views[index]];
	img.texture.v = handle::make(TYPE_TEXTURE, t.generation, sc.textures[index]);
	img.view.v = handle::make(TYPE_TEXTURE_VIEW, v.generation, sc.views[index]);
	img.wait_ns = wait_ns;
	img.flags = sc.suboptimal || suboptimal ? SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL : 0;
	img.image_count = sc.count;
	sc.suboptimal = false;  // reported once per event
	out_finish(out, host_size, &img, SwapchainImage::size);
	return STATUS_OK;
}

<*
 Under the mutex: the swapchain's acquire preconditions, then pin it (SC_ACQUIRING) + enter the device.
*>
fn int acquire_begin(Instance* inst, Device device, Swapchain swapchain, SwapchainObj** out, Slot** dev) @private
{
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, swapchain.v, TYPE_SWAPCHAIN, &s);
	if (status) return status;
	SwapchainObj* sc = (SwapchainObj*)(uptr)s.data;
	if (sc.state != SC_IDLE) return STATUS_INVALID_ARG;  // one image at a time (also: an acquire / present in flight)
	if (sc.zero) return STATUS_NOT_READY;
	if (sc.broken || !sc.has_images) return STATUS_OUT_OF_DATE;
	sc.state = SC_ACQUIRING;
	*dev = &inst.table.slots[s.owner];
	inst.device_enter(*dev);
	*out = sc;
	return STATUS_OK;
}

<*
 H.1 B4 / C7: the backend present (a vsync'd present can block up to a vblank; the backend's queue lock orders it with
 other submits) runs without the instance mutex, pinned in SC_PRESENTING + the device's in-call count like acquire.
*>
fn int swapchain_present(Instance* inst, Device device, Swapchain swapchain)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	SwapchainObj* sc;
	Slot* dev;
	Slot* q;
	{
		inst.lock.lock();
		defer inst.lock.unlock();
		Slot* s;
		int status = inst.owned_slot(device, swapchain.v, TYPE_SWAPCHAIN, &s);
		if (status) return status;
		sc = (SwapchainObj*)(uptr)s.data;
		if (sc.state != SC_SUBMITTED) return STATUS_INVALID_ARG;  // nothing acquired, or acquired but never submitted
		sc.state = SC_PRESENTING;
		q = &inst.table.slots[sc.queue];  // queues live as long as their device (in-call count below)
		dev = &inst.table.slots[s.owner];
		inst.device_enter(dev);
	}
	bool suboptimal;
	int status = backend_swapchain_present(inst, sc.native, q, &suboptimal);
	inst.lock.lock();
	defer inst.lock.unlock();
	dev.thread--;
	sc.state = SC_IDLE;  // released whatever the result
	if (status == STATUS_NOT_READY) sc.occluded = true;
	if (!status && (suboptimal || sc.flags & SWAPCHAIN_FLAG_TEST_SUBOPTIMAL)) sc.suboptimal = true;
	return status;
}

fn int swapchain_resize(Instance* inst, Device device, Swapchain swapchain, uint width, uint height)
{
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, swapchain.v, TYPE_SWAPCHAIN, &s);
	if (status) return status;
	SwapchainObj* sc = (SwapchainObj*)(uptr)s.data;
	if (sc.state == SC_SUBMITTED) return STATUS_INVALID_ARG;  // present it first
	if (sc.state == SC_ACQUIRING || sc.state == SC_PRESENTING) return STATUS_INVALID_ARG;  // in flight on another thread
	Slot* dev;
	inst.device_slot(device, &dev);
	DeviceCaps caps;
	backend_device_caps(inst, dev, &caps);
	if (width > caps.max_texture_2d || height > caps.max_texture_2d) return STATUS_INVALID_ARG;
	if (sc.state == SC_ACQUIRED)
	{
		// H.1 A3: an acquired, never submitted image is given back (the window resized mid-frame).
		backend_swapchain_drop(inst, sc.native);
		sc.state = SC_IDLE;
	}
	device_drain(inst, s.owner);
	images_free(inst, sc);
	sc.width = width;
	sc.height = height;
	sc.occluded = false;
	sc.suboptimal = false;
	if (!width || !height)
	{
		// Minimized: keep the native buffers (DXGI refuses a zero resize); acquire -> NOT_READY until a real extent.
		sc.zero = true;
		return STATUS_OK;
	}
	sc.zero = false;
	status = backend_swapchain_resize(inst, sc.native, width, height, &sc.count);
	if (!status && (!sc.count || sc.count > MAX_SWAPCHAIN_IMAGES)) status = STATUS_INTERNAL;
	if (!status) status = images_make(inst, dev, handle::index_of(swapchain.v), sc);
	if (status) images_free(inst, sc);
	sc.broken = status != STATUS_OK;
	return status;
}

fn int swapchain_wait_handle(Instance* inst, Device device, Swapchain swapchain, ulong* out)
{
	if (!out) return STATUS_INVALID_ARG;
	*out = 0;
	if (!instance_ok(inst)) return STATUS_INVALID_ARG;
	inst.lock.lock();
	defer inst.lock.unlock();
	Slot* s;
	int status = inst.owned_slot(device, swapchain.v, TYPE_SWAPCHAIN, &s);
	if (status) return status;
	SwapchainObj* sc = (SwapchainObj*)(uptr)s.data;
	if (!(sc.flags & SWAPCHAIN_FLAG_WAITABLE)) return STATUS_INVALID_ARG;
	return backend_swapchain_wait_handle(inst, sc.native, out);
}

<*
 Make the image texture + view slots of `sc` (slot `index`) from the backend's current buffers. On failure the made
 ones stay recorded for images_free.
*>
fn int images_make(Instance* inst, Slot* dev, uint index, SwapchainObj* sc) @private
{
	uint owner = inst.table.slots[index].owner;
	sc.has_images = true;
	for (uint i = 0; i < sc.count; i++)
	{
		sc.textures[i] = handle::NO_SLOT;
		sc.views[i] = handle::NO_SLOT;
	}
	for (uint i = 0; i < sc.count; i++)
	{
		ulong th = inst.table.alloc(TYPE_TEXTURE, owner);
		if (!th) return STATUS_OUT_OF_MEMORY;
		uint ti = handle::index_of(th);
		TextureObj* t = inst.obj_alloc(TextureObj::size, TextureObj::alignment);
		if (!t)
		{
			inst.table.release(ti);
			return STATUS_OUT_OF_MEMORY;
		}
		t.format = sc.format;
		t.usage = sc.usage;
		t.width = sc.width;
		t.height = sc.height;
		t.mips = 1;
		t.view_formats = sc.view_formats;
		t.swapchain = index + 1;
		inst.table.slots[ti].data = (ulong)(uptr)t;
		sc.textures[i] = ti;
		int status = backend_swapchain_image(inst, dev, sc.native, i, &t.native);
		if (status) return status;
		ulong vh = inst.table.alloc(TYPE_TEXTURE_VIEW, owner);
		if (!vh) return STATUS_OUT_OF_MEMORY;
		uint vi = handle::index_of(vh);
		ViewObj* v = inst.obj_alloc(ViewObj::size, ViewObj::alignment);
		if (!v)
		{
			inst.table.release(vi);
			return STATUS_OUT_OF_MEMORY;
		}
		v.texture = ti;
		v.format = sc.view_format;
		v.mip_count = 1;
		v.swapchain = true;
		inst.table.slots[vi].data = (ulong)(uptr)v;
		sc.views[i] = vi;
		status = backend_view_create(inst, dev, t.native, sc.usage, sc.view_format, 0, 1, &v.native);
		if (status) return status;
	}
	return STATUS_OK;
}

<*
 Release the image slots of `sc` (each texture's views first, host-made ones included); the native buffers' last
 references go with them. Caller drained the queue.
*>
fn void images_free(Instance* inst, SwapchainObj* sc) @private
{
	if (!sc.has_images) return;
	for (uint i = 0; i < sc.count; i++)
	{
		uint ti = sc.textures[i];
		if (ti == handle::NO_SLOT) continue;
		texture_free_views(inst, ti);
		resource_free(inst, &inst.table.slots[ti]);
		inst.table.release(ti);
	}
	sc.has_images = false;
}

<*
 resource_free arm: images, then the native swapchain, then the object.
*>
fn void swapchain_free(Instance* inst, SwapchainObj* sc)
{
	if (sc.state == SC_ACQUIRED) backend_swapchain_drop(inst, sc.native);  // H.1 A3: destroy mid-frame
	images_free(inst, sc);
	backend_swapchain_destroy(inst, sc.native);
	pal::mem_free(&inst.alloc, sc);
}

<*
 queue_submit (caller holds the instance mutex): every swapchain live, of `q`'s device (else WRONG_DEVICE), made on
 `q`, holding an acquired image, listed once (else INVALID_ARG). `handles` = the host array, copied first.
*>
fn int submit_swapchains_check(Instance* inst, Slot* q, uint q_index, Swapchain* list, uint count,
	SwapchainObj** objs)
{
	ulong[MAX_SUBMIT_SWAPCHAINS] handles;
	if (count) pal::mem_copy(&handles, list, (usz)count * Swapchain::size);  // host array: any alignment
	for (uint i = 0; i < count; i++)
	{
		Slot* s;
		int status = check_status(inst.table.lookup(handles[i], TYPE_SWAPCHAIN, &s));
		if (status) return status;
		if (s.owner != q.owner) return STATUS_WRONG_DEVICE;
		SwapchainObj* sc = (SwapchainObj*)(uptr)s.data;
		if (sc.queue != q_index || sc.state != SC_ACQUIRED) return STATUS_INVALID_ARG;
		for (uint j = 0; j < i; j++) if (handles[j] == handles[i]) return STATUS_INVALID_ARG;
		objs[i] = sc;
	}
	return STATUS_OK;
}
