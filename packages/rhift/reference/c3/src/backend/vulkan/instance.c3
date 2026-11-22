// Vulkan native instance: the loader (vulkan-1.dll / libvulkan.so.1) through the PAL (no import lib: the lib imports
// KERNEL32 / libc only), the generated loader tables (one set per instance: two instances may coexist, M1-OC1), the
// VkInstance at the highest loader version in [1.3, 1.4], DEBUG = VK_LAYER_KHRONOS_validation + one debug-utils
// messenger → log_fn (also chained into instance create / destroy) + SYNC_VALIDATION / GPU_VALIDATION as layer
// settings (VK_EXT_layer_settings, H0e), and the adapter snapshot: every physical device,
// stable-sorted discrete, integrated, other / virtual, CPU (the ABI's "best first, software last").
// Presentation (VK-1.10): VK_KHR_surface + this OS's platform surface extensions (Windows: win32; else xlib, xcb,
// wayland) each enabled when the loader offers it; none offered = instance still opens, swapchain_create UNSUPPORTED.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::core::text, rhift::backend::vulkan::gen;

const uint MAX_ADAPTERS = 16;
const uint API_1_4 = (1 << 22) | (4 << 12);  // VK_MAKE_API_VERSION(0, 1, 4, 0); 1.4 is not in the generated selection
const uint MAX_LAYERS = 64;
const uint MAX_EXTENSIONS = 512;
const uint MAX_INSTANCE_EXTENSIONS = 8;  // debug_utils + layer_settings + surface + ≤ 3 platform surfaces
const char* VALIDATION_LAYER = "VK_LAYER_KHRONOS_validation";
const char* HEARTBEAT_ID = "rhift-live-check";  // our own messenger probe (device_close)

fn char* loader_name() @private
{
	$if $feat(WIN32):
		return "vulkan-1.dll";
	$else
		return "libvulkan.so.1";
	$endif
}

struct NativeInstance
{
	pal::Allocator* alloc;
	Log* log;
	pal::Library lib;
	gen::PFN_vkGetInstanceProcAddr gipa;
	gen::VkGlobalFns vkg;
	gen::VkInstanceFns vki;
	gen::VkInstance instance;
	gen::VkDebugUtilsMessengerEXT messenger;
	uint api_version;    // requested + granted instance version
	bool debug;
	bool wedged;         // H.1 C16: a device was leaked busy: instance_close leaks the VkInstance, messenger + loader
	bool test_hooks;     // INSTANCE_FLAG_TEST_HOOKS: queues make their TEST_HOLD semaphore at open (H.1 C13)
	bool crash_info;     // GPU_CRASH_INFO: device_open needs VK_EXT_device_fault (H0e)
	bool surface;        // VK_KHR_surface enabled (+ at least one platform surface extension)
	bool win32_surface;  // platform surface extensions enabled (VK-1.10)
	bool xlib_surface;
	bool xcb_surface;
	bool wayland_surface;
	bool probe_oom;      // H.2e: an extension probe could not allocate: open answers OUT_OF_MEMORY, never "absent"
	// Messenger counters (any thread: atomics).
	uint validation_errors;
	uint heartbeats;
	// H.1 C17: the thread inside vkDestroyDevice now (0 = none; device destroy runs under the instance mutex, so one at
	// a time) + the validation errors raised on it: the layer reports a destroyed device's live children synchronously
	// on the destroying thread, so the live-object check counts only those, not other threads' (devices') errors.
	// (Matching the message's object list fails: the layer names its own VkDevice, not the loader's handle.)
	ulong closing_thread;
	uint closing_errors;
	uint adapter_count;
	gen::VkPhysicalDevice[MAX_ADAPTERS] devices;
	uint[MAX_ADAPTERS] device_api;  // VkPhysicalDeviceProperties.apiVersion
	AdapterInfo[MAX_ADAPTERS] info;
}

fn int instance_open(pal::Allocator* a, Log* log, uint flags, void** out)
{
	*out = null;
	NativeInstance* ni = pal::mem_alloc(a, NativeInstance::size, NativeInstance::alignment) ?? null;
	if (!ni) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(ni, 0, NativeInstance::size);
	ni.alloc = a;
	ni.log = log;
	ni.test_hooks = (flags & rhift::INSTANCE_FLAG_TEST_HOOKS) != 0;
	int status = open_native(ni, flags);
	if (ni.probe_oom) status = rhift::STATUS_OUT_OF_MEMORY;  // H.2e: an OOM probe read as "absent" decided the result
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
	ni.lib = pal::lib_open(loader_name()) ?? (pal::Library)null;
	if (!ni.lib)
	{
		say(ni.log, rhift::LOG_ERROR, "Vulkan loader not loadable: ", cstr(loader_name()));
		return rhift::STATUS_UNSUPPORTED;
	}
	ni.gipa = (gen::PFN_vkGetInstanceProcAddr)pal::lib_symbol(ni.lib, "vkGetInstanceProcAddr");
	if (!ni.gipa)
	{
		say(ni.log, rhift::LOG_ERROR, "loader exports no vkGetInstanceProcAddr");
		return rhift::STATUS_UNSUPPORTED;
	}
	ni.vkg.load(ni.gipa);
	return open_loaded(ni, flags);
}

<*
 open_native past the loader: global commands resolved (unit tests enter here with fake ones).
*>
fn int open_loaded(NativeInstance* ni, uint flags) @private
{
	if (!ni.vkg.createInstance || !ni.vkg.enumerateInstanceVersion || !ni.vkg.enumerateInstanceLayerProperties
		|| !ni.vkg.enumerateInstanceExtensionProperties)
	{
		say(ni.log, rhift::LOG_ERROR, "loader lacks Vulkan 1.1 global commands");
		return rhift::STATUS_UNSUPPORTED;
	}
	uint loader_version;
	gen::VkResult r = ni.vkg.enumerateInstanceVersion(&loader_version);
	if (r != gen::VK_SUCCESS) return fail(ni.log, "vkEnumerateInstanceVersion", r);
	if (version_core(loader_version) < gen::VK_API_VERSION_1_3)
	{
		say_version(ni.log, rhift::LOG_ERROR, "Vulkan loader is ", loader_version, " (T0 needs 1.3)");
		return rhift::STATUS_UNSUPPORTED;
	}
	ni.api_version = version_core(loader_version) >= API_1_4 ? API_1_4 : gen::VK_API_VERSION_1_3;

	char*[2] layers;
	char*[MAX_INSTANCE_EXTENSIONS] extensions;
	uint layer_count;
	uint extension_count;
	gen::VkDebugUtilsMessengerCreateInfoEXT messenger_info = {
		.sType = gen::VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT,
		.messageSeverity = gen::VK_DEBUG_UTILS_MESSAGE_SEVERITY_INFO_BIT_EXT | gen::VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT
			| gen::VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT,
		.messageType = gen::VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT | gen::VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT
			| gen::VK_DEBUG_UTILS_MESSAGE_TYPE_PERFORMANCE_BIT_EXT,
		.pfnUserCallback = &on_message,
		.pUserData = ni,
	};
	if (flags & rhift::INSTANCE_FLAG_DEBUG)
	{
		if (!has_layer(ni, VALIDATION_LAYER))
		{
			// WARNING, not ERROR: a missing optional tool is the host's SKIP path, not a failure (D3D12 parity).
			say(ni.log, rhift::LOG_WARNING, "DEBUG unsupported: validation layer not installed: ", cstr(VALIDATION_LAYER));
			return rhift::STATUS_UNSUPPORTED;
		}
		if (!has_extension(ni, VALIDATION_LAYER, gen::VK_EXT_DEBUG_UTILS_EXTENSION_NAME)
			&& !has_extension(ni, null, gen::VK_EXT_DEBUG_UTILS_EXTENSION_NAME))
		{
			say(ni.log, rhift::LOG_WARNING, "DEBUG unsupported: no ", cstr(gen::VK_EXT_DEBUG_UTILS_EXTENSION_NAME));
			return rhift::STATUS_UNSUPPORTED;
		}
		layers[layer_count++] = VALIDATION_LAYER;
		extensions[extension_count++] = gen::VK_EXT_DEBUG_UTILS_EXTENSION_NAME;
		ni.debug = true;
	}
	// H0e: SYNC_VALIDATION / GPU_VALIDATION (core: only with DEBUG) = validation layer settings validate_sync /
	// gpuav_enable through VK_EXT_layer_settings (the layer's own extension; VkValidationFeaturesEXT is deprecated).
	// Older layers (Ubuntu 24.04 ships 1.3.275) do not advertise layer_settings but offer VK_EXT_validation_features:
	// fall back to its SYNCHRONIZATION_VALIDATION / GPU_ASSISTED enables (same layer behaviour, older mechanism).
	gen::VkBool32 on = 1;
	gen::VkLayerSettingEXT[2] settings;
	uint setting_count;
	if (flags & rhift::INSTANCE_FLAG_SYNC_VALIDATION)
	{
		settings[setting_count++] = { .pLayerName = VALIDATION_LAYER, .pSettingName = "validate_sync",
			.type = gen::VK_LAYER_SETTING_TYPE_BOOL32_EXT, .valueCount = 1, .pValues = &on };
	}
	if (flags & rhift::INSTANCE_FLAG_GPU_VALIDATION)
	{
		settings[setting_count++] = { .pLayerName = VALIDATION_LAYER, .pSettingName = "gpuav_enable",
			.type = gen::VK_LAYER_SETTING_TYPE_BOOL32_EXT, .valueCount = 1, .pValues = &on };
	}
	gen::VkLayerSettingsCreateInfoEXT layer_settings = {
		.sType = gen::VK_STRUCTURE_TYPE_LAYER_SETTINGS_CREATE_INFO_EXT,
		.pNext = &messenger_info,
		.settingCount = setting_count,
		.pSettings = &settings[0],
	};
	gen::VkValidationFeatureEnableEXT[3] enables;
	gen::VkValidationFeaturesEXT features = {
		.sType = gen::VK_STRUCTURE_TYPE_VALIDATION_FEATURES_EXT,
		.pNext = &messenger_info,
		.pEnabledValidationFeatures = &enables[0],
	};
	void* chain = ni.debug ? (void*)&messenger_info : null;
	char[] mechanism;
	if (setting_count)
	{
		if (has_extension(ni, VALIDATION_LAYER, gen::VK_EXT_LAYER_SETTINGS_EXTENSION_NAME))
		{
			extensions[extension_count++] = gen::VK_EXT_LAYER_SETTINGS_EXTENSION_NAME;
			chain = &layer_settings;
			mechanism = "layer_settings";
		}
		else if (has_extension(ni, VALIDATION_LAYER, gen::VK_EXT_VALIDATION_FEATURES_EXTENSION_NAME))
		{
			if (flags & rhift::INSTANCE_FLAG_SYNC_VALIDATION)
			{
				enables[features.enabledValidationFeatureCount++] = gen::VK_VALIDATION_FEATURE_ENABLE_SYNCHRONIZATION_VALIDATION_EXT;
			}
			if (flags & rhift::INSTANCE_FLAG_GPU_VALIDATION)
			{
				enables[features.enabledValidationFeatureCount++] = gen::VK_VALIDATION_FEATURE_ENABLE_GPU_ASSISTED_EXT;
				enables[features.enabledValidationFeatureCount++] = gen::VK_VALIDATION_FEATURE_ENABLE_GPU_ASSISTED_RESERVE_BINDING_SLOT_EXT;
			}
			extensions[extension_count++] = gen::VK_EXT_VALIDATION_FEATURES_EXTENSION_NAME;
			chain = &features;
			mechanism = "validation_features";
		}
		else
		{
			say(ni.log, rhift::LOG_WARNING, "SYNC_VALIDATION / GPU_VALIDATION unsupported: validation layer lacks "
				"VK_EXT_layer_settings and ", cstr(gen::VK_EXT_VALIDATION_FEATURES_EXTENSION_NAME));
			return rhift::STATUS_UNSUPPORTED;
		}
	}
	ni.crash_info = (flags & rhift::INSTANCE_FLAG_GPU_CRASH_INFO) != 0;  // per adapter: device_open (VK_EXT_device_fault)
	add_surface_extensions(ni, &extensions, &extension_count);
	gen::VkApplicationInfo app = {
		.sType = gen::VK_STRUCTURE_TYPE_APPLICATION_INFO,
		.pEngineName = "rhift",
		.apiVersion = ni.api_version,
	};
	gen::VkInstanceCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
		.pNext = chain,
		.pApplicationInfo = &app,
		.enabledLayerCount = layer_count,
		.ppEnabledLayerNames = &layers[0],
		.enabledExtensionCount = extension_count,
		.ppEnabledExtensionNames = &extensions[0],
	};
	r = ni.vkg.createInstance(&info, null, &ni.instance);
	r = made(r, (void*)ni.instance != null);  // H.3j G29: INTERNAL like every other null-on-success
	if (r != gen::VK_SUCCESS)
	{
		ni.instance = (gen::VkInstance)null;
		return fail(ni.log, "vkCreateInstance", r);
	}
	ni.vki.load(ni.gipa, ni.instance);  // count ignored: surface / debug-utils entries resolve only when enabled
	if (!core_commands_ok(&ni.vki))
	{
		say(ni.log, rhift::LOG_ERROR, "instance lacks Vulkan 1.1 instance commands");
		return rhift::STATUS_UNSUPPORTED;
	}
	if (ni.debug)
	{
		if (!ni.vki.createDebugUtilsMessengerEXT || !ni.vki.destroyDebugUtilsMessengerEXT || !ni.vki.submitDebugUtilsMessageEXT)
		{
			say(ni.log, rhift::LOG_ERROR, "VK_EXT_debug_utils enabled but its commands are missing");
			return rhift::STATUS_INTERNAL;
		}
		r = ni.vki.createDebugUtilsMessengerEXT(ni.instance, &messenger_info, null, &ni.messenger);
		if (r != gen::VK_SUCCESS) return fail(ni.log, "vkCreateDebugUtilsMessengerEXT", r);
	}
	if (flags & rhift::INSTANCE_FLAG_SYNC_VALIDATION) say(ni.log, rhift::LOG_INFO, "synchronization validation on (", mechanism, ")");
	if (flags & rhift::INSTANCE_FLAG_GPU_VALIDATION) say(ni.log, rhift::LOG_INFO, "GPU-assisted validation on (", mechanism, ")");
	if (ni.surface && (!surface_commands_ok(&ni.vki)
		|| (ni.win32_surface && !ni.vki.createWin32SurfaceKHR) || (ni.xlib_surface && !ni.vki.createXlibSurfaceKHR)
		|| (ni.xcb_surface && !ni.vki.createXcbSurfaceKHR) || (ni.wayland_surface && !ni.vki.createWaylandSurfaceKHR)))
	{
		say(ni.log, rhift::LOG_WARNING, "surface extensions enabled but their commands are missing: presentation off");
		ni.surface = false;
	}
	return snapshot(ni);
}

<*
 Every core instance command the backend calls (H.1 C15: Properties / Features / FormatProperties /
 EnumerateDeviceExtensionProperties were called unchecked). Pure (unit-tested).
*>
fn bool core_commands_ok(gen::VkInstanceFns* f)
{
	return f.destroyInstance && f.enumeratePhysicalDevices && f.getPhysicalDeviceProperties
		&& f.getPhysicalDeviceProperties2 && f.getPhysicalDeviceFeatures && f.getPhysicalDeviceFeatures2
		&& f.getPhysicalDeviceFormatProperties && f.getPhysicalDeviceMemoryProperties
		&& f.getPhysicalDeviceQueueFamilyProperties && f.enumerateDeviceExtensionProperties && f.createDevice
		&& f.getDeviceProcAddr;
}

<*
 Every VK_KHR_surface command the backend calls (H.1 C15: GetPhysicalDeviceSurfacePresentModesKHR was unchecked).
*>
fn bool surface_commands_ok(gen::VkInstanceFns* f)
{
	return f.destroySurfaceKHR && f.getPhysicalDeviceSurfaceSupportKHR && f.getPhysicalDeviceSurfaceCapabilitiesKHR
		&& f.getPhysicalDeviceSurfaceFormatsKHR && f.getPhysicalDeviceSurfacePresentModesKHR;
}

<*
 VK_KHR_surface + every platform surface extension of this OS the loader offers (each optional: a headless loader
 offering none leaves presentation off, never an instance failure). `list` has room for 4 more names (≤ 2 taken before).
*>
fn void add_surface_extensions(NativeInstance* ni, char*[MAX_INSTANCE_EXTENSIONS]* list, uint* count) @private
{
	if (!has_extension(ni, null, gen::VK_KHR_SURFACE_EXTENSION_NAME)) return;
	uint base = *count;
	(*list)[(*count)++] = gen::VK_KHR_SURFACE_EXTENSION_NAME;
	$if $feat(WIN32):
		if (has_extension(ni, null, gen::VK_KHR_WIN32_SURFACE_EXTENSION_NAME))
		{
			(*list)[(*count)++] = gen::VK_KHR_WIN32_SURFACE_EXTENSION_NAME;
			ni.win32_surface = true;
		}
	$else
		if (has_extension(ni, null, gen::VK_KHR_XLIB_SURFACE_EXTENSION_NAME))
		{
			(*list)[(*count)++] = gen::VK_KHR_XLIB_SURFACE_EXTENSION_NAME;
			ni.xlib_surface = true;
		}
		if (has_extension(ni, null, gen::VK_KHR_XCB_SURFACE_EXTENSION_NAME))
		{
			(*list)[(*count)++] = gen::VK_KHR_XCB_SURFACE_EXTENSION_NAME;
			ni.xcb_surface = true;
		}
		if (has_extension(ni, null, gen::VK_KHR_WAYLAND_SURFACE_EXTENSION_NAME))
		{
			(*list)[(*count)++] = gen::VK_KHR_WAYLAND_SURFACE_EXTENSION_NAME;
			ni.wayland_surface = true;
		}
	$endif
	if (*count == base + 1)
	{
		*count = base;  // no platform surface: VK_KHR_surface alone is useless
		return;
	}
	ni.surface = true;
}

fn int snapshot(NativeInstance* ni) @private
{
	uint count = MAX_ADAPTERS;
	gen::VkPhysicalDevice[MAX_ADAPTERS] found;
	gen::VkResult r = ni.vki.enumeratePhysicalDevices(ni.instance, &count, &found[0]);
	if (r == gen::VK_INCOMPLETE)
	{
		say(ni.log, rhift::LOG_WARNING, "more physical devices than the snapshot bound: extra ones dropped");
	}
	else if (r != gen::VK_SUCCESS)
	{
		return fail(ni.log, "vkEnumeratePhysicalDevices", r);
	}
	if (count > MAX_ADAPTERS) count = MAX_ADAPTERS;  // H.3j E01: never trust a count past found[]
	// Stable sort by rank: 4 passes, enumeration order kept inside each rank. Each device's rank is read once (H.2e:
	// a driver answering differently per pass could add one device several times, past MAX_ADAPTERS).
	uint[MAX_ADAPTERS] ranks;
	bool null_seen;
	for (uint i = 0; i < count; i++)
	{
		if (!found[i])
		{
			// H.3j G01: a null VkPhysicalDevice (unwritten slot under an over-count, or a lie) would crash the loader's
			// next trampoline: dropped (rank 4 is never added). The rest of the list stays usable.
			ranks[i] = 4;
			null_seen = true;
			continue;
		}
		gen::VkPhysicalDeviceProperties props;
		ni.vki.getPhysicalDeviceProperties(found[i], &props);
		ranks[i] = rank_of(props.deviceType);  // H.3j E02: read once per device
	}
	if (null_seen)  // one line per snapshot, however many slots
	{
		say(ni.log, rhift::LOG_ERROR, "vkEnumeratePhysicalDevices listed a null physical device: dropped (driver contract)");
	}
	for (uint rank = 0; rank < 4; rank++)
	{
		for (uint i = 0; i < count; i++)
		{
			if (ranks[i] == rank) add_adapter(ni, found[i]);
		}
	}
	return rhift::STATUS_OK;
}

fn uint rank_of(gen::VkPhysicalDeviceType t) @private
{
	switch (t)
	{
		case gen::VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU: return 0;
		case gen::VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU: return 1;
		case gen::VK_PHYSICAL_DEVICE_TYPE_CPU: return 3;
		default: return 2;  // VIRTUAL_GPU / OTHER
	}
}

fn uint type_of(gen::VkPhysicalDeviceType t) @private
{
	switch (t)
	{
		case gen::VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU: return rhift::ADAPTER_TYPE_DISCRETE;
		case gen::VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU: return rhift::ADAPTER_TYPE_INTEGRATED;
		case gen::VK_PHYSICAL_DEVICE_TYPE_CPU: return rhift::ADAPTER_TYPE_SOFTWARE;
		default: return rhift::ADAPTER_TYPE_UNKNOWN;  // no ABI bucket for VIRTUAL_GPU / OTHER (kind only; usability = flags)
	}
}

fn void add_adapter(NativeInstance* ni, gen::VkPhysicalDevice device) @private
{
	if (ni.adapter_count >= MAX_ADAPTERS) return;  // H.3j E03
	gen::VkPhysicalDeviceIDProperties id = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_ID_PROPERTIES };
	gen::VkPhysicalDeviceProperties2 p2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_PROPERTIES_2, .pNext = &id };
	ni.vki.getPhysicalDeviceProperties2(device, &p2);
	gen::VkPhysicalDeviceProperties* p = &p2.properties;
	AdapterInfo* info = &ni.info[ni.adapter_count];
	pal::mem_set(info, 0, AdapterInfo::size);
	info.size = AdapterInfo::size;
	info.type = type_of(p.deviceType);
	info.vendor_id = p.vendorID;  // PCI id, or a Khronos vendor id (> 0xFFFF, e.g. Mesa 0x10005)
	info.device_id = p.deviceID;
	info.driver_version = p.driverVersion;  // vendor packing (u32)
	if (id.deviceLUIDValid)
	{
		pal::mem_copy(&info.luid, &id.deviceLUID, 8);
		info.luid_valid = 1;
	}
	pal::mem_copy(&info.uuid, &id.deviceUUID, 16);  // always filled by the driver (LUID is Windows-only)
	info.uuid_valid = 1;
	TextBuf missing;
	t0_check(ni, device, p.apiVersion, &missing);
	if (!missing.len) info.flags = rhift::ADAPTER_FLAG_T0;
	gen::VkPhysicalDeviceMemoryProperties mem;
	ni.vki.getPhysicalDeviceMemoryProperties(device, &mem);
	for (uint i = 0; i < mem.memoryHeapCount && i < gen::VK_MAX_MEMORY_HEAPS; i++)  // H.3j E04
	{
		if (!(mem.memoryHeaps[i].flags & gen::VK_MEMORY_HEAP_DEVICE_LOCAL_BIT)) continue;
		ulong size = mem.memoryHeaps[i].size;
		info.vram_bytes = size > ulong::max - info.vram_bytes ? ulong::max : info.vram_bytes + size;  // H.3j G02: saturate
	}
	copy_utf8(((char*)&p.deviceName[0])[:p.deviceName.len], &info.name);
	ni.devices[ni.adapter_count] = device;
	ni.device_api[ni.adapter_count] = p.apiVersion;
	ni.adapter_count++;
}

<*
 NUL-bounded UTF-8 `src` → `dst`, always NUL-terminated, cut on a code point boundary.
*>
fn void copy_utf8(char[] src, char[] dst) @private
{
	usz n;
	while (n < src.len && src[n]) n++;  // H.3j E05: an unterminated name stops at the array end
	if (n > dst.len - 1)
	{
		n = dst.len - 1;
		while (n && (src[n] & 0xC0) == 0x80) n--;
	}
	pal::mem_copy(dst.ptr, src.ptr, n);
	dst[n] = 0;
}

fn bool has_layer(NativeInstance* ni, char* name) @private
{
	uint count = MAX_LAYERS;
	gen::VkLayerProperties[MAX_LAYERS] layers;
	gen::VkResult r = ni.vkg.enumerateInstanceLayerProperties(&count, &layers[0]);
	if (r != gen::VK_SUCCESS && r != gen::VK_INCOMPLETE) return false;
	for (uint i = 0; i < count && i < MAX_LAYERS; i++)  // H.3j E06
	{
		// H.3j E07: name bounded by its array
		if (str_eq(cstr_bounded((char*)&layers[i].layerName[0], gen::VK_MAX_EXTENSION_NAME_SIZE), cstr(name))) return true;
	}
	return false;
}

<*
 `name` among the instance extensions of `layer` (null = loader + implicit layers).
*>
fn bool has_extension(NativeInstance* ni, char* layer, char* name) @private
{
	uint count = MAX_EXTENSIONS;
	gen::VkExtensionProperties[MAX_EXTENSIONS]* list = pal::mem_alloc(ni.alloc, gen::VkExtensionProperties::size * MAX_EXTENSIONS,
		gen::VkExtensionProperties::alignment) ?? null;
	if (!list)
	{
		ni.probe_oom = true;
		return false;
	}
	defer pal::mem_free(ni.alloc, list);
	pal::mem_set(list, 0, gen::VkExtensionProperties::size * MAX_EXTENSIONS);  // H.3j: a slot the driver skips reads empty
	gen::VkResult r = ni.vkg.enumerateInstanceExtensionProperties(layer, &count, &(*list)[0]);
	if (r != gen::VK_SUCCESS && r != gen::VK_INCOMPLETE) return false;
	for (uint i = 0; i < count && i < MAX_EXTENSIONS; i++)  // H.3j E08
	{
		// H.3j E09: name bounded by its array
		if (str_eq(cstr_bounded((char*)&(*list)[i].extensionName[0], gen::VK_MAX_EXTENSION_NAME_SIZE), cstr(name))) return true;
	}
	return false;
}

<*
 Debug-utils messenger: any thread. WARNING / ERROR → log_fn (validation ERROR counted); INFO dropped except our own
 heartbeat (device_close proves the report path is alive with it). Loader (GENERAL) errors → WARNING.
*>
fn gen::VkBool32 on_message(gen::VkDebugUtilsMessageSeverityFlagBitsEXT severity, gen::VkDebugUtilsMessageTypeFlagsEXT types,
	gen::VkDebugUtilsMessengerCallbackDataEXT* data, void* user) @private
{
	NativeInstance* ni = user;
	char[] id = data && data.pMessageIdName ? cstr_bounded(data.pMessageIdName, 256) : "";
	if (str_eq(id, cstr(HEARTBEAT_ID)))
	{
		pal::atomic_fetch_add(&ni.heartbeats, 1, SEQ_CST);
		return gen::VK_FALSE;
	}
	uint level;
	switch
	{
		case (severity & gen::VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT) != 0: level = rhift::LOG_ERROR;
		case (severity & gen::VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT) != 0: level = rhift::LOG_WARNING;
		default: return gen::VK_FALSE;
	}
	bool validation = (types & gen::VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT) != 0;
	if (level == rhift::LOG_ERROR && validation)
	{
		pal::atomic_fetch_add(&ni.validation_errors, 1, SEQ_CST);
		if (closing_match(pal::atomic_load(&ni.closing_thread, SEQ_CST), pal::thread_id()))
		{
			pal::atomic_fetch_add(&ni.closing_errors, 1, SEQ_CST);
		}
	}
	// Loader GENERAL errors describe the host machine (a stale third-party layer manifest, an unreadable ICD JSON),
	// not this API use: forwarded as WARNING so they stay visible without counting as validation failures.
	if (level == rhift::LOG_ERROR && !(types & (gen::VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT
		| gen::VK_DEBUG_UTILS_MESSAGE_TYPE_PERFORMANCE_BIT_EXT))) level = rhift::LOG_WARNING;
	char[] kind = validation ? "validation: "
		: types & gen::VK_DEBUG_UTILS_MESSAGE_TYPE_PERFORMANCE_BIT_EXT ? "performance: " : "loader: ";
	say(ni.log, level, kind, data && data.pMessage ? cstr_bounded(data.pMessage, rhift::MAX_LOG_BYTES) : "(no text)");
	return gen::VK_FALSE;
}

<*
 H.1 C17: a validation error counts toward the closing device's leaks only when raised on the destroying thread.
*>
fn bool closing_match(ulong closing_thread, ulong thread) @inline => closing_thread != 0 && closing_thread == thread;

fn void instance_close(void* native)
{
	NativeInstance* ni = native;
	if (!ni) return;
	// The core closes every device before this (instance_destroy).
	if (ni.wedged)
	{
		// H.1 C16: a leaked VkDevice may still run work: destroying its instance / unloading the driver is invalid, so
		// both stay. The persistent messenger (pUserData = ni, whose log + allocator point into the core Instance freed
		// right after this) is destroyed, then ni itself is freed. The leaked VkInstance still holds the create-time
		// messenger chained in VkInstanceCreateInfo.pNext (same pUserData, now dangling): per the spec
		// (VK_EXT_debug_utils) that one only reports during vkCreateInstance / vkDestroyInstance, and neither runs
		// again for this VkInstance, so it stays dormant (H.2b R133; freeing the wedge is M2 1.3).
		say(ni.log, rhift::LOG_ERROR, "instance closed with a busy device leaked: VkInstance + loader leaked too");
		if (ni.instance && ni.messenger && ni.vki.destroyDebugUtilsMessengerEXT)
		{
			ni.vki.destroyDebugUtilsMessengerEXT(ni.instance, ni.messenger, null);
		}
		ni.messenger = (gen::VkDebugUtilsMessengerEXT)0;
		pal::mem_free(ni.alloc, ni);
		return;
	}
	if (ni.instance && ni.vki.destroyInstance)
	{
		if (ni.messenger) ni.vki.destroyDebugUtilsMessengerEXT(ni.instance, ni.messenger, null);
		ni.vki.destroyInstance(ni.instance, null);
	}
	if (ni.lib) pal::lib_close(ni.lib);
	pal::mem_free(ni.alloc, ni);
}

fn uint adapter_count(void* native) => ((NativeInstance*)native).adapter_count;

fn void adapter_info(void* native, uint index, AdapterInfo* out)
{
	NativeInstance* ni = native;
	*out = ni.info[index];
}
