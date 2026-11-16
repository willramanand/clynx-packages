// Vulkan native device on a snapshot adapter: T0 requirements = device API ≥ 1.3 + dynamicRendering, synchronization2
// (1.3 features), timelineSemaphore (1.2 features) + a graphics queue family (graphics + compute preferred), else
// UNSUPPORTED with one ERROR line naming every missing piece. Leak check at close: own child counts (always) + the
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
	uint live_children;  // native child objects alive (queue semaphores; VkBuffer / VkImage / VkImageView / VkDeviceMemory)
	gen::VkPhysicalDevice physical;
	gen::VkPhysicalDeviceMemoryProperties memory_props;
}

fn int device_open(void* native_instance, uint adapter_index, void** out)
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
 T0 check of one physical device (snapshot flag + device_open share it): every missing piece appended to `missing`;
 returns the queue family to use (NO_FAMILY when none fits). T0 = met when `missing` stays empty.
*>
fn uint t0_check(NativeInstance* ni, gen::VkPhysicalDevice pd, uint api, TextBuf* missing)
{
	if (version_core(api) < gen::VK_API_VERSION_1_3)
	{
		missing.put(" Vulkan 1.");
		missing.put_uint(version_minor(api));
		missing.put(" < 1.3;");
	}
	gen::VkPhysicalDeviceVulkan13Features f13 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
	gen::VkPhysicalDeviceVulkan12Features f12 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13 };
	gen::VkPhysicalDeviceFeatures2 f2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
	ni.vki.getPhysicalDeviceFeatures2(pd, &f2);
	if (!f13.dynamicRendering) missing.put(" dynamicRendering");
	if (!f13.synchronization2) missing.put(" synchronization2");
	if (!f12.timelineSemaphore) missing.put(" timelineSemaphore");
	uint count = MAX_QUEUE_FAMILIES;
	gen::VkQueueFamilyProperties[MAX_QUEUE_FAMILIES] families;
	ni.vki.getPhysicalDeviceQueueFamilyProperties(pd, &count, &families[0]);
	if (count > MAX_QUEUE_FAMILIES) count = MAX_QUEUE_FAMILIES;
	uint family = NO_FAMILY;
	for (uint pass = 0; pass < 2 && family == NO_FAMILY; pass++)
	{
		uint want = pass == 0 ? gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT : gen::VK_QUEUE_GRAPHICS_BIT;
		for (uint i = 0; i < count; i++)
		{
			if ((families[i].queueFlags & want) == want && families[i].queueCount > 0)
			{
				family = i;
				break;
			}
		}
	}
	if (family == NO_FAMILY) missing.put(" graphics queue");
	// T0 caps floor (Vulkan spec minimums are lower: 4096 / 4).
	gen::VkPhysicalDeviceProperties props;
	ni.vki.getPhysicalDeviceProperties(pd, &props);
	if (props.limits.maxImageDimension2D < rhift::T0_MIN_TEXTURE_2D)
	{
		missing.put(" maxImageDimension2D ");
		missing.put_uint(props.limits.maxImageDimension2D);
		missing.put(" < 16384;");
	}
	if (props.limits.maxColorAttachments < rhift::T0_MIN_COLOR_ATTACHMENTS)
	{
		missing.put(" maxColorAttachments ");
		missing.put_uint(props.limits.maxColorAttachments);
		missing.put(" < 8;");
	}
	return family;
}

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
	// Enable exactly the T0 set (a fresh chain: the query above may have set unrelated bits).
	gen::VkPhysicalDeviceVulkan13Features e13 = {
		.sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
	gen::VkPhysicalDeviceVulkan12Features e12 = {
		.sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &e13, .timelineSemaphore = 1 };
	gen::VkPhysicalDeviceFeatures2 e2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &e12 };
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
	};
	gen::VkResult r = ni.vki.createDevice(pd, &info, null, &d.device);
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
		|| !d.vkd.getImageMemoryRequirements || !d.vkd.bindBufferMemory || !d.vkd.bindImageMemory)
	{
		say(d.log, rhift::LOG_ERROR, name, ": device lacks core commands");
		return rhift::STATUS_INTERNAL;
	}
	d.vkd.getDeviceQueue(d.device, family, 0, &d.graphics_queue);
	d.graphics_family = family;
	gen::VkPhysicalDeviceProperties props;
	ni.vki.getPhysicalDeviceProperties(pd, &props);
	d.limits = props.limits;
	d.physical = pd;
	ni.vki.getPhysicalDeviceMemoryProperties(pd, &d.memory_props);
	return rhift::STATUS_OK;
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
	if (d.vkd.deviceWaitIdle) d.vkd.deviceWaitIdle(d.device);
	uint errors_before = pal::atomic_load(&ni.validation_errors, SEQ_CST);
	uint beats_before = pal::atomic_load(&ni.heartbeats, SEQ_CST);
	d.vkd.destroyDevice(d.device, null);  // validation layer: one error per child still alive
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
			leaked += pal::atomic_load(&ni.validation_errors, SEQ_CST) - errors_before;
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
	out.max_push_bytes = l.maxPushConstantsSize < 128 ? l.maxPushConstantsSize : 128;  // ABI T0 value (spec floor 128)
	out.uniform_offset_align = pow2_at_least((ulong)l.minUniformBufferOffsetAlignment, 1);
	out.copy_row_pitch_align = pow2_at_least((ulong)l.optimalBufferCopyRowPitchAlignment, 1);
	out.copy_offset_align = pow2_at_least((ulong)l.optimalBufferCopyOffsetAlignment, 4);
	out.max_color_attachments = l.maxColorAttachments;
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
