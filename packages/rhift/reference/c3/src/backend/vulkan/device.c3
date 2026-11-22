// Vulkan native device on a snapshot adapter: T0 requirements (t0_floor) = device API ≥ 1.3 + dynamicRendering,
// synchronization2, timelineSemaphore, shaderDrawParameters, fullDrawIndexUint32 + a graphics + compute queue family +
// limit floors, else UNSUPPORTED with one ERROR line naming every missing piece. Leak check at close: own child counts (always) + the
// validation layer's errors around vkDestroyDevice (DEBUG; it reports every child left alive), proven reachable by a
// heartbeat message sent through the same messenger right after.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::core::text, rhift::backend::vulkan::gen;

const uint MAX_QUEUE_FAMILIES = 32;
const uint NO_FAMILY = 0xFFFF_FFFF;

struct NativeDevice
{
	NativeInstance* inst;
	Log* log;
	gen::VkDevice device;
	gen::VkDeviceFns vkd;
	uint graphics_family;
	gen::VkQueue graphics_queue;
	gen::VkPhysicalDeviceLimits limits;
	uint live_children;  // native child objects alive (queue semaphores; buffers / images / views / memory; layouts / pipelines; command pools)
	gen::VkPhysicalDevice physical;
	gen::VkPhysicalDeviceMemoryProperties memory_props;
	bool fill_mode_non_solid;  // optional features, enabled when present (VK-1.7: wireframe, per-target blend)
	bool independent_blend;
	bool maintenance5;         // VK_KHR_maintenance5 enabled (point lists without shader PointSize)
	bool swapchain;            // VK_KHR_swapchain enabled (instance surface on + device offers it; VK-1.10)
	bool mutable_format;       // VK_KHR_swapchain_mutable_format enabled (sRGB views of UNORM swapchain images)
	gen::VkDescriptorPool descriptor_pool;  // bind groups (bindgroup.c3)
	uint descriptor_capacity;  // the pool's sizes (device_bind_open): caps report them
	uint sampler_capacity;
	uint view_slots;           // H.2f: budget charged by live groups (rhift::group_view_slots / group_sampler_slots),
	uint sampler_slots;        // refused at the capacities before the driver, as D3D12's heaps refuse
	// H.1 C2 / C4: allocation limits read at open; sizes / counts past them refuse OUT_OF_MEMORY before the driver.
	ulong max_buffer_size;      // VkPhysicalDeviceMaintenance4Properties.maxBufferSize
	ulong max_allocation_size;  // VkPhysicalDeviceMaintenance3Properties.maxMemoryAllocationSize
	uint allocations;           // live vkAllocateMemory allocations (vs limits.maxMemoryAllocationCount)
	uint samplers;              // H.1 C19: live VkSamplers, host + static (vs limits.maxSamplerAllocationCount)
	bool wedged;                // H.1 C16: a queue's timeline missed the close bound: no wait-idle, objects leaked
}

fn int device_open(void* native_instance, uint adapter_index, DeviceDesc* desc, void** out)
{
	*out = null;
	NativeInstance* ni = native_instance;
	NativeDevice* d = pal::mem_alloc(ni.alloc, NativeDevice::size, NativeDevice::alignment) ?? null;
	if (!d) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(d, 0, NativeDevice::size);
	d.inst = ni;
	d.log = ni.log;
	int status = open_device(d, adapter_index);
	if (status)
	{
		close_device(d, false);
		return status;
	}
	*out = d;
	return rhift::STATUS_OK;
}

<*
 Facts the T0 floor reads (queried by t0_check; built by hand in tests/unit to drive t0_floor below the floor).
*>
struct T0Facts
{
	uint api;
	bool dynamic_rendering;
	bool synchronization2;
	bool timeline_semaphore;
	bool shader_draw_parameters;  // B6: SV_VertexID / SV_InstanceID = VertexIndex - BaseVertex (DrawParameters)
	bool full_draw_index_uint32;  // 32-bit indices up to 2^32 - 1 (D3D12 always)
	uint max_image_2d;
	uint max_color_attachments;
	uint[2] max_viewport_dimensions;
	float[2] viewport_bounds;
	uint max_uniform_range;          // H.1 C6: >= RHIFT_MAX_UNIFORM_RANGE (core validates bind ranges against it)
	uint[2] max_framebuffer;         // H.1 C6: maxFramebufferWidth / Height >= 16384 (render area of a 16K target)
	uint family_count;
	uint[MAX_QUEUE_FAMILIES] family_flags;
	uint[MAX_QUEUE_FAMILIES] family_queues;
}

<*
 T0 check of one physical device (snapshot flag + device_open share it): every missing piece appended to `missing`;
 returns the queue family to use (NO_FAMILY when none fits). T0 = met when `missing` stays empty.
*>
fn uint t0_check(NativeInstance* ni, gen::VkPhysicalDevice pd, uint api, TextBuf* missing)
{
	T0Facts f = { .api = api };
	gen::VkPhysicalDeviceVulkan13Features f13 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
	gen::VkPhysicalDeviceVulkan12Features f12 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES };
	gen::VkPhysicalDeviceVulkan11Features f11 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_1_FEATURES };
	gen::VkPhysicalDeviceFeatures2 f2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2 };
	// H.1 C14: only structs the device's version knows (VUID-VkPhysicalDeviceFeatures2-pNext-pNext on a 1.2 device);
	// unchained structs stay zero, so t0_floor reports the version + the features it lacks.
	if (version_core(api) >= gen::VK_API_VERSION_1_1)
	{
		chain_features(api, &f2, &f11, &f12, &f13);
		ni.vki.getPhysicalDeviceFeatures2(pd, &f2);
	}
	else
	{
		ni.vki.getPhysicalDeviceFeatures(pd, &f2.features);
	}
	f.dynamic_rendering = f13.dynamicRendering != 0;
	f.synchronization2 = f13.synchronization2 != 0;
	f.timeline_semaphore = f12.timelineSemaphore != 0;
	f.shader_draw_parameters = f11.shaderDrawParameters != 0;
	f.full_draw_index_uint32 = f2.features.fullDrawIndexUint32 != 0;
	uint count = MAX_QUEUE_FAMILIES;
	gen::VkQueueFamilyProperties[MAX_QUEUE_FAMILIES] families;
	ni.vki.getPhysicalDeviceQueueFamilyProperties(pd, &count, &families[0]);
	if (count > MAX_QUEUE_FAMILIES) count = MAX_QUEUE_FAMILIES;  // H.3j E13
	f.family_count = count;
	for (uint i = 0; i < count; i++)
	{
		f.family_flags[i] = families[i].queueFlags;
		f.family_queues[i] = families[i].queueCount;
	}
	gen::VkPhysicalDeviceProperties props;
	ni.vki.getPhysicalDeviceProperties(pd, &props);
	f.max_image_2d = props.limits.maxImageDimension2D;
	f.max_color_attachments = props.limits.maxColorAttachments;
	f.max_viewport_dimensions = props.limits.maxViewportDimensions;
	f.viewport_bounds = props.limits.viewportBoundsRange;
	f.max_uniform_range = props.limits.maxUniformBufferRange;
	f.max_framebuffer = { props.limits.maxFramebufferWidth, props.limits.maxFramebufferHeight };
	return t0_floor(&f, missing);
}

<*
 H.1 C14: the feature query chain for a device of version `api`: Vulkan11/12Features from 1.2 (their structs are 1.2
 core), Vulkan13Features from 1.3. Pure (unit-tested).
*>
fn void chain_features(uint api, gen::VkPhysicalDeviceFeatures2* f2, gen::VkPhysicalDeviceVulkan11Features* f11,
	gen::VkPhysicalDeviceVulkan12Features* f12, gen::VkPhysicalDeviceVulkan13Features* f13)
{
	uint v = version_core(api);
	f2.pNext = null;
	f11.pNext = null;
	f12.pNext = null;
	f13.pNext = null;
	if (v < gen::VK_API_VERSION_1_2) return;
	f2.pNext = f11;
	f11.pNext = f12;
	if (v >= gen::VK_API_VERSION_1_3) f12.pNext = f13;
}

<*
 The T0 floor over queried facts (pure; 2.4h B7): Vulkan 1.3 + dynamicRendering, synchronization2, timelineSemaphore,
 shaderDrawParameters, fullDrawIndexUint32; a graphics + compute queue family (compute dispatch on GRAPHICS lists:
 no graphics-only fallback); maxImageDimension2D >= 16384, maxColorAttachments >= 8, maxViewportDimensions >= 16384
 both axes, viewportBoundsRange covering the core viewport bounds [-32768, 32767] (H0-18; Vulkan spec minimums are
 lower). Returns the queue family (first graphics + compute one), NO_FAMILY when none.
*>
fn uint t0_floor(T0Facts* f, TextBuf* missing)
{
	if (version_core(f.api) < gen::VK_API_VERSION_1_3)
	{
		missing.put(" Vulkan 1.");
		missing.put_uint(version_minor(f.api));
		missing.put(" < 1.3;");
	}
	if (!f.dynamic_rendering) missing.put(" dynamicRendering");
	if (!f.synchronization2) missing.put(" synchronization2");
	if (!f.timeline_semaphore) missing.put(" timelineSemaphore");
	if (!f.shader_draw_parameters) missing.put(" shaderDrawParameters");
	if (!f.full_draw_index_uint32) missing.put(" fullDrawIndexUint32");
	uint family = NO_FAMILY;
	uint want = gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT;
	uint count = f.family_count < MAX_QUEUE_FAMILIES ? f.family_count : MAX_QUEUE_FAMILIES;  // H.3j E14
	for (uint i = 0; i < count; i++)
	{
		if ((f.family_flags[i] & want) == want && f.family_queues[i] > 0)  // H.3j E15: a family with 0 queues skipped
		{
			family = i;
			break;
		}
	}
	if (family == NO_FAMILY) missing.put(" graphics+compute queue family");
	if (f.max_image_2d < rhift::T0_MIN_TEXTURE_2D)
	{
		missing.put(" maxImageDimension2D ");
		missing.put_uint(f.max_image_2d);
		missing.put(" < 16384;");
	}
	if (f.max_color_attachments < rhift::T0_MIN_COLOR_ATTACHMENTS)
	{
		missing.put(" maxColorAttachments ");
		missing.put_uint(f.max_color_attachments);
		missing.put(" < 8;");
	}
	uint vmin = f.max_viewport_dimensions[0] < f.max_viewport_dimensions[1] ? f.max_viewport_dimensions[0] : f.max_viewport_dimensions[1];
	if (vmin < T0_MIN_VIEWPORT_DIMENSION)
	{
		missing.put(" maxViewportDimensions ");
		missing.put_uint(vmin);
		missing.put(" < 16384;");
	}
	// `!(a <= b)` form: a NaN bound fails too.
	if (!(f.viewport_bounds[0] <= rhift::VIEWPORT_MIN) || !(f.viewport_bounds[1] >= rhift::VIEWPORT_MAX))
	{
		missing.put(" viewportBoundsRange [");
		missing.put_int(f.viewport_bounds[0] > -1e9f && f.viewport_bounds[0] < 1e9f ? (long)f.viewport_bounds[0] : 0);
		missing.put(", ");
		missing.put_int(f.viewport_bounds[1] > -1e9f && f.viewport_bounds[1] < 1e9f ? (long)f.viewport_bounds[1] : 0);
		missing.put("] lacks [-32768, 32767];");
	}
	// H.1 C6: a floor, not a per-device clamp: T0 hardware all meets it (GTX 1060 / RTX 5090 65536, RX 580 2^32-1,
	// lavapipe checked in the Linux suite), so RHIFT_MAX_UNIFORM_RANGE stays one constant on every backend.
	if (f.max_uniform_range < rhift::MAX_UNIFORM_RANGE)
	{
		missing.put(" maxUniformBufferRange ");
		missing.put_uint(f.max_uniform_range);
		missing.put(" < 65536;");
	}
	uint fmin = f.max_framebuffer[0] < f.max_framebuffer[1] ? f.max_framebuffer[0] : f.max_framebuffer[1];
	if (fmin < rhift::T0_MIN_TEXTURE_2D)
	{
		missing.put(" maxFramebufferWidth/Height ");
		missing.put_uint(fmin);
		missing.put(" < 16384;");
	}
	return family;
}

const uint T0_MIN_VIEWPORT_DIMENSION = 16384;

fn int open_device(NativeDevice* d, uint index) @private
{
	NativeInstance* ni = d.inst;
	gen::VkPhysicalDevice pd = ni.devices[index];
	char[] name = cstr((char*)&ni.info[index].name[0]);
	TextBuf missing;
	uint family = t0_check(ni, pd, ni.device_api[index], &missing);
	if (missing.len)
	{
		say(d.log, rhift::LOG_ERROR, name, ": T0 requirements missing:", missing.view());
		return rhift::STATUS_UNSUPPORTED;
	}
	// Enable the T0 set + the optional pipeline features below (a fresh chain: the query above may have set unrelated bits).
	gen::VkPhysicalDeviceVulkan13Features e13 = {
		.sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
	gen::VkPhysicalDeviceVulkan12Features e12 = {
		.sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &e13, .timelineSemaphore = 1 };
	gen::VkPhysicalDeviceVulkan11Features e11 = {
		.sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_1_FEATURES, .pNext = &e12, .shaderDrawParameters = 1 };
	gen::VkPhysicalDeviceFeatures2 e2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &e11 };
	e2.features.fullDrawIndexUint32 = 1;
	// Optional 1.0 features pipelines use when present (absent → those pipelines UNSUPPORTED, pipeline.c3).
	gen::VkPhysicalDeviceFeatures have;
	ni.vki.getPhysicalDeviceFeatures(pd, &have);
	e2.features.fillModeNonSolid = have.fillModeNonSolid ? 1 : 0;
	e2.features.independentBlend = have.independentBlend ? 1 : 0;
	// VK_KHR_maintenance5 when offered: point lists without a shader-written PointSize (D3D12 points are always
	// 1 px; lane S shaders never write PointSize). Absent → POINT_LIST pipelines UNSUPPORTED (pipeline.c3).
	gen::VkPhysicalDeviceMaintenance5Features m5 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_MAINTENANCE_5_FEATURES_KHR };
	char*[4] extensions;  // maintenance5, swapchain, swapchain_mutable_format, device_fault
	uint extension_count;
	bool maintenance5;
	bool oom;  // H.2e: an extension probe could not allocate
	if (device_has_extension(ni, pd, gen::VK_KHR_MAINTENANCE_5_EXTENSION_NAME, &oom))
	{
		gen::VkPhysicalDeviceFeatures2 q2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &m5 };
		ni.vki.getPhysicalDeviceFeatures2(pd, &q2);
		m5.pNext = null;
		if (m5.maintenance5)
		{
			e13.pNext = &m5;
			extensions[extension_count++] = gen::VK_KHR_MAINTENANCE_5_EXTENSION_NAME;
			maintenance5 = true;
		}
	}
	// H0e GPU_CRASH_INFO: VK_EXT_device_fault (deviceFault feature) on this adapter, else UNSUPPORTED. Chained at the
	// head of the enable chain (e2.pNext), so the maintenance5 link (e13.pNext) stays as is. Payload readout
	// (vkGetDeviceFaultInfoEXT) = device-lost path (M1 1.12).
	gen::VkPhysicalDeviceFaultFeaturesEXT fault_feat = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FAULT_FEATURES_EXT };
	if (ni.crash_info)
	{
		if (device_has_extension(ni, pd, gen::VK_EXT_DEVICE_FAULT_EXTENSION_NAME, &oom))
		{
			gen::VkPhysicalDeviceFeatures2 q2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &fault_feat };
			ni.vki.getPhysicalDeviceFeatures2(pd, &q2);
		}
		if (oom) return rhift::STATUS_OUT_OF_MEMORY;
		if (!fault_feat.deviceFault)
		{
			say(d.log, rhift::LOG_WARNING, name, ": GPU_CRASH_INFO unsupported: no ", cstr(gen::VK_EXT_DEVICE_FAULT_EXTENSION_NAME));
			return rhift::STATUS_UNSUPPORTED;
		}
		fault_feat.pNext = e2.pNext;
		fault_feat.deviceFaultVendorBinary = 0;
		e2.pNext = &fault_feat;
		extensions[extension_count++] = gen::VK_EXT_DEVICE_FAULT_EXTENSION_NAME;
	}
	// VK-1.10 presentation: VK_KHR_swapchain when the instance has a platform surface and the device offers it (+ the
	// mutable-format extension for sRGB views of UNORM images, when offered). Absent → swapchain_create UNSUPPORTED.
	bool swapchain = ni.surface && device_has_extension(ni, pd, gen::VK_KHR_SWAPCHAIN_EXTENSION_NAME, &oom);
	bool mutable_format = false;
	if (swapchain)
	{
		extensions[extension_count++] = gen::VK_KHR_SWAPCHAIN_EXTENSION_NAME;
		if (device_has_extension(ni, pd, gen::VK_KHR_SWAPCHAIN_MUTABLE_FORMAT_EXTENSION_NAME, &oom))
		{
			extensions[extension_count++] = gen::VK_KHR_SWAPCHAIN_MUTABLE_FORMAT_EXTENSION_NAME;
			mutable_format = true;
		}
	}
	if (oom) return rhift::STATUS_OUT_OF_MEMORY;
	float priority = 1.0f;
	gen::VkDeviceQueueCreateInfo queue_info = {
		.sType = gen::VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.queueFamilyIndex = family,
		.queueCount = 1,
		.pQueuePriorities = &priority,
	};
	gen::VkDeviceCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
		.pNext = &e2,
		.queueCreateInfoCount = 1,
		.pQueueCreateInfos = &queue_info,
		.enabledExtensionCount = extension_count,
		.ppEnabledExtensionNames = extension_count ? &extensions[0] : null,
	};
	gen::VkResult r = ni.vki.createDevice(pd, &info, null, &d.device);
	r = made(r, (void*)d.device != null);  // H.3j G03: vkGetDeviceProcAddr(null) would crash the loader
	if (r != gen::VK_SUCCESS)
	{
		d.device = (gen::VkDevice)null;
		return fail(d.log, "vkCreateDevice", r);
	}
	d.vkd.load(ni.vki.getDeviceProcAddr, d.device);  // count ignored: swapchain / debug-utils entries need their extension
	if (!d.vkd.destroyDevice || !d.vkd.getDeviceQueue || !d.vkd.deviceWaitIdle || !d.vkd.queueWaitIdle
		|| !d.vkd.queueSubmit2 || !d.vkd.createSemaphore || !d.vkd.destroySemaphore || !d.vkd.getSemaphoreCounterValue
		|| !d.vkd.waitSemaphores || !d.vkd.signalSemaphore || !d.vkd.createBuffer || !d.vkd.destroyBuffer
		|| !d.vkd.createImage || !d.vkd.destroyImage || !d.vkd.createImageView || !d.vkd.destroyImageView
		|| !d.vkd.allocateMemory || !d.vkd.freeMemory || !d.vkd.mapMemory || !d.vkd.getBufferMemoryRequirements
		|| !d.vkd.getImageMemoryRequirements || !d.vkd.bindBufferMemory || !d.vkd.bindImageMemory
		|| !d.vkd.createSampler || !d.vkd.destroySampler || !d.vkd.createDescriptorSetLayout
		|| !d.vkd.destroyDescriptorSetLayout || !d.vkd.createPipelineLayout || !d.vkd.destroyPipelineLayout
		|| !d.vkd.createShaderModule || !d.vkd.destroyShaderModule || !d.vkd.createGraphicsPipelines
		|| !d.vkd.destroyPipeline || !d.vkd.createCommandPool || !d.vkd.destroyCommandPool || !d.vkd.resetCommandPool
		|| !d.vkd.allocateCommandBuffers || !d.vkd.beginCommandBuffer || !d.vkd.endCommandBuffer
		|| !d.vkd.cmdBeginRendering || !d.vkd.cmdEndRendering || !d.vkd.cmdBindPipeline || !d.vkd.cmdSetViewport
		|| !d.vkd.cmdSetScissor || !d.vkd.cmdBindVertexBuffers || !d.vkd.cmdPushConstants || !d.vkd.cmdDraw
		|| !d.vkd.cmdCopyImageToBuffer || !d.vkd.cmdPipelineBarrier2)
	{
		say(d.log, rhift::LOG_ERROR, name, ": device lacks core commands");
		return rhift::STATUS_INTERNAL;
	}
	d.vkd.getDeviceQueue(d.device, family, 0, &d.graphics_queue);
	if (!d.graphics_queue)
	{
		say(d.log, rhift::LOG_ERROR, name, ": vkGetDeviceQueue returned a null queue (driver contract)");  // H.3j G04
		return rhift::STATUS_INTERNAL;
	}
	d.graphics_family = family;
	// Maintenance3/4 properties are core in 1.1 / 1.3 (the T0 floor guarantees 1.3).
	gen::VkPhysicalDeviceMaintenance4Properties m4 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_MAINTENANCE_4_PROPERTIES };
	gen::VkPhysicalDeviceMaintenance3Properties m3 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_MAINTENANCE_3_PROPERTIES, .pNext = &m4 };
	gen::VkPhysicalDeviceProperties2 props = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2, .pNext = &m3 };
	ni.vki.getPhysicalDeviceProperties2(pd, &props);
	d.limits = props.properties.limits;
	d.max_buffer_size = m4.maxBufferSize;
	d.max_allocation_size = m3.maxMemoryAllocationSize;
	d.physical = pd;
	ni.vki.getPhysicalDeviceMemoryProperties(pd, &d.memory_props);
	d.fill_mode_non_solid = e2.features.fillModeNonSolid != 0;
	d.independent_blend = e2.features.independentBlend != 0;
	d.maintenance5 = maintenance5;
	if (swapchain && (!d.vkd.createSwapchainKHR || !d.vkd.destroySwapchainKHR || !d.vkd.getSwapchainImagesKHR
		|| !d.vkd.acquireNextImageKHR || !d.vkd.queuePresentKHR))
	{
		say(d.log, rhift::LOG_WARNING, name, ": VK_KHR_swapchain enabled but its commands are missing: presentation off");
		swapchain = false;
	}
	d.swapchain = swapchain;
	d.mutable_format = mutable_format;
	if (ni.crash_info)
	{
		if (!d.vkd.getDeviceFaultInfoEXT)
		{
			say(d.log, rhift::LOG_ERROR, name, ": VK_EXT_device_fault enabled but vkGetDeviceFaultInfoEXT is missing");
			return rhift::STATUS_INTERNAL;
		}
		say(d.log, rhift::LOG_INFO, name, ": GPU crash info on (VK_EXT_device_fault)");
	}
	return rhift::STATUS_OK;
}

const uint MAX_DEVICE_EXTENSIONS = 4096;  // bound on the driver's reported count (NVIDIA ~250 today)

<*
 `name` among the device extensions of `pd` (driver + implicit layers). Allocation failure / over-bound → false.
*>
fn bool device_has_extension(NativeInstance* ni, gen::VkPhysicalDevice pd, char* name, bool* oom) @private
{
	uint count;
	if (ni.vki.enumerateDeviceExtensionProperties(pd, null, &count, null) != gen::VK_SUCCESS) return false;
	if (!count) return false;
	if (count > MAX_DEVICE_EXTENSIONS) count = MAX_DEVICE_EXTENSIONS;  // H.3j E10: no allocation sized by a lie
	usz bytes = (usz)count * gen::VkExtensionProperties::size;
	gen::VkExtensionProperties* list = pal::mem_alloc(ni.alloc, bytes, gen::VkExtensionProperties::alignment) ?? null;
	if (!list)
	{
		*oom = true;  // H.2e: the caller answers OUT_OF_MEMORY, never "not offered"
		return false;
	}
	defer pal::mem_free(ni.alloc, list);
	pal::mem_set(list, 0, bytes);  // H.3j: a slot the driver skips reads empty, never heap garbage
	uint cap = count;
	gen::VkResult r = ni.vki.enumerateDeviceExtensionProperties(pd, null, &count, list);
	if (r != gen::VK_SUCCESS && r != gen::VK_INCOMPLETE) return false;
	for (uint i = 0; i < count && i < cap; i++)  // H.2e / H.3j E11: never trust the 2nd count past the allocation
	{
		// H.3j E12: name bounded by its array
		if (str_eq(cstr_bounded((char*)&list[i].extensionName[0], gen::VK_MAX_EXTENSION_NAME_SIZE), cstr(name))) return true;
	}
	return false;
}

fn void device_close(void* native) => close_device(native, true);

<*
 Destroy the native device. `report` (an opened device): one "live-object check" line (INFO when clean, ERROR else).
*>
fn void close_device(NativeDevice* d, bool report) @private
{
	if (!d) return;
	NativeInstance* ni = d.inst;
	if (!d.device || !d.vkd.destroyDevice)
	{
		pal::mem_free(ni.alloc, d);
		return;
	}
	if (d.wedged)
	{
		// H.1 C16: vkDeviceWaitIdle would block forever and destroying a device with work pending is invalid: leak it.
		say(d.log, rhift::LOG_ERROR, "device still busy at destroy (queue timeline stalled): VkDevice leaked");
		ni.wedged = true;  // the instance + loader stay too (instance_close)
		pal::mem_free(ni.alloc, d);
		return;
	}
	if (d.vkd.deviceWaitIdle) d.vkd.deviceWaitIdle(d.device);
	descriptor_pool_close(d);
	pal::atomic_store(&ni.closing_errors, 0, SEQ_CST);
	pal::atomic_store(&ni.closing_thread, pal::thread_id(), SEQ_CST);
	uint beats_before = pal::atomic_load(&ni.heartbeats, SEQ_CST);
	d.vkd.destroyDevice(d.device, null);  // validation layer: one error per child still alive, on this thread
	pal::atomic_store(&ni.closing_thread, 0, SEQ_CST);
	d.device = (gen::VkDevice)null;
	if (report)
	{
		TextBuf t;
		t.put("rhift vulkan: live-object check: ");
		uint leaked = d.live_children;
		bool layer_ok = true;
		if (ni.debug)
		{
			heartbeat(ni);
			leaked += pal::atomic_load(&ni.closing_errors, SEQ_CST);  // H.1 C17: this device's errors only
			layer_ok = pal::atomic_load(&ni.heartbeats, SEQ_CST) != beats_before;
		}
		if (!layer_ok)
		{
			t.put("report not received (validation messenger silent)");
			d.log.line(rhift::LOG_ERROR, t.view());
		}
		else
		{
			t.put_uint(leaked);
			t.put(ni.debug ? " leaked (own counts + validation layer)" : " leaked (own counts; no validation layer)");
			d.log.line(leaked ? rhift::LOG_ERROR : rhift::LOG_INFO, t.view());
		}
	}
	pal::mem_free(ni.alloc, d);
}

<*
 DEBUG: one INFO message through vkSubmitDebugUtilsMessageEXT; on_message counts it (delivery is synchronous).
*>
fn void heartbeat(NativeInstance* ni) @private
{
	gen::VkDebugUtilsMessengerCallbackDataEXT data = {
		.sType = gen::VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CALLBACK_DATA_EXT,
		.pMessageIdName = HEARTBEAT_ID,
		.pMessage = "rhift live-object check heartbeat",
	};
	ni.vki.submitDebugUtilsMessageEXT(ni.instance, gen::VK_DEBUG_UTILS_MESSAGE_SEVERITY_INFO_BIT_EXT,
		gen::VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT, &data);
}

<*
 Caps from VkPhysicalDeviceLimits. Copy alignments: Vulkan has no fixed row-pitch / offset alignment (its rule is a
 texel-block-size multiple, + 4 for depth / stencil offsets); the optimal hints are reported, offset raised to ≥ 4.
*>
fn void device_caps(void* native, DeviceCaps* out)
{
	NativeDevice* d = native;
	gen::VkPhysicalDeviceLimits* l = &d.limits;
	out.max_texture_2d = l.maxImageDimension2D;
	out.max_push_bytes = l.maxPushConstantsSize < 128 ? l.maxPushConstantsSize : 128;  // ABI T0 value (spec floor 128); H.3j E24
	// H.3j E25: alignments a power of two in [floor, 2^31] whatever the driver reports (core divides by them)
	out.uniform_offset_align = pow2_at_least((ulong)l.minUniformBufferOffsetAlignment, 1);
	out.copy_row_pitch_align = pow2_at_least((ulong)l.optimalBufferCopyRowPitchAlignment, 1);
	out.copy_offset_align = pow2_at_least((ulong)l.optimalBufferCopyOffsetAlignment, 4);
	out.max_color_attachments = l.maxColorAttachments;
	out.storage_offset_align = pow2_at_least((ulong)l.minStorageBufferOffsetAlignment, 4);
	// 2.4a tail: bits = the optional features enabled at open (what features_ok gates on); ENHANCED_BARRIERS 0 until
	// H0b. READBACK_CACHED: the device has a HOST_VISIBLE | COHERENT | CACHED type (the READBACK pick prefers it; a
	// resource's memoryTypeBits could still exclude it).
	if (d.fill_mode_non_solid) out.flags |= rhift::CAPS_FLAG_WIREFRAME;
	if (d.independent_blend) out.flags |= rhift::CAPS_FLAG_INDEPENDENT_BLEND;
	if (d.maintenance5) out.flags |= rhift::CAPS_FLAG_POINT_LIST;
	uint cached = gen::VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | gen::VK_MEMORY_PROPERTY_HOST_COHERENT_BIT
		| gen::VK_MEMORY_PROPERTY_HOST_CACHED_BIT;
	if (first_type(d, 0xFFFF_FFFF, cached) != NO_MEMORY_TYPE) out.flags |= rhift::CAPS_FLAG_READBACK_CACHED;
	uint dyn = l.maxDescriptorSetUniformBuffersDynamic;
	out.max_dynamic_uniform_buffers = dyn < rhift::MAX_DYNAMIC_OFFSETS ? dyn : rhift::MAX_DYNAMIC_OFFSETS;  // H.3j E26
	out.max_memory_allocations = l.maxMemoryAllocationCount;
	out.descriptor_capacity = d.descriptor_capacity;
	out.sampler_capacity = d.sampler_capacity;
	out.max_pool_lists = rhift::POOL_LISTS_LIMIT;
	out.max_list_objects = rhift::LIST_OBJECTS_LIMIT;
}

<*
 Smallest power of two ≥ max(v, floor), clamped to 1 << 31.
*>
fn uint pow2_at_least(ulong v, ulong floor) @private
{
	if (v < floor) v = floor;
	ulong p = 1;
	while (p < v && p < 1u << 31) p <<= 1;
	return (uint)p;
}
