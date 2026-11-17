// Vulkan presentation (VK-1.10, mirror of D3D12 1.10 P): a VkSurfaceKHR from the host's window (WIN32_HWND, XLIB,
// XCB, WAYLAND; VK_SURFACE = UNSUPPORTED until instance export / adopt, H.1 C3) + a VkSwapchainKHR on it (FIFO / MAILBOX /
// IMMEDIATE when the surface offers the mode, OPAQUE / INHERIT or PRE_MULTIPLIED composite alpha, SRGB_NONLINEAR, the core's image format; MUTABLE_FORMAT + a format list when a view format
// differs: VK_KHR_swapchain_mutable_format). Images = NativeTextures borrowing the swapchain's VkImages.
// Sync per frame: acquire signals a binary semaphore from a ring of MAX_SWAPCHAIN_IMAGES + 1 (a slot is reused only
// after the queue timeline passed the submit that waited on it); the submit listing the swapchain waits on it
// (ALL_COMMANDS; barrier.c3 also gives swapchain-image transitions a COLOR_ATTACHMENT_OUTPUT source so they chain
// after it) and signals the image's binary present semaphore, which vkQueuePresentKHR waits on (present takes binary
// semaphores only, so the queue timeline cannot be used there). Present is not on the timeline: resize / destroy idle
// the queue first (vkQueueWaitIdle under the queue lock) before touching the swapchain or its semaphores.
// Status map: SUBOPTIMAL = OK (an image was acquired / the present was queued) + the suboptimal out flag (H0d: core
// sets RhiftSwapchainImage SUBOPTIMAL at this / the next acquire; INFO logged once per swapchain extent); OUT_OF_DATE with a zero surface extent
// (minimized) = NOT_READY, else OUT_OF_DATE; acquire VK_TIMEOUT / VK_NOT_READY = TIMEOUT. A requested extent outside the
// surface's [min, max] image extent = OUT_OF_DATE (core image sizes are the host's: never clamped behind its back).
// H0d refusals (create = query, INFO reason): composition DCOMP; WAITABLE (M1-OC8: no OS wait object; open:
// VK_KHR_present_wait could pace acquire later, no handle either way); a mode / PRE_MULTIPLIED the surface lacks.
// Callers hold the instance mutex.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::backend::vulkan::gen;

const uint ACQUIRE_RING = rhift::MAX_SWAPCHAIN_IMAGES + 1;
const uint MAX_SURFACE_FORMATS = 256;
const uint EXTENT_ANY = 0xFFFF_FFFF;  // currentExtent "the swapchain decides"

struct NativeSwapchain
{
	NativeDevice* dev;
	NativeQueue* q;
	gen::VkSurfaceKHR surface;
	bool own_surface;            // false for WINDOW_VK_SURFACE (the host's)
	gen::VkSwapchainKHR swapchain;
	gen::VkFormat format;
	gen::VkFormat[rhift::MAX_VIEW_FORMATS + 1] view_formats;
	uint view_format_count;      // > 1 → MUTABLE_FORMAT + format list
	uint usage;                  // VkImageUsageFlags
	gen::VkCompositeAlphaFlagBitsKHR alpha;
	gen::VkPresentModeKHR mode;
	uint requested;              // image count asked for
	uint count;
	gen::VkImage[rhift::MAX_SWAPCHAIN_IMAGES] images;
	gen::VkSemaphore[rhift::MAX_SWAPCHAIN_IMAGES] present;  // per image: submit signals, present waits
	gen::VkSemaphore[ACQUIRE_RING] acquire;
	ulong[ACQUIRE_RING] acquire_serial;  // serial of the submit that waited on the slot (0 = none yet)
	uint next_acquire;
	uint frame_acquire;          // slot the current acquired image signaled
	uint current;                // acquired image index
	bool suboptimal_logged;
}

fn int unsupported(NativeDevice* dev, char[] why) @private
{
	say(dev.log, rhift::LOG_INFO, "swapchain_create UNSUPPORTED: ", why);
	return rhift::STATUS_UNSUPPORTED;
}

fn int swapchain_create(void* native_device, void* native_queue, SwapchainDesc* d, void** out, uint* count)
{
	*out = null;
	NativeDevice* dev = native_device;
	if (!dev.swapchain) return rhift::STATUS_UNSUPPORTED;  // no surface extension / VK_KHR_swapchain on this setup
	if (d.composition == rhift::COMPOSITION_DCOMP) return unsupported(dev, "composition DCOMP is D3D12 only");
	if (d.flags & rhift::SWAPCHAIN_FLAG_WAITABLE) return unsupported(dev, "WAITABLE: no OS frame-latency object (M1-OC8)");
	NativeSwapchain* s = pal::mem_alloc(dev.inst.alloc, NativeSwapchain::size, NativeSwapchain::alignment) ?? null;
	if (!s) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(s, 0, NativeSwapchain::size);
	s.dev = dev;
	s.q = native_queue;
	s.requested = *count;
	int status = make_surface(s, &d.window);
	if (!status) status = pick_config(s, d);
	if (!status) status = make_semaphores(s);
	if (!status) status = build(s, d.width, d.height);
	if (status)
	{
		swapchain_free(s);
		return status;
	}
	*count = s.count;
	*out = s;
	return rhift::STATUS_OK;
}

fn int make_surface(NativeSwapchain* s, NativeWindow* w) @private
{
	NativeInstance* ni = s.dev.inst;
	gen::VkResult r;
	switch (w.kind)
	{
		case rhift::WINDOW_VK_SURFACE:
			// H.1 C3: a host surface comes from the host's VkInstance, never Rhift's (no instance export / adopt
			// yet), so using it breaks VkSurfaceKHR commonparent rules. UNSUPPORTED until adopt / export lands.
			say(s.dev.log, rhift::LOG_INFO, "swapchain: WINDOW_VK_SURFACE unsupported (surface of a foreign VkInstance)");
			return rhift::STATUS_UNSUPPORTED;
		case rhift::WINDOW_WIN32_HWND:
			if (!ni.win32_surface) return rhift::STATUS_UNSUPPORTED;
			gen::VkWin32SurfaceCreateInfoKHR info = { .sType = gen::VK_STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR,
				.hinstance = w.display, .hwnd = w.window };
			r = ni.vki.createWin32SurfaceKHR(ni.instance, &info, null, &s.surface);
		case rhift::WINDOW_XLIB:
			if (!ni.xlib_surface) return rhift::STATUS_UNSUPPORTED;
			gen::VkXlibSurfaceCreateInfoKHR info = { .sType = gen::VK_STRUCTURE_TYPE_XLIB_SURFACE_CREATE_INFO_KHR,
				.dpy = w.display, .window = w.window_id };
			r = ni.vki.createXlibSurfaceKHR(ni.instance, &info, null, &s.surface);
		case rhift::WINDOW_XCB:
			if (!ni.xcb_surface) return rhift::STATUS_UNSUPPORTED;
			gen::VkXcbSurfaceCreateInfoKHR info = { .sType = gen::VK_STRUCTURE_TYPE_XCB_SURFACE_CREATE_INFO_KHR,
				.connection = w.display, .window = (uint)w.window_id };  // core: window_id fits uint32_t
			r = ni.vki.createXcbSurfaceKHR(ni.instance, &info, null, &s.surface);
		case rhift::WINDOW_WAYLAND:
			if (!ni.wayland_surface) return rhift::STATUS_UNSUPPORTED;
			gen::VkWaylandSurfaceCreateInfoKHR info = { .sType = gen::VK_STRUCTURE_TYPE_WAYLAND_SURFACE_CREATE_INFO_KHR,
				.display = w.display, .surface = w.window };
			r = ni.vki.createWaylandSurfaceKHR(ni.instance, &info, null, &s.surface);
		default: return rhift::STATUS_UNSUPPORTED;  // core already refused the rest
	}
	r = made(r, (ulong)s.surface != 0);  // H.3j G27: the loader dereferences the surface on every query
	if (r != gen::VK_SUCCESS)
	{
		s.surface = (gen::VkSurfaceKHR)0;
		return fail(s.dev.log, "vkCreate*SurfaceKHR", r);
	}
	s.own_surface = true;
	return rhift::STATUS_OK;
}

<*
 The swapchain's view-format list: `base` first, then each host view format (UNDEFINED = empty slot) not listed yet.
 Returns the count (1 = no other view format: no MUTABLE_FORMAT).
*>
fn uint view_format_list(gen::VkFormat base, gen::VkFormat[rhift::MAX_VIEW_FORMATS]* host,
	gen::VkFormat[rhift::MAX_VIEW_FORMATS + 1]* out)
{
	(*out)[0] = base;
	uint count = 1;
	foreach (vf : *host)
	{
		if (vf == gen::VK_FORMAT_UNDEFINED) continue;
		bool dup;
		for (uint i = 0; i < count; i++) if ((*out)[i] == vf) dup = true;
		if (!dup) (*out)[count++] = vf;
	}
	return count;
}

<*
 H.2d: view formats other than the image format need VK_KHR_swapchain_mutable_format (create refuses UNSUPPORTED
 without it; every driver rhift runs on has it, so only the unit test drives the refusal).
*>
fn bool view_formats_refused(uint count, bool mutable_ext) => count > 1 && !mutable_ext;

<*
 Surface checks done once at create: the queue family can present to it, the format (SRGB_NONLINEAR) + usage +
 composite alpha are offered, view formats need the mutable-format extension when they differ.
*>
fn int pick_config(NativeSwapchain* s, SwapchainDesc* d) @private
{
	NativeDevice* dev = s.dev;
	NativeInstance* ni = dev.inst;
	gen::VkBool32 supported;
	gen::VkResult r = ni.vki.getPhysicalDeviceSurfaceSupportKHR(dev.physical, dev.graphics_family, s.surface, &supported);
	if (r != gen::VK_SUCCESS) return fail(dev.log, "vkGetPhysicalDeviceSurfaceSupportKHR", r);
	if (!supported)
	{
		say(dev.log, rhift::LOG_WARNING, "swapchain: the graphics queue family cannot present to this surface");
		return rhift::STATUS_UNSUPPORTED;
	}
	s.format = vk_format(d.format);
	uint n;
	r = ni.vki.getPhysicalDeviceSurfaceFormatsKHR(dev.physical, s.surface, &n, null);
	if (r != gen::VK_SUCCESS) return fail(dev.log, "vkGetPhysicalDeviceSurfaceFormatsKHR", r);
	if (n > MAX_SURFACE_FORMATS) n = MAX_SURFACE_FORMATS;  // H.3j E18
	gen::VkSurfaceFormatKHR* formats = pal::mem_alloc(ni.alloc, (usz)(n ? n : 1) * gen::VkSurfaceFormatKHR::size,
		gen::VkSurfaceFormatKHR::alignment) ?? null;
	if (!formats) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(ni.alloc, formats);
	pal::mem_set(formats, 0, (usz)(n ? n : 1) * gen::VkSurfaceFormatKHR::size);  // H.3j: a skipped slot reads UNDEFINED
	uint cap = n;
	r = ni.vki.getPhysicalDeviceSurfaceFormatsKHR(dev.physical, s.surface, &n, formats);
	if (r != gen::VK_SUCCESS && r != gen::VK_INCOMPLETE) return fail(dev.log, "vkGetPhysicalDeviceSurfaceFormatsKHR", r);
	bool found;
	for (uint i = 0; i < n && i < cap; i++)  // H.2e / H.3j E19: 2nd count never trusted past the allocation
	{
		if (formats[i].format == s.format && formats[i].colorSpace == gen::VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) found = true;
	}
	if (!found)
	{
		say(dev.log, rhift::LOG_WARNING, "swapchain: surface does not offer the image format (SRGB_NONLINEAR)");
		return rhift::STATUS_UNSUPPORTED;
	}
	gen::VkFormat[rhift::MAX_VIEW_FORMATS] host;
	foreach (i, f : d.view_formats) host[i] = f ? vk_format(f) : gen::VK_FORMAT_UNDEFINED;
	s.view_format_count = view_format_list(s.format, &host, &s.view_formats);
	if (view_formats_refused(s.view_format_count, dev.mutable_format))
	{
		say(dev.log, rhift::LOG_WARNING, "swapchain: view formats need ", cstr(gen::VK_KHR_SWAPCHAIN_MUTABLE_FORMAT_EXTENSION_NAME));
		return rhift::STATUS_UNSUPPORTED;
	}
	gen::VkSurfaceCapabilitiesKHR caps;
	r = ni.vki.getPhysicalDeviceSurfaceCapabilitiesKHR(dev.physical, s.surface, &caps);
	if (r != gen::VK_SUCCESS) return fail(dev.log, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR", r);
	s.usage = image_usage(d.usage);
	if ((caps.supportedUsageFlags & s.usage) != s.usage)
	{
		say(dev.log, rhift::LOG_WARNING, "swapchain: surface does not offer the requested image usage");
		return rhift::STATUS_UNSUPPORTED;
	}
	if (d.alpha == rhift::ALPHA_PREMULTIPLIED)
	{
		if (!(caps.supportedCompositeAlpha & gen::VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR))
		{
			return unsupported(dev, "PREMULTIPLIED: surface does not offer VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR");
		}
		s.alpha = gen::VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR;
	}
	else if (caps.supportedCompositeAlpha & gen::VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR)
	{
		s.alpha = gen::VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
	}
	else if (caps.supportedCompositeAlpha & gen::VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR)
	{
		s.alpha = gen::VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR;  // the window system's own (opaque window) setting
	}
	else
	{
		say(dev.log, rhift::LOG_WARNING, "swapchain: surface offers neither OPAQUE nor INHERIT composite alpha");
		return rhift::STATUS_UNSUPPORTED;
	}
	return pick_mode(s, d.present_mode);
}

<*
 FIFO: always supported (spec). MAILBOX / IMMEDIATE: only when the surface lists the mode.
*>
fn int pick_mode(NativeSwapchain* s, uint present_mode) @private
{
	NativeDevice* dev = s.dev;
	s.mode = gen::VK_PRESENT_MODE_FIFO_KHR;
	if (present_mode == rhift::PRESENT_FIFO) return rhift::STATUS_OK;
	gen::VkPresentModeKHR want = present_mode == rhift::PRESENT_MAILBOX ? gen::VK_PRESENT_MODE_MAILBOX_KHR
		: gen::VK_PRESENT_MODE_IMMEDIATE_KHR;
	gen::VkPresentModeKHR[16] modes;
	uint n = modes.len;
	gen::VkResult r = dev.inst.vki.getPhysicalDeviceSurfacePresentModesKHR(dev.physical, s.surface, &n, &modes[0]);
	if (r != gen::VK_SUCCESS && r != gen::VK_INCOMPLETE) return fail(dev.log, "vkGetPhysicalDeviceSurfacePresentModesKHR", r);
	for (uint i = 0; i < n && i < modes.len; i++)  // H.2e / H.3j E20: driver count never trusted past modes[16]
	{
		if (modes[i] == want)
		{
			s.mode = want;
			return rhift::STATUS_OK;
		}
	}
	return unsupported(dev, present_mode == rhift::PRESENT_MAILBOX ? "MAILBOX: surface does not offer VK_PRESENT_MODE_MAILBOX_KHR"
		: "IMMEDIATE: surface does not offer VK_PRESENT_MODE_IMMEDIATE_KHR");
}

fn int make_semaphores(NativeSwapchain* s) @private
{
	NativeDevice* dev = s.dev;
	gen::VkSemaphoreCreateInfo info = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
	for (uint i = 0; i < ACQUIRE_RING + rhift::MAX_SWAPCHAIN_IMAGES; i++)
	{
		gen::VkSemaphore* sem = i < ACQUIRE_RING ? &s.acquire[i] : &s.present[i - ACQUIRE_RING];
		gen::VkResult r = dev.vkd.createSemaphore(dev.device, &info, null, sem);
		r = made(r, (ulong)*sem != 0);  // H.3j G21
		if (r != gen::VK_SUCCESS)
		{
			*sem = (gen::VkSemaphore)0;
			return fail(dev.log, "vkCreateSemaphore(binary)", r);
		}
		dev.live_children++;
	}
	return rhift::STATUS_OK;
}

<*
 (Re)make the VkSwapchainKHR at `width` x `height` (old one retired through oldSwapchain, then destroyed: the queue is
 idle) and fetch its images.
*>
fn int build(NativeSwapchain* s, uint width, uint height) @private
{
	NativeDevice* dev = s.dev;
	NativeInstance* ni = dev.inst;
	gen::VkSurfaceCapabilitiesKHR caps;
	gen::VkResult r = ni.vki.getPhysicalDeviceSurfaceCapabilitiesKHR(dev.physical, s.surface, &caps);
	if (r != gen::VK_SUCCESS) return fail(dev.log, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR", r);
	if (width < caps.minImageExtent.width || width > caps.maxImageExtent.width
		|| height < caps.minImageExtent.height || height > caps.maxImageExtent.height)
	{
		// The window's size moved on (or it is minimized: max 0): the host resizes again with the new extent.
		say(dev.log, rhift::LOG_WARNING, "swapchain: extent outside the surface's current image extent: OUT_OF_DATE");
		return rhift::STATUS_OUT_OF_DATE;
	}
	uint want = s.requested < caps.minImageCount ? caps.minImageCount : s.requested;
	if (caps.maxImageCount && want > caps.maxImageCount) want = caps.maxImageCount;
	if (want > rhift::MAX_SWAPCHAIN_IMAGES)  // H.3j E21
	{
		return unsupported(dev, "the surface needs more images than RHIFT_MAX_SWAPCHAIN_IMAGES (this present mode)");
	}
	gen::VkImageFormatListCreateInfo list = {
		.sType = gen::VK_STRUCTURE_TYPE_IMAGE_FORMAT_LIST_CREATE_INFO,
		.viewFormatCount = s.view_format_count,
		.pViewFormats = &s.view_formats[0],
	};
	bool mutable = s.view_format_count > 1;
	gen::VkSwapchainKHR old = s.swapchain;
	gen::VkSwapchainCreateInfoKHR info = {
		.sType = gen::VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
		.pNext = mutable ? &list : null,
		.flags = mutable ? gen::VK_SWAPCHAIN_CREATE_MUTABLE_FORMAT_BIT_KHR : 0,
		.surface = s.surface,
		.minImageCount = want,
		.imageFormat = s.format,
		.imageColorSpace = gen::VK_COLOR_SPACE_SRGB_NONLINEAR_KHR,
		.imageExtent = { .width = width, .height = height },
		.imageArrayLayers = 1,
		.imageUsage = s.usage,
		.imageSharingMode = gen::VK_SHARING_MODE_EXCLUSIVE,
		.preTransform = caps.currentTransform,
		.compositeAlpha = s.alpha,
		.presentMode = s.mode,
		// COPY_SRC: the host may read the image back (golden), so obscured pixels must stay defined.
		.clipped = s.usage & gen::VK_IMAGE_USAGE_TRANSFER_SRC_BIT ? gen::VK_FALSE : gen::VK_TRUE,
		.oldSwapchain = old,
	};
	gen::VkSwapchainKHR created;
	r = dev.vkd.createSwapchainKHR(dev.device, &info, null, &created);
	r = made(r, (ulong)created != 0);  // H.3j G22
	if (old)
	{
		dev.vkd.destroySwapchainKHR(dev.device, old, null);  // retired either way (spec: old is retired by the call)
		dev.live_children--;
		s.swapchain = (gen::VkSwapchainKHR)0;
		s.count = 0;
	}
	if (r != gen::VK_SUCCESS)
	{
		if (r == gen::VK_ERROR_OUT_OF_DATE_KHR) return rhift::STATUS_OUT_OF_DATE;
		return fail(dev.log, "vkCreateSwapchainKHR", r);
	}
	s.swapchain = created;
	dev.live_children++;
	uint n;
	r = dev.vkd.getSwapchainImagesKHR(dev.device, s.swapchain, &n, null);
	if (r != gen::VK_SUCCESS) return fail(dev.log, "vkGetSwapchainImagesKHR", r);
	if (!n)  // H.3j E22: no image to present
	{
		say(dev.log, rhift::LOG_ERROR, "vkGetSwapchainImagesKHR returned 0 images (driver contract)");
		return rhift::STATUS_INTERNAL;
	}
	if (n > rhift::MAX_SWAPCHAIN_IMAGES)  // H.3j E22: images[] / present[] hold MAX
	{
		return unsupported(dev, "the driver made more images than RHIFT_MAX_SWAPCHAIN_IMAGES (this present mode)");
	}
	uint cap = n;
	// H.3j G24: a resize leaves the destroyed swapchain's handles in images[]; a slot the driver does not write must
	// read null (refused below), never a dead image. Only [0, cap) can reach s.count (G23).
	pal::mem_set(&s.images[0], 0, (usz)cap * gen::VkImage::size);
	r = dev.vkd.getSwapchainImagesKHR(dev.device, s.swapchain, &n, &s.images[0]);
	if (r != gen::VK_SUCCESS) return fail(dev.log, "vkGetSwapchainImagesKHR", r);
	if (!n || n > cap)  // H.3j G23: s.count indexes images[] / present[]
	{
		say(dev.log, rhift::LOG_ERROR, !n ? "vkGetSwapchainImagesKHR returned 0 images (driver contract)"
			: "vkGetSwapchainImagesKHR: second count past the first (driver contract)");
		return rhift::STATUS_INTERNAL;
	}
	for (uint i = 0; i < n; i++)
	{
		if (s.images[i]) continue;
		say(dev.log, rhift::LOG_ERROR, "vkGetSwapchainImagesKHR returned a null image (driver contract)");  // H.3j G24
		return rhift::STATUS_INTERNAL;
	}
	s.count = n;
	return rhift::STATUS_OK;
}

<*
 Present's semaphore wait is a queue operation the timeline does not cover: wait-idle, bounded first (H.1 C16).
*>
fn bool idle_queue(NativeSwapchain* s) @private
{
	s.q.lock.lock();
	bool idle = queue_idle(s.q, IDLE_WAIT_NS);
	s.q.lock.unlock();
	return idle;
}

const ulong IDLE_WAIT_NS = 10_000_000_000;  // swapchain destroy / resize: same bound as core's destroy drain

fn void swapchain_destroy(void* native)
{
	NativeSwapchain* s = native;
	if (!s) return;
	if (!idle_queue(s))
	{
		// H.1 C16: the swapchain + its semaphores (+ an own surface) may still be in use: leak them; the device and
		// instance follow (wedged).
		s.dev.wedged = true;
		pal::mem_free(s.dev.inst.alloc, s);
		return;
	}
	swapchain_free(s);
}

fn void swapchain_free(NativeSwapchain* s) @private
{
	NativeDevice* dev = s.dev;
	NativeInstance* ni = dev.inst;
	if (s.swapchain)
	{
		dev.vkd.destroySwapchainKHR(dev.device, s.swapchain, null);
		dev.live_children--;
	}
	foreach (&sem : s.acquire) destroy_semaphore(dev, sem);
	foreach (&sem : s.present) destroy_semaphore(dev, sem);
	if (s.own_surface && s.surface) ni.vki.destroySurfaceKHR(ni.instance, s.surface, null);
	pal::mem_free(ni.alloc, s);
}

<*
 NativeTexture borrowing image `index` (texture_destroy leaves the VkImage to the swapchain).
*>
fn int swapchain_image(void* native, uint index, void** out)
{
	*out = null;
	NativeSwapchain* s = native;
	NativeDevice* dev = s.dev;
	if (index >= s.count) return rhift::STATUS_INTERNAL;
	NativeTexture* t = pal::mem_alloc(dev.inst.alloc, NativeTexture::size, NativeTexture::alignment) ?? null;
	if (!t) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(t, 0, NativeTexture::size);
	t.dev = dev;
	t.image = s.images[index];
	t.swapchain = true;
	*out = t;
	return rhift::STATUS_OK;
}

<*
 Surface extent 0 x 0 now (minimized / hidden window): OUT_OF_DATE then reads as NOT_READY.
*>
fn bool zero_extent(NativeSwapchain* s) @private
{
	gen::VkSurfaceCapabilitiesKHR caps;
	gen::VkResult r = s.dev.inst.vki.getPhysicalDeviceSurfaceCapabilitiesKHR(s.dev.physical, s.surface, &caps);
	return r == gen::VK_SUCCESS && (!caps.currentExtent.width || !caps.currentExtent.height);
}

<*
 SUBOPTIMAL seen: the caller reports it through RhiftSwapchainImage.flags; INFO once per swapchain extent (re-armed by
 resize), never per frame.
*>
fn void note_suboptimal(NativeSwapchain* s, bool* suboptimal) @private
{
	*suboptimal = true;
	if (s.suboptimal_logged) return;
	s.suboptimal_logged = true;
	say(s.dev.log, rhift::LOG_INFO, "swapchain SUBOPTIMAL (flag set at acquire): the host should resize to the window extent");
}

<*
 H.1 C7 shared deadline (pure; unit-tested): what the acquire may still wait after the slot's queue wait that began at
 start and ended at now. 0 (poll) and INFINITE pass through; a finite timeout gets deadline - now, 0 once past it, so
 the two waits together stay about timeout_ns, never 2x. Deadline saturates at ulong::max.
*>
fn ulong acquire_left(ulong timeout_ns, ulong start, ulong now)
{
	if (!timeout_ns || timeout_ns == rhift::TIMEOUT_INFINITE) return timeout_ns;
	ulong deadline = timeout_ns > ulong::max - start ? ulong::max : start + timeout_ns;
	return now < deadline ? deadline - now : 0;
}

fn int swapchain_acquire(void* native, bool test, ulong timeout_ns, uint* index, bool* suboptimal)
{
	NativeSwapchain* s = native;
	NativeDevice* dev = s.dev;
	*index = 0;
	*suboptimal = false;
	if (test && zero_extent(s)) return rhift::STATUS_NOT_READY;  // still minimized
	uint slot = s.next_acquire;
	// The slot's semaphore must have no pending wait: the submit that consumed it last has to be done. H.1 C7: one
	// deadline covers both waits (the acquire gets what the queue wait left).
	if (s.acquire_serial[slot])
	{
		ulong start = pal::time_now_ns();
		int status = queue_wait(s.q, s.acquire_serial[slot], timeout_ns);
		if (status) return status;
		timeout_ns = acquire_left(timeout_ns, start, pal::time_now_ns());
	}
	uint i;
	gen::VkResult r = dev.vkd.acquireNextImageKHR(dev.device, s.swapchain, timeout_ns, s.acquire[slot], (gen::VkFence)0, &i);
	switch (r)
	{
		case gen::VK_SUCCESS: break;
		case gen::VK_SUBOPTIMAL_KHR: note_suboptimal(s, suboptimal);
		case gen::VK_TIMEOUT:
		case gen::VK_NOT_READY: return rhift::STATUS_TIMEOUT;
		case gen::VK_ERROR_OUT_OF_DATE_KHR: return zero_extent(s) ? rhift::STATUS_NOT_READY : rhift::STATUS_OUT_OF_DATE;
		default: return fail(dev.log, "vkAcquireNextImageKHR", r);
	}
	s.acquire_serial[slot] = 0;
	s.frame_acquire = slot;
	s.next_acquire = (slot + 1) % ACQUIRE_RING;
	if (i >= s.count)  // H.3j E23
	{
		say(dev.log, rhift::LOG_ERROR, "vkAcquireNextImageKHR returned an index past the image count (driver contract)");
		swapchain_drop(s);  // H.1 A6: the semaphore was signaled all the same
		return rhift::STATUS_INTERNAL;
	}
	s.current = i;
	*index = i;
	return rhift::STATUS_OK;
}

<*
 queue_submit_lists (queue lock held): the waits / signals the submit carrying this swapchain's acquired image needs.
*>
fn void submit_ops(NativeSwapchain* s, gen::VkSemaphoreSubmitInfo* wait, gen::VkSemaphoreSubmitInfo* signal)
{
	*wait = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = s.acquire[s.frame_acquire],
		.stageMask = gen::VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT };
	*signal = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO, .semaphore = s.present[s.current],
		.stageMask = gen::VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT };
}

<*
 Drop the acquired, never submitted image (H.1 A3, core backend_swapchain_drop): its acquire semaphore's signal is
 consumed by a wait-only submit whose serial guards the slot's reuse (acquire waits for it). On a failed submit
 (logged) the semaphore stays signaled: the device is lost or out of memory anyway.
*>
fn void swapchain_drop(void* native)
{
	NativeSwapchain* s = native;
	ulong serial;
	if (queue_consume(s.q, s.acquire[s.frame_acquire], &serial)) return;
	s.acquire_serial[s.frame_acquire] = serial;
}

fn void submitted(NativeSwapchain* s, ulong serial) => s.acquire_serial[s.frame_acquire] = serial;

<*
 Present the acquired image after the submit that wrote it (its present semaphore), under the queue lock.
*>
fn int swapchain_present(void* native, bool* suboptimal)
{
	NativeSwapchain* s = native;
	NativeDevice* dev = s.dev;
	gen::VkPresentInfoKHR info = {
		.sType = gen::VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
		.waitSemaphoreCount = 1,
		.pWaitSemaphores = &s.present[s.current],
		.swapchainCount = 1,
		.pSwapchains = &s.swapchain,
		.pImageIndices = &s.current,
	};
	s.q.lock.lock();
	gen::VkResult r = dev.vkd.queuePresentKHR(s.q.queue, &info);
	s.q.lock.unlock();
	switch (r)
	{
		case gen::VK_SUCCESS: return rhift::STATUS_OK;
		case gen::VK_SUBOPTIMAL_KHR:
			note_suboptimal(s, suboptimal);
			return rhift::STATUS_OK;
		case gen::VK_ERROR_OUT_OF_DATE_KHR: return zero_extent(s) ? rhift::STATUS_NOT_READY : rhift::STATUS_OUT_OF_DATE;
		case gen::VK_ERROR_OUT_OF_HOST_MEMORY:
		case gen::VK_ERROR_OUT_OF_DEVICE_MEMORY:
			// H.1 C11: a present refused for memory enqueued nothing, so the image's present semaphore stays signaled
			// and the next submit for that image would signal it again: consume it. Other
			// errors are left alone: OUT_OF_DATE / SURFACE_LOST / FULL_SCREEN_EXCLUSIVE_MODE_LOST still run the wait
			// (spec, vkQueuePresentKHR), and a consume there would wait on a semaphore never signaled again.
			ulong serial;
			queue_consume(s.q, s.present[s.current], &serial);  // wait-only submit (H.1 A3 helper); failure logged
			return fail(dev.log, "vkQueuePresentKHR", r);
		default: return fail(dev.log, "vkQueuePresentKHR", r);
	}
}

fn int swapchain_resize(void* native, uint width, uint height, uint* count)
{
	NativeSwapchain* s = native;
	*count = s.count;
	if (!idle_queue(s)) return rhift::STATUS_TIMEOUT;  // H.1 C16: queue stalled; old swapchain kept, the host may retry
	s.suboptimal_logged = false;  // a new extent: log the next SUBOPTIMAL again
	int status = build(s, width, height);
	*count = s.count;
	return status;
}
