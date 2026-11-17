// H.3j: every value the Vulkan driver hands back, lied about through fake dispatch tables (no ICD: hand-built
// NativeInstance / NativeDevice, fake fn pointers in vkg / vki / vkd). Each test names the never-abort.md driver-value
// row (E = existing bound, G = guard added in H.3j) it covers; each goes red with that guard removed (h3-plan.md H.3j).
// Fakes never write past the capacity they are handed: they lie only through the counts / handles / values returned.
module rhift_vk_driver_values_test;
import rhift, rhift::pal, rhift::core::text, rhift::backend::vulkan @public, rhift::backend::vulkan::gen, std::core::test;

// ---------------------------------------------------------------------------------------------------------------
// World: allocator (records sizes, refuses huge requests, can plant records past the end of every allocation), log
// capture, zeroed instance + device wired to the fakes below.

struct TestAlloc
{
	usz max_size;
	usz refuse_over;
	char* tail;      // record planted after each allocation (read only by an index past the allocation)
	usz tail_len;
	uint tail_reps;
	char* body;      // record repeated over each allocation's own bytes (stale heap content a driver may not overwrite)
	usz body_len;
}

fn void* ta_alloc(void* user, usz size, usz alignment)
{
	TestAlloc* t = user;
	if (size > t.max_size) t.max_size = size;
	if (size > t.refuse_over) return null;
	pal::Allocator os = pal::os_allocator();
	usz extra = t.tail ? t.tail_len * t.tail_reps : 0;
	char* p = os.alloc_fn(null, size + extra, alignment);
	if (!p) return null;
	if (t.body) for (usz i = 0; i < size; i++) p[i] = t.body[i % t.body_len];
	for (usz i = 0; i < extra; i++) p[size + i] = t.tail[i % t.tail_len];
	return p;
}

fn void ta_free(void* user, void* p)
{
	pal::Allocator os = pal::os_allocator();
	os.free_fn(null, p);
}

struct Cap
{
	uint lines;
	uint errors;
	uint warnings;
	bool contract;  // an ERROR line naming the driver contract
	char[] needle;  // set by a test: an ERROR line containing it sets `needle_seen` (pins which guard refused)
	bool needle_seen;
}

fn bool has(char[] v, char[] s)
{
	if (s.len > v.len) return false;
	for (usz i = 0; i + s.len <= v.len; i++)
	{
		if (v[i:s.len] == s) return true;
	}
	return false;
}

fn void cap_sink(void* user, uint level, char* msg, usz len)
{
	Cap* c = user;
	c.lines++;
	if (level == rhift::LOG_ERROR) c.errors++;
	if (level == rhift::LOG_WARNING) c.warnings++;
	if (level == rhift::LOG_ERROR && has(msg[:len], "driver contract")) c.contract = true;
	if (level == rhift::LOG_ERROR && c.needle.len && has(msg[:len], c.needle)) c.needle_seen = true;
}

struct World
{
	TestAlloc ta;
	pal::Allocator a;
	Cap cap;
	Log log;
	NativeInstance ni;
	NativeDevice d;
}

const gen::VkPhysicalDevice PD = (gen::VkPhysicalDevice)(void*)(uptr)0x10;

fn void World.init(&self)
{
	pal::mem_set(self, 0, World::size);
	fk = {};
	fk.pd_report = 1;
	fk.pd_write = 1;
	fk.pds[0] = PD;
	fk.family_report = 1;
	fk.family_write = 1;
	fk.family_flags = gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT;
	fk.heap_count = 1;
	fk.heap_size = 1ul << 30;
	fk.heap_flags = gen::VK_MEMORY_HEAP_DEVICE_LOCAL_BIT;
	fk.req_size = 1 << 20;
	self.ta.refuse_over = 64 << 20;
	self.a = { .alloc_fn = &ta_alloc, .free_fn = &ta_free, .user = &self.ta };
	self.log = { &cap_sink, &self.cap };
	NativeInstance* ni = &self.ni;
	ni.alloc = &self.a;
	ni.log = &self.log;
	ni.vkg.enumerateInstanceLayerProperties = &fk_layers;
	ni.vkg.enumerateInstanceExtensionProperties = &fk_instance_extensions;
	ni.vki.enumeratePhysicalDevices = &fk_enum_pd;
	ni.vki.getPhysicalDeviceProperties = &fk_props;
	ni.vki.getPhysicalDeviceProperties2 = &fk_props2;
	ni.vki.getPhysicalDeviceFeatures = &fk_features;
	ni.vki.getPhysicalDeviceFeatures2 = &fk_features2;
	ni.vki.getPhysicalDeviceQueueFamilyProperties = &fk_families;
	ni.vki.getPhysicalDeviceMemoryProperties = &fk_memory_props;
	ni.vki.getPhysicalDeviceFormatProperties = &fk_format_props;
	ni.vki.enumerateDeviceExtensionProperties = &fk_device_extensions;
	ni.vki.createDevice = &fk_create_device;
	ni.vki.getDeviceProcAddr = &fk_gdpa;
	ni.vki.getPhysicalDeviceSurfaceSupportKHR = &fk_surface_support;
	ni.vki.getPhysicalDeviceSurfaceFormatsKHR = &fk_surface_formats;
	ni.vki.getPhysicalDeviceSurfaceCapabilitiesKHR = &fk_surface_caps;
	ni.vki.getPhysicalDeviceSurfacePresentModesKHR = &fk_present_modes;
	NativeDevice* d = &self.d;
	d.inst = ni;
	d.log = &self.log;
	d.device = (gen::VkDevice)(void*)(uptr)0x1000;
	d.physical = PD;
	d.memory_props.memoryTypeCount = 2;
	d.memory_props.memoryTypes[0] = { .propertyFlags = gen::VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, .heapIndex = 0 };
	d.memory_props.memoryTypes[1] = { .propertyFlags = gen::VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT
		| gen::VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, .heapIndex = 0 };
	d.memory_props.memoryHeapCount = 1;
	d.memory_props.memoryHeaps[0] = { .size = 1ul << 40, .flags = gen::VK_MEMORY_HEAP_DEVICE_LOCAL_BIT };
	d.max_buffer_size = ulong::max;
	d.max_allocation_size = ulong::max;
	d.limits.maxMemoryAllocationCount = 1 << 20;
	d.limits.maxSamplerAllocationCount = 4000;
	d.limits.maxPerStageResources = 1 << 20;
	d.vkd.createBuffer = &fk_create_buffer;
	d.vkd.destroyBuffer = &fk_destroy_buffer;
	d.vkd.getBufferMemoryRequirements = &fk_buffer_req;
	d.vkd.getImageMemoryRequirements = &fk_image_req;
	d.vkd.allocateMemory = &fk_allocate;
	d.vkd.freeMemory = &fk_free;
	d.vkd.mapMemory = &fk_map;
	d.vkd.bindBufferMemory = &fk_bind_buffer;
	d.vkd.bindImageMemory = &fk_bind_image;
	d.vkd.createImage = &fk_create_image;
	d.vkd.destroyImage = &fk_destroy_image;
	d.vkd.createImageView = &fk_create_view;
	d.vkd.destroyImageView = &fk_destroy_view;
	d.vkd.createSampler = &fk_create_sampler;
	d.vkd.destroySampler = &fk_destroy_sampler;
	d.vkd.createDescriptorSetLayout = &fk_create_set_layout;
	d.vkd.destroyDescriptorSetLayout = &fk_destroy_set_layout;
	d.vkd.createPipelineLayout = &fk_create_pipeline_layout;
	d.vkd.destroyPipelineLayout = &fk_destroy_pipeline_layout;
	d.vkd.createShaderModule = &fk_create_module;
	d.vkd.destroyShaderModule = &fk_destroy_module;
	d.vkd.createGraphicsPipelines = &fk_create_pipelines;
	d.vkd.destroyPipeline = &fk_destroy_pipeline;
	d.vkd.createDescriptorPool = &fk_create_pool;
	d.vkd.destroyDescriptorPool = &fk_destroy_pool;
	d.vkd.allocateDescriptorSets = &fk_allocate_sets;
	d.vkd.freeDescriptorSets = (gen::PFN_vkFreeDescriptorSets)&fk_noop;
	d.vkd.updateDescriptorSets = (gen::PFN_vkUpdateDescriptorSets)&fk_noop;
	d.vkd.cmdBindDescriptorSets = (gen::PFN_vkCmdBindDescriptorSets)&fk_noop;
	d.vkd.cmdCopyBufferToImage = (gen::PFN_vkCmdCopyBufferToImage)&fk_noop;
	d.vkd.cmdCopyBuffer = (gen::PFN_vkCmdCopyBuffer)&fk_noop;
	d.vkd.createCommandPool = &fk_create_command_pool;
	d.vkd.destroyCommandPool = &fk_destroy_command_pool;
	d.vkd.allocateCommandBuffers = &fk_allocate_cb;
	d.vkd.beginCommandBuffer = &fk_begin_cb;
	d.vkd.createSemaphore = &fk_create_semaphore;
	d.vkd.destroySemaphore = &fk_destroy_semaphore;
	d.vkd.getSemaphoreCounterValue = &fk_counter;
	d.vkd.queueSubmit2 = &fk_submit2;
	d.vkd.createSwapchainKHR = &fk_create_swapchain;
	d.vkd.destroySwapchainKHR = &fk_destroy_swapchain;
	d.vkd.getSwapchainImagesKHR = &fk_swapchain_images;
	d.vkd.acquireNextImageKHR = &fk_acquire;
}

// ---------------------------------------------------------------------------------------------------------------
// The lying driver. One global state block (tests run one at a time).

struct Fk
{
	// Physical devices.
	uint pd_report;
	uint pd_write;
	gen::VkPhysicalDevice[4] pds;
	bool null_pd_seen;     // any instance-level call got a null VkPhysicalDevice
	bool toggle_type;      // deviceType changes on every properties call
	uint props_calls;
	uint props2_calls;
	uint family_report;
	uint family_write;
	uint family_flags;
	uint heap_count;
	ulong heap_size;
	uint heap_flags;
	// Layer / extension lists: mode 0 = other names, 1 = unterminated 'L' x 256 + "XYZ" in specVersion,
	// 2 = entry 0 is WANTED.
	uint list_mode;
	uint list_report;      // count reported with the list (layers, instance extensions, device 2nd call)
	uint list_write;
	uint dext_report1;     // device extensions: count reported by the sizing call
	// Device level.
	uint creates;          // create / allocate calls so far (handles are 0x100 + n)
	uint null_at;          // the create call (1-based) that returns VK_SUCCESS with a null handle
	bool null_destroy;     // a destroy got a null handle
	uint destroys;
	ulong req_size;
	uint req_calls;
	uint alloc_calls;
	bool map_null;
	char[64] map_target;
	bool null_cb_begun;
	uint begin_calls;
	bool queue_null;
	bool null_device_seen; // vkGetDeviceProcAddr(null)
	ulong counter;
	uint submits;
	// Surface / swapchain.
	uint fmt_report1;
	uint fmt_report2;
	uint fmt_write;
	gen::VkFormat fmt_value;
	uint mode_report;
	uint caps_min;
	uint img_report1;
	uint img_report2;
	uint img_write;
	uint img_null_at;      // 1-based image index written null (0 = none)
	uint swapchain_creates;
	uint image_calls;
	uint acquire_index;
}

Fk fk;

const char[] WANTED = "VK_test_wanted";

fn void fill_name(char* dst, char[] src)
{
	for (usz i = 0; i < 256; i++) dst[i] = i < src.len ? src[i] : 0;
}

<* 'L' x 256 (no NUL) then "XYZ" in the next 4 bytes (specVersion, little endian). *>
fn void fill_unterminated(char* name, uint* spec)
{
	for (usz i = 0; i < 256; i++) name[i] = 'L';
	*spec = 'X' | 'Y' << 8 | 'Z' << 16;
}

<* The name the unterminated entry reads as without its array bound. *>
fn void unterminated_name(char[260]* out)
{
	for (usz i = 0; i < 256; i++) (*out)[i] = 'L';
	(*out)[256] = 'X';
	(*out)[257] = 'Y';
	(*out)[258] = 'Z';
	(*out)[259] = 0;
}

fn void fill_extension(gen::VkExtensionProperties* e, uint i)
{
	switch (fk.list_mode)
	{
		case 1: fill_unterminated(&e.extensionName[0], &e.specVersion);
		case 2: fill_name(&e.extensionName[0], i == 0 ? WANTED : "VK_other");
		default: fill_name(&e.extensionName[0], "VK_other");
	}
}

fn void fk_noop() {}

fn void see(gen::VkPhysicalDevice pd)
{
	if (!pd) fk.null_pd_seen = true;
}

fn gen::VkResult fk_enum_pd(gen::VkInstance instance, uint* count, gen::VkPhysicalDevice* out)
{
	uint n = *count < fk.pd_write ? *count : fk.pd_write;
	for (uint i = 0; i < n; i++) out[i] = fk.pds[i];
	*count = fk.pd_report;
	return gen::VK_SUCCESS;
}

const gen::VkPhysicalDeviceType[4] TYPES = { gen::VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU, gen::VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU,
	gen::VK_PHYSICAL_DEVICE_TYPE_VIRTUAL_GPU, gen::VK_PHYSICAL_DEVICE_TYPE_CPU };

fn void fk_props(gen::VkPhysicalDevice pd, gen::VkPhysicalDeviceProperties* p)
{
	see(pd);
	pal::mem_set(p, 0, gen::VkPhysicalDeviceProperties::size);
	p.apiVersion = gen::VK_API_VERSION_1_3;
	p.deviceType = fk.toggle_type ? TYPES[fk.props_calls % 4] : gen::VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU;
	fk.props_calls++;
	p.limits.maxImageDimension2D = 16384;
	p.limits.maxColorAttachments = 8;
	p.limits.maxViewportDimensions = { 16384, 16384 };
	p.limits.viewportBoundsRange = { -32768.0f, 32767.0f };
	p.limits.maxUniformBufferRange = 65536;
	p.limits.maxFramebufferWidth = 16384;
	p.limits.maxFramebufferHeight = 16384;
}

fn void fk_props2(gen::VkPhysicalDevice pd, gen::VkPhysicalDeviceProperties2* p)
{
	fk.props2_calls++;
	fk_props(pd, &p.properties);
}

fn void fk_features(gen::VkPhysicalDevice pd, gen::VkPhysicalDeviceFeatures* f) => see(pd);

fn void fk_features2(gen::VkPhysicalDevice pd, gen::VkPhysicalDeviceFeatures2* f)
{
	see(pd);
	f.features.fullDrawIndexUint32 = 1;
	for (gen::VkBaseOutStructure* b = f.pNext; b; b = b.pNext)
	{
		switch (b.sType)
		{
			case gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_1_FEATURES:
				((gen::VkPhysicalDeviceVulkan11Features*)b).shaderDrawParameters = 1;
			case gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES:
				((gen::VkPhysicalDeviceVulkan12Features*)b).timelineSemaphore = 1;
			case gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES:
				((gen::VkPhysicalDeviceVulkan13Features*)b).dynamicRendering = 1;
				((gen::VkPhysicalDeviceVulkan13Features*)b).synchronization2 = 1;
			default: break;
		}
	}
}

fn void fk_families(gen::VkPhysicalDevice pd, uint* count, gen::VkQueueFamilyProperties* out)
{
	see(pd);
	uint n = *count < fk.family_write ? *count : fk.family_write;
	for (uint i = 0; i < n; i++) out[i] = { .queueFlags = fk.family_flags, .queueCount = 1 };
	*count = fk.family_report;
}

fn void fk_memory_props(gen::VkPhysicalDevice pd, gen::VkPhysicalDeviceMemoryProperties* m)
{
	see(pd);
	pal::mem_set(m, 0, gen::VkPhysicalDeviceMemoryProperties::size);
	m.memoryHeapCount = fk.heap_count;  // may lie past VK_MAX_MEMORY_HEAPS: the array holds 16
	for (uint i = 0; i < gen::VK_MAX_MEMORY_HEAPS && i < fk.heap_count; i++)
	{
		m.memoryHeaps[i] = { .size = fk.heap_size, .flags = fk.heap_flags };
	}
}

fn void fk_format_props(gen::VkPhysicalDevice pd, gen::VkFormat f, gen::VkFormatProperties* p)
{
	see(pd);
	p.optimalTilingFeatures = 0xFFFF_FFFF;
}

fn gen::VkResult fk_layers(uint* count, gen::VkLayerProperties* out)
{
	uint n = *count < fk.list_write ? *count : fk.list_write;
	for (uint i = 0; i < n; i++)
	{
		if (fk.list_mode == 1)
		{
			fill_unterminated(&out[i].layerName[0], &out[i].specVersion);
		}
		else
		{
			fill_name(&out[i].layerName[0], "VK_LAYER_other");
		}
	}
	*count = fk.list_report;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_instance_extensions(char* layer, uint* count, gen::VkExtensionProperties* out)
{
	uint n = *count < fk.list_write ? *count : fk.list_write;
	for (uint i = 0; i < n; i++) fill_extension(&out[i], i);
	*count = fk.list_report;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_device_extensions(gen::VkPhysicalDevice pd, char* layer, uint* count, gen::VkExtensionProperties* out)
{
	see(pd);
	if (!out)
	{
		*count = fk.dext_report1;
		return gen::VK_SUCCESS;
	}
	uint n = *count < fk.list_write ? *count : fk.list_write;
	for (uint i = 0; i < n; i++) fill_extension(&out[i], i);
	*count = fk.list_report;
	return gen::VK_SUCCESS;
}

fn ulong next_handle()
{
	fk.creates++;
	return fk.creates == fk.null_at ? 0 : 0x100 + (ulong)fk.creates;
}

fn void destroyed(ulong h)
{
	fk.destroys++;
	if (!h) fk.null_destroy = true;
}

fn gen::VkResult fk_create_device(gen::VkPhysicalDevice pd, gen::VkDeviceCreateInfo* ci, gen::VkAllocationCallbacks* ac, gen::VkDevice* out)
{
	see(pd);
	*out = (gen::VkDevice)(void*)(uptr)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_get_queue(gen::VkDevice dv, uint family, uint index, gen::VkQueue* out)
{
	*out = fk.queue_null ? (gen::VkQueue)null : (gen::VkQueue)(void*)(uptr)0x2000;
}

fn gen::PFN_vkVoidFunction fk_gdpa(gen::VkDevice dv, char* name)
{
	if (!dv) fk.null_device_seen = true;
	if (vulkan::str_eq(vulkan::cstr(name), "vkGetDeviceQueue")) return (gen::PFN_vkVoidFunction)&fk_get_queue;
	return &fk_noop;  // every other device command present, never called by these tests
}

fn gen::VkResult fk_create_buffer(gen::VkDevice dv, gen::VkBufferCreateInfo* ci, gen::VkAllocationCallbacks* ac, gen::VkBuffer* out)
{
	*out = (gen::VkBuffer)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_buffer(gen::VkDevice dv, gen::VkBuffer h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn void fk_buffer_req(gen::VkDevice dv, gen::VkBuffer b, gen::VkMemoryRequirements* req)
{
	fk.req_calls++;
	*req = { .size = fk.req_size, .alignment = 256, .memoryTypeBits = 0xFFFF_FFFF };
}

fn void fk_image_req(gen::VkDevice dv, gen::VkImage i, gen::VkMemoryRequirements* req)
{
	fk.req_calls++;
	*req = { .size = fk.req_size, .alignment = 256, .memoryTypeBits = 0xFFFF_FFFF };
}

fn gen::VkResult fk_allocate(gen::VkDevice dv, gen::VkMemoryAllocateInfo* info, gen::VkAllocationCallbacks* ac, gen::VkDeviceMemory* out)
{
	fk.alloc_calls++;
	*out = (gen::VkDeviceMemory)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_free(gen::VkDevice dv, gen::VkDeviceMemory h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_map(gen::VkDevice dv, gen::VkDeviceMemory m, gen::VkDeviceSize offset, gen::VkDeviceSize size,
	gen::VkMemoryMapFlags flags, void** out)
{
	*out = fk.map_null ? null : &fk.map_target;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_bind_buffer(gen::VkDevice dv, gen::VkBuffer b, gen::VkDeviceMemory m, gen::VkDeviceSize o) => gen::VK_SUCCESS;
fn gen::VkResult fk_bind_image(gen::VkDevice dv, gen::VkImage i, gen::VkDeviceMemory m, gen::VkDeviceSize o) => gen::VK_SUCCESS;

fn gen::VkResult fk_create_image(gen::VkDevice dv, gen::VkImageCreateInfo* ci, gen::VkAllocationCallbacks* ac, gen::VkImage* out)
{
	*out = (gen::VkImage)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_image(gen::VkDevice dv, gen::VkImage h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_view(gen::VkDevice dv, gen::VkImageViewCreateInfo* ci, gen::VkAllocationCallbacks* ac, gen::VkImageView* out)
{
	*out = (gen::VkImageView)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_view(gen::VkDevice dv, gen::VkImageView h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_sampler(gen::VkDevice dv, gen::VkSamplerCreateInfo* ci, gen::VkAllocationCallbacks* ac, gen::VkSampler* out)
{
	*out = (gen::VkSampler)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_sampler(gen::VkDevice dv, gen::VkSampler h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_set_layout(gen::VkDevice dv, gen::VkDescriptorSetLayoutCreateInfo* ci, gen::VkAllocationCallbacks* ac,
	gen::VkDescriptorSetLayout* out)
{
	*out = (gen::VkDescriptorSetLayout)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_set_layout(gen::VkDevice dv, gen::VkDescriptorSetLayout h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_pipeline_layout(gen::VkDevice dv, gen::VkPipelineLayoutCreateInfo* ci, gen::VkAllocationCallbacks* ac,
	gen::VkPipelineLayout* out)
{
	*out = (gen::VkPipelineLayout)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_pipeline_layout(gen::VkDevice dv, gen::VkPipelineLayout h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_module(gen::VkDevice dv, gen::VkShaderModuleCreateInfo* ci, gen::VkAllocationCallbacks* ac,
	gen::VkShaderModule* out)
{
	*out = (gen::VkShaderModule)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_module(gen::VkDevice dv, gen::VkShaderModule h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_pipelines(gen::VkDevice dv, gen::VkPipelineCache cache, uint n, gen::VkGraphicsPipelineCreateInfo* ci,
	gen::VkAllocationCallbacks* ac, gen::VkPipeline* out)
{
	*out = (gen::VkPipeline)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_pipeline(gen::VkDevice dv, gen::VkPipeline h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_create_pool(gen::VkDevice dv, gen::VkDescriptorPoolCreateInfo* ci, gen::VkAllocationCallbacks* ac,
	gen::VkDescriptorPool* out)
{
	*out = (gen::VkDescriptorPool)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_pool(gen::VkDevice dv, gen::VkDescriptorPool h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_allocate_sets(gen::VkDevice dv, gen::VkDescriptorSetAllocateInfo* ai, gen::VkDescriptorSet* out)
{
	for (uint i = 0; i < ai.descriptorSetCount; i++) out[i] = (gen::VkDescriptorSet)next_handle();
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_create_command_pool(gen::VkDevice dv, gen::VkCommandPoolCreateInfo* ci, gen::VkAllocationCallbacks* ac,
	gen::VkCommandPool* out)
{
	*out = (gen::VkCommandPool)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_command_pool(gen::VkDevice dv, gen::VkCommandPool h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_allocate_cb(gen::VkDevice dv, gen::VkCommandBufferAllocateInfo* info, gen::VkCommandBuffer* out)
{
	*out = (gen::VkCommandBuffer)(void*)(uptr)next_handle();
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_begin_cb(gen::VkCommandBuffer cb, gen::VkCommandBufferBeginInfo* info)
{
	fk.begin_calls++;
	if (!cb) fk.null_cb_begun = true;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_create_semaphore(gen::VkDevice dv, gen::VkSemaphoreCreateInfo* ci, gen::VkAllocationCallbacks* ac,
	gen::VkSemaphore* out)
{
	*out = (gen::VkSemaphore)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_semaphore(gen::VkDevice dv, gen::VkSemaphore h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_counter(gen::VkDevice dv, gen::VkSemaphore s, ulong* out)
{
	*out = fk.counter;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_submit2(gen::VkQueue q, uint n, gen::VkSubmitInfo2* info, gen::VkFence fence)
{
	fk.submits++;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_surface_support(gen::VkPhysicalDevice pd, uint family, gen::VkSurfaceKHR s, gen::VkBool32* out)
{
	*out = 1;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_surface_formats(gen::VkPhysicalDevice pd, gen::VkSurfaceKHR s, uint* count, gen::VkSurfaceFormatKHR* out)
{
	if (!out)
	{
		*count = fk.fmt_report1;
		return gen::VK_SUCCESS;
	}
	uint n = *count < fk.fmt_write ? *count : fk.fmt_write;
	for (uint i = 0; i < n; i++) out[i] = { .format = fk.fmt_value, .colorSpace = gen::VK_COLOR_SPACE_SRGB_NONLINEAR_KHR };
	*count = fk.fmt_report2;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_surface_caps(gen::VkPhysicalDevice pd, gen::VkSurfaceKHR s, gen::VkSurfaceCapabilitiesKHR* caps)
{
	*caps = {
		.minImageCount = fk.caps_min,
		.maxImageCount = 0,
		.currentExtent = { 64, 64 },
		.minImageExtent = { 1, 1 },
		.maxImageExtent = { 4096, 4096 },
		.maxImageArrayLayers = 1,
		.supportedCompositeAlpha = gen::VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
		.supportedUsageFlags = 0xFFFF_FFFF,
	};
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_present_modes(gen::VkPhysicalDevice pd, gen::VkSurfaceKHR s, uint* count, gen::VkPresentModeKHR* out)
{
	for (uint i = 0; i < *count; i++) out[i] = gen::VK_PRESENT_MODE_FIFO_KHR;
	*count = fk.mode_report;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_create_swapchain(gen::VkDevice dv, gen::VkSwapchainCreateInfoKHR* ci, gen::VkAllocationCallbacks* ac,
	gen::VkSwapchainKHR* out)
{
	fk.swapchain_creates++;
	*out = (gen::VkSwapchainKHR)next_handle();
	return gen::VK_SUCCESS;
}

fn void fk_destroy_swapchain(gen::VkDevice dv, gen::VkSwapchainKHR h, gen::VkAllocationCallbacks* ac) => destroyed((ulong)h);

fn gen::VkResult fk_swapchain_images(gen::VkDevice dv, gen::VkSwapchainKHR sc, uint* count, gen::VkImage* out)
{
	fk.image_calls++;
	if (!out)
	{
		*count = fk.img_report1;
		return gen::VK_SUCCESS;
	}
	uint n = *count < fk.img_write ? *count : fk.img_write;
	for (uint i = 0; i < n; i++) out[i] = i + 1 == fk.img_null_at ? (gen::VkImage)0 : (gen::VkImage)(0x900 + i);
	*count = fk.img_report2;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_acquire(gen::VkDevice dv, gen::VkSwapchainKHR sc, ulong timeout, gen::VkSemaphore s, gen::VkFence f, uint* index)
{
	*index = fk.acquire_index;
	return gen::VK_SUCCESS;
}

// ---------------------------------------------------------------------------------------------------------------
// Counts + indices + null handles on the instance side.

// E01 + G01: an over-count (unwritten slots stay null) and a null handle in the list: both dropped, never queried;
// one ERROR "(driver contract)" per snapshot.
fn void h3j_physical_device_list() @test
{
	World w;
	w.init();
	fk.pds = { PD, (gen::VkPhysicalDevice)(void*)(uptr)0x20, (gen::VkPhysicalDevice)null, (gen::VkPhysicalDevice)null };
	fk.pd_write = 2;
	fk.pd_report = 1000;
	test::eq(vulkan::snapshot(&w.ni), rhift::STATUS_OK);
	test::eq(w.ni.adapter_count, 2u);
	test::@check(!fk.null_pd_seen, "a null VkPhysicalDevice reached the driver");
	test::@check(w.cap.contract, "dropped devices not reported as a driver-contract ERROR");
	test::eq(w.cap.errors, 1u);  // one line, not one per slot
	// A null handle inside the reported count.
	w.init();
	fk.pds = { PD, (gen::VkPhysicalDevice)null, (gen::VkPhysicalDevice)(void*)(uptr)0x20, (gen::VkPhysicalDevice)null };
	fk.pd_write = 3;
	fk.pd_report = 3;
	test::eq(vulkan::snapshot(&w.ni), rhift::STATUS_OK);
	test::eq(w.ni.adapter_count, 2u);
	test::@check(!fk.null_pd_seen, "a null VkPhysicalDevice reached the driver");
	test::@check(w.cap.contract, "dropped device not reported as a driver-contract ERROR");
	test::eq(w.cap.errors, 1u);
	for (uint i = 0; i < w.ni.adapter_count; i++) test::@check((void*)w.ni.devices[i] != null, "null device kept at %s", i);
}

// E02: deviceType answered differently on every call: each device ranked once, added once.
fn void h3j_rank_read_once() @test
{
	World w;
	w.init();
	fk.toggle_type = true;
	test::eq(vulkan::snapshot(&w.ni), rhift::STATUS_OK);
	test::eq(w.ni.adapter_count, 1u);
}

// E03: add past MAX_ADAPTERS: no query, no write.
fn void h3j_adapter_bound() @test
{
	World w;
	w.init();
	w.ni.adapter_count = vulkan::MAX_ADAPTERS;
	vulkan::add_adapter(&w.ni, PD);
	test::eq(w.ni.adapter_count, vulkan::MAX_ADAPTERS);
	test::eq(fk.props2_calls, 0u);
}

// E04 + G02: memoryHeapCount past VK_MAX_MEMORY_HEAPS; device-local heap sizes summing past 2^64 saturate.
fn void h3j_vram_sum() @test
{
	World w;
	w.init();
	fk.heap_count = 1000;
	fk.heap_size = 1;
	vulkan::add_adapter(&w.ni, PD);
	test::eq(w.ni.info[0].vram_bytes, (ulong)gen::VK_MAX_MEMORY_HEAPS);
	w.init();
	fk.heap_count = 2;
	fk.heap_size = (ulong::max >> 1) + 1;
	vulkan::add_adapter(&w.ni, PD);
	test::eq(w.ni.info[0].vram_bytes, ulong::max);
	// Not device-local: not counted.
	w.init();
	fk.heap_flags = 0;
	vulkan::add_adapter(&w.ni, PD);
	test::eq(w.ni.info[0].vram_bytes, 0ul);
}

// E05: an unterminated deviceName stops at its array end (the destination is larger here, so only the source bound
// holds it).
fn void h3j_copy_utf8_source_bound() @test
{
	char[8] src = { 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H' };
	char[16] dst;
	vulkan::copy_utf8(src[:4], &dst);
	test::eq((String)vulkan::cstr(&dst[0]), "ABCD");
	// Longer than the destination: cut, NUL-terminated.
	char[4] small;
	vulkan::copy_utf8(src[:8], &small);
	test::eq((String)vulkan::cstr(&small[0]), "ABC");
}

// ---------------------------------------------------------------------------------------------------------------
// Strings: layer / extension names bounded by their arrays; counts bounded by the arrays / allocations.

// E06: layer count past the stack array.
fn void h3j_layer_count() @test
{
	World w;
	w.init();
	fk.list_write = vulkan::MAX_LAYERS;
	fk.list_report = 1000;
	test::@check(!vulkan::has_layer(&w.ni, "VK_LAYER_KHRONOS_validation"), "absent layer found");
}

// E07: unterminated layerName.
fn void h3j_layer_name_bound() @test
{
	World w;
	w.init();
	fk.list_mode = 1;
	fk.list_write = 1;
	fk.list_report = 1;
	char[260] name;
	unterminated_name(&name);
	test::@check(!vulkan::has_layer(&w.ni, &name[0]), "name read past layerName[256]");
}

<* Plant `count` WANTED extension records after every allocation. *>
fn void plant_wanted(World* w, gen::VkExtensionProperties* rec, uint count)
{
	pal::mem_set(rec, 0, gen::VkExtensionProperties::size);
	fill_name(&rec.extensionName[0], WANTED);
	w.ta.tail = (char*)rec;
	w.ta.tail_len = gen::VkExtensionProperties::size;
	w.ta.tail_reps = count;
}

// E08: instance extension count past the 512-entry list (WANTED planted past it).
fn void h3j_instance_extension_count() @test
{
	World w;
	w.init();
	gen::VkExtensionProperties rec;
	plant_wanted(&w, &rec, 2);
	fk.list_write = vulkan::MAX_EXTENSIONS;
	fk.list_report = vulkan::MAX_EXTENSIONS + 1;
	test::@check(!vulkan::has_extension(&w.ni, null, WANTED), "read past the extension list");
	test::@check(!w.ni.probe_oom, "probe oom");
	// Sanity: a listed name is found.
	fk.list_mode = 2;
	fk.list_report = 1;
	test::@check(vulkan::has_extension(&w.ni, null, WANTED), "listed extension missed");
}

// E09: unterminated extensionName.
fn void h3j_instance_extension_name_bound() @test
{
	World w;
	w.init();
	fk.list_mode = 1;
	fk.list_write = 1;
	fk.list_report = 1;
	char[260] name;
	unterminated_name(&name);
	test::@check(!vulkan::has_extension(&w.ni, null, &name[0]), "name read past extensionName[256]");
}

// E10: a sizing count of 2^32 - 1 never sizes the allocation.
fn void h3j_device_extension_sizing() @test
{
	World w;
	w.init();
	fk.dext_report1 = 0xFFFF_FFFF;
	fk.list_mode = 2;
	fk.list_write = 1;
	fk.list_report = 1;
	bool oom;
	test::@check(vulkan::device_has_extension(&w.ni, PD, WANTED, &oom), "listed extension missed");
	test::@check(!oom, "allocation sized by the lie");
	test::@check(w.ta.max_size <= (usz)vulkan::MAX_DEVICE_EXTENSIONS * gen::VkExtensionProperties::size, "size %s",
		w.ta.max_size);
}

// E11: the second count past the first (WANTED planted past the allocation).
fn void h3j_device_extension_second_count() @test
{
	World w;
	w.init();
	gen::VkExtensionProperties rec;
	plant_wanted(&w, &rec, 2);
	fk.dext_report1 = 4;
	fk.list_write = 4;
	fk.list_report = 6;
	bool oom;
	test::@check(!vulkan::device_has_extension(&w.ni, PD, WANTED, &oom), "read past the allocation");
	test::@check(!oom, "oom");
}

// E12: unterminated device extensionName.
fn void h3j_device_extension_name_bound() @test
{
	World w;
	w.init();
	fk.dext_report1 = 1;
	fk.list_mode = 1;
	fk.list_write = 1;
	fk.list_report = 1;
	char[260] name;
	unterminated_name(&name);
	bool oom;
	test::@check(!vulkan::device_has_extension(&w.ni, PD, &name[0], &oom), "name read past extensionName[256]");
}

// E08 / E11 / E19 tail: the driver reports more entries than it writes (2nd count within the allocation). Each
// allocation starts filled with the wanted record (stale heap): an unwritten slot must read empty, never a match.
fn void h3j_lists_unwritten_slots() @test
{
	World w;
	w.init();
	gen::VkExtensionProperties rec;
	pal::mem_set(&rec, 0, gen::VkExtensionProperties::size);
	fill_name(&rec.extensionName[0], WANTED);
	w.ta.body = (char*)&rec;
	w.ta.body_len = gen::VkExtensionProperties::size;
	fk.list_write = 1;
	fk.list_report = 3;
	test::@check(!vulkan::has_extension(&w.ni, null, WANTED), "instance list: unwritten slot read as listed");
	fk.dext_report1 = 4;
	bool oom;
	test::@check(!vulkan::device_has_extension(&w.ni, PD, WANTED, &oom), "device list: unwritten slot read as listed");
	test::@check(!oom, "oom");
	// Surface formats: wanted format in every stale slot, the driver writes one other format and reports 4.
	World w2;
	NativeSwapchain s;
	SwapchainDesc sd = { .size = SwapchainDesc::size, .format = rhift::FORMAT_BGRA8_UNORM,
		.usage = rhift::TEXTURE_USAGE_COLOR_ATTACHMENT, .present_mode = rhift::PRESENT_FIFO };
	swapchain_world(&w2, &s);
	gen::VkSurfaceFormatKHR frec = { .format = gen::VK_FORMAT_B8G8R8A8_UNORM, .colorSpace = gen::VK_COLOR_SPACE_SRGB_NONLINEAR_KHR };
	w2.ta.body = (char*)&frec;
	w2.ta.body_len = gen::VkSurfaceFormatKHR::size;
	fk.fmt_value = gen::VK_FORMAT_R8_UNORM;
	fk.fmt_report1 = 4;
	fk.fmt_write = 1;
	fk.fmt_report2 = 4;
	test::eq(vulkan::pick_config(&s, &sd), rhift::STATUS_UNSUPPORTED);
}

// ---------------------------------------------------------------------------------------------------------------
// Queue families + memory types.

// E13: queue family count past the 32-entry array.
fn void h3j_queue_family_count() @test
{
	World w;
	w.init();
	fk.family_flags = gen::VK_QUEUE_TRANSFER_BIT;
	fk.family_write = vulkan::MAX_QUEUE_FAMILIES;
	fk.family_report = 1000;
	TextBuf missing;
	test::eq(vulkan::t0_check(&w.ni, PD, gen::VK_API_VERSION_1_3, &missing), vulkan::NO_FAMILY);
	test::@check(has(missing.view(), "graphics+compute queue family"), "%s", (String)missing.view());
}

// E14: T0Facts.family_count past the array. The facts sit in front of a block of graphics + compute flags with
// queues, so a read past family_flags[] would find a family.
struct FactsThenFamilies
{
	T0Facts f;
	uint[64] after;
}

fn void h3j_floor_family_count() @test
{
	FactsThenFamilies x;
	foreach (&a : x.after) *a = gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT;
	foreach (&q : x.f.family_queues) *q = gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT;
	x.f.family_count = 1000;
	TextBuf missing;
	test::eq(vulkan::t0_floor(&x.f, &missing), vulkan::NO_FAMILY);
}

// E16: memoryTypeCount past the 32 types. memoryHeapCount (the word after memoryTypes[31]) = 1 = DEVICE_LOCAL.
fn void h3j_memory_type_count() @test
{
	World w;
	w.init();
	w.d.memory_props.memoryTypeCount = 1000;
	for (uint i = 0; i < 32; i++) w.d.memory_props.memoryTypes[i] = { .propertyFlags = 0, .heapIndex = 0 };
	w.d.memory_props.memoryHeapCount = 1;
	test::eq(vulkan::first_type(&w.d, 0xFFFF_FFFF, gen::VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT), vulkan::NO_MEMORY_TYPE);
}

// E17: a memory type naming a heap past the heap list: ERROR "(driver contract)" + INTERNAL before any allocation.
// Boundaries: heapIndex == memoryHeapCount; heapIndex == VK_MAX_MEMORY_HEAPS under a count lie. The heap at the
// index holds a big stale size, so a loosened guard would allocate.
fn void h3j_memory_heap_index() @test
{
	gen::VkMemoryRequirements req = { .size = 4096, .alignment = 256, .memoryTypeBits = 1 };
	gen::VkDeviceMemory m;
	World w;
	w.init();
	w.d.memory_props.memoryTypes[0].heapIndex = 5;
	w.d.memory_props.memoryHeaps[5].size = 1ul << 40;  // a stale heap past memoryHeapCount
	test::eq(vulkan::memory_alloc(&w.d, rhift::MEMORY_DEVICE, &req, 1, "test", &m), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(fk.alloc_calls, 0u);
	// heapIndex == memoryHeapCount (1).
	w.init();
	w.d.memory_props.memoryTypes[0].heapIndex = 1;
	w.d.memory_props.memoryHeaps[1].size = 1ul << 40;
	test::eq(vulkan::memory_alloc(&w.d, rhift::MEMORY_DEVICE, &req, 1, "test", &m), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(fk.alloc_calls, 0u);
	// heapIndex == VK_MAX_MEMORY_HEAPS (16), memoryHeapCount lies (1000): memoryHeaps[16] is past the array.
	w.init();
	w.d.memory_props.memoryTypes[0].heapIndex = gen::VK_MAX_MEMORY_HEAPS;
	w.d.memory_props.memoryHeapCount = 1000;
	test::eq(vulkan::memory_alloc(&w.d, rhift::MEMORY_DEVICE, &req, 1, "test", &m), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(fk.alloc_calls, 0u);
	w.init();
	w.d.memory_props.memoryTypes[0].heapIndex = 99;  // far past VK_MAX_MEMORY_HEAPS
	w.d.memory_props.memoryHeapCount = 1000;
	test::eq(vulkan::memory_alloc(&w.d, rhift::MEMORY_DEVICE, &req, 1, "test", &m), rhift::STATUS_INTERNAL);
	test::eq(fk.alloc_calls, 0u);
}

// ---------------------------------------------------------------------------------------------------------------
// Sizes: memory requirements + the map.

// G06: requirements of 0 or below the resource's bytes: ERROR + INTERNAL before any allocation.
fn void h3j_memory_requirements_size() @test
{
	World w;
	w.init();
	BufferDesc bd = { .size = BufferDesc::size, .usage = rhift::BUFFER_USAGE_UNIFORM, .byte_size = 4096,
		.memory = rhift::MEMORY_UPLOAD };
	void* b;
	void* mapped;
	fk.req_size = 16;
	test::eq(vulkan::buffer_create(&w.d, &bd, &b, &mapped), rhift::STATUS_INTERNAL);
	test::eq(fk.alloc_calls, 0u);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.d.live_children, 0u);
	test::@check(!b && !mapped, "outputs set");
	fk.req_size = 0;
	test::eq(vulkan::buffer_create(&w.d, &bd, &b, &mapped), rhift::STATUS_INTERNAL);
	test::eq(fk.alloc_calls, 0u);
	test::eq(w.d.live_children, 0u);
	// At the size: made, then freed clean.
	fk.req_size = 4096;
	test::eq(vulkan::buffer_create(&w.d, &bd, &b, &mapped), rhift::STATUS_OK);
	test::@check(mapped == &fk.map_target, "mapped");
	vulkan::buffer_destroy(b);
	test::eq(w.d.live_children, 0u);
	test::eq(w.d.allocations, 0u);
	test::@check(!fk.null_destroy, "null handle destroyed");
}

// G08: vkMapMemory VK_SUCCESS with a null pointer (the host writes through it).
fn void h3j_map_null() @test
{
	World w;
	w.init();
	BufferDesc bd = { .size = BufferDesc::size, .usage = rhift::BUFFER_USAGE_UNIFORM, .byte_size = 4096,
		.memory = rhift::MEMORY_UPLOAD };
	void* b;
	void* mapped;
	fk.map_null = true;
	test::eq(vulkan::buffer_create(&w.d, &bd, &b, &mapped), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.d.live_children, 0u);
	test::eq(w.d.allocations, 0u);
}

// ---------------------------------------------------------------------------------------------------------------
// Null handles on VK_SUCCESS: every counted create. Each: INTERNAL + ERROR, nothing counted, no null destroyed.

macro void null_handle(World* w, int status)
{
	test::eq(status, rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.cap.errors, 1u);
	test::eq(w.d.live_children, 0u);
	test::eq(w.d.allocations, 0u);
	test::eq(w.d.samplers, 0u);
	test::@check(!fk.null_destroy, "null handle destroyed");
}

// G05 + G07: vkCreateBuffer, vkAllocateMemory.
fn void h3j_null_buffer_memory() @test
{
	World w;
	BufferDesc bd = { .size = BufferDesc::size, .usage = rhift::BUFFER_USAGE_UNIFORM, .byte_size = 4096,
		.memory = rhift::MEMORY_DEVICE };
	void* b;
	void* mapped;
	w.init();
	fk.null_at = 1;
	null_handle(&w, vulkan::buffer_create(&w.d, &bd, &b, &mapped));
	test::eq(fk.req_calls, 0u);
	w.init();
	fk.null_at = 2;
	null_handle(&w, vulkan::buffer_create(&w.d, &bd, &b, &mapped));
	test::eq(fk.alloc_calls, 1u);
}

// G09 + G10: vkCreateImage, vkCreateImageView.
fn void h3j_null_image_view() @test
{
	World w;
	TextureDesc td = { .size = TextureDesc::size, .dim = 2, .format = rhift::FORMAT_RGBA8_UNORM,
		.usage = rhift::TEXTURE_USAGE_SAMPLED, .width = 4, .height = 4, .depth_or_layers = 1, .mip_count = 1,
		.sample_count = 1 };
	void* t;
	w.init();
	fk.null_at = 1;
	null_handle(&w, vulkan::texture_create(&w.d, &td, &t));
	test::eq(fk.req_calls, 0u);
	w.init();
	NativeTexture tex = { .dev = &w.d, .image = (gen::VkImage)0x55 };
	void* v;
	fk.null_at = 1;
	null_handle(&w, vulkan::view_create(&w.d, &tex, rhift::TEXTURE_USAGE_SAMPLED, rhift::FORMAT_RGBA8_UNORM, 0, 1, &v));
	test::@check(!v, "view out");
}

// G11: vkCreateSampler (host sampler).
fn void h3j_null_sampler() @test
{
	World w;
	w.init();
	SamplerDesc sd = { .size = SamplerDesc::size };
	void* s;
	fk.null_at = 1;
	null_handle(&w, vulkan::sampler_create(&w.d, &sd, &s));
	test::@check(!s, "sampler out");
}

// G12 + G13 + G14: static sampler, descriptor set layout, pipeline layout.
fn void h3j_null_layout_parts() @test
{
	LayoutBinding lb = { .binding = 0, .flags = rhift::BINDING_FLAG_STATIC_SAMPLER };
	LayoutSet set = { .set = 0, .binding_count = 1, .bindings = &lb };
	PipelineLayoutDesc pd = { .size = PipelineLayoutDesc::size, .sets = &set, .set_count = 1 };
	for (uint at = 1; at <= 3; at++)
	{
		World w;
		w.init();
		fk.null_at = at;
		NativeLayout* l = pal::mem_alloc(&w.a, NativeLayout::size, NativeLayout::alignment)!!;
		pal::mem_set(l, 0, NativeLayout::size);
		l.dev = &w.d;
		int status = vulkan::build_layout(&w.d, l, &pd, 1, 1, 1);
		vulkan::layout_destroy(l);
		null_handle(&w, status);
	}
}

// G15 + G16: vkCreateShaderModule, vkCreateGraphicsPipelines.
fn void h3j_null_module_pipeline() @test
{
	uint[4] words;
	ShaderBlob blob = { .bytes = &words, .byte_size = 16, .entry = "main" };
	World w;
	w.init();
	gen::VkShaderModule m;
	fk.null_at = 1;
	null_handle(&w, vulkan::shader_module(&w.d, &blob, &m));
	test::eq((ulong)m, 0ul);
	w.init();
	NativeLayout l = { .dev = &w.d, .layout = (gen::VkPipelineLayout)0x77 };
	GraphicsPipelineDesc gd = { .size = GraphicsPipelineDesc::size, .vertex = blob };
	void* p;
	fk.null_at = 2;  // module 1, pipeline 2
	null_handle(&w, vulkan::pipeline_create(&w.d, &l, &gd, &p));
	test::@check(!p, "pipeline out");
	test::eq(fk.destroys, 1u);  // the module
}

// G17: vkCreateDescriptorPool.
fn void h3j_null_descriptor_pool() @test
{
	World w;
	w.init();
	fk.null_at = 1;
	null_handle(&w, vulkan::device_bind_open(&w.d, 64, 16));
	test::eq(w.d.descriptor_capacity, 0u);
}

// G26: vkAllocateDescriptorSets VK_SUCCESS with a null set (an empty set: no writes, the handle is the only output).
fn void h3j_null_descriptor_set() @test
{
	LayoutSet set = { .set = 0 };
	for (uint at = 1; at <= 2; at++)
	{
		World w;
		w.init();
		w.d.descriptor_pool = (gen::VkDescriptorPool)0x55;
		w.d.descriptor_capacity = 16;
		w.d.sampler_capacity = 16;
		NativeLayout l = { .dev = &w.d };
		void* g;
		fk.null_at = at;  // 1 = the set (null), 2 = past it (honest)
		int status = vulkan::group_create(&w.d, &l, &set, null, null, 0, &g);
		if (at == 1)
		{
			null_handle(&w, status);
			test::@check(!g, "group out");
			continue;
		}
		test::eq(status, rhift::STATUS_OK);
		test::@check(g != null, "honest group");
		vulkan::group_destroy(g);
	}
}

// G18 + G19: vkCreateCommandPool, vkAllocateCommandBuffers (a null VkCommandBuffer never begun).
fn void h3j_null_command_list() @test
{
	void* l;
	World w;
	w.init();
	fk.null_at = 1;
	null_handle(&w, vulkan::list_create(&w.d, rhift::QUEUE_GRAPHICS, &l));
	test::eq(fk.begin_calls, 0u);
	w.init();
	fk.null_at = 2;
	null_handle(&w, vulkan::list_create(&w.d, rhift::QUEUE_GRAPHICS, &l));
	test::@check(!fk.null_cb_begun, "null command buffer begun");
	test::eq(fk.begin_calls, 0u);
	test::@check(!l, "list out");
}

// G20 + G21: timeline semaphore, swapchain binary semaphores (the third of the ring).
fn void h3j_null_semaphores() @test
{
	World w;
	w.init();
	gen::VkSemaphore s;
	fk.null_at = 1;
	null_handle(&w, vulkan::make_timeline(&w.d, &s));
	w.init();
	NativeSwapchain sc = { .dev = &w.d };
	fk.null_at = 3;
	test::eq(vulkan::make_semaphores(&sc), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.d.live_children, 2u);  // the two made before (the caller's swapchain_free destroys them)
}

// G03 + G04: vkCreateDevice null (never handed to vkGetDeviceProcAddr), vkGetDeviceQueue null.
fn void h3j_null_device_queue() @test
{
	World w;
	w.init();
	w.ni.devices[0] = PD;
	w.ni.device_api[0] = gen::VK_API_VERSION_1_3;
	w.ni.adapter_count = 1;
	NativeDevice d = { .inst = &w.ni, .log = &w.log };
	fk.null_at = 1;
	test::eq(vulkan::open_device(&d, 0), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::@check(!fk.null_device_seen, "vkGetDeviceProcAddr(null)");
	// Queue.
	w.init();
	w.ni.devices[0] = PD;
	w.ni.device_api[0] = gen::VK_API_VERSION_1_3;
	w.ni.adapter_count = 1;
	d = { .inst = &w.ni, .log = &w.log };
	fk.queue_null = true;
	test::eq(vulkan::open_device(&d, 0), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	// Sanity: an honest driver opens.
	w.init();
	w.ni.devices[0] = PD;
	w.ni.device_api[0] = gen::VK_API_VERSION_1_3;
	w.ni.adapter_count = 1;
	d = { .inst = &w.ni, .log = &w.log };
	test::eq(vulkan::open_device(&d, 0), rhift::STATUS_OK);
	test::@check((void*)d.graphics_queue != null, "queue");
}

// ---------------------------------------------------------------------------------------------------------------
// Swapchain counts, images, indices.

fn void swapchain_world(World* w, NativeSwapchain* s)
{
	w.init();
	*s = { .dev = &w.d, .requested = 2, .format = gen::VK_FORMAT_B8G8R8A8_UNORM, .view_format_count = 1,
		.usage = gen::VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, .alpha = gen::VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR };
	s.view_formats[0] = s.format;
	fk.caps_min = 2;
	fk.img_report1 = 2;
	fk.img_write = 2;
	fk.img_report2 = 2;
}

// G22: vkCreateSwapchainKHR null.
fn void h3j_null_swapchain() @test
{
	World w;
	NativeSwapchain s;
	swapchain_world(&w, &s);
	fk.null_at = 1;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(fk.image_calls, 0u);
	test::eq(w.d.live_children, 0u);
	// Sanity: honest.
	swapchain_world(&w, &s);
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_OK);
	test::eq(s.count, 2u);
}

// E21 + E22: image counts past RHIFT_MAX_SWAPCHAIN_IMAGES (surface minimum, driver's first count: UNSUPPORTED, the
// boundary MAX + 1) or 0 (driver contract: INTERNAL).
fn void h3j_swapchain_image_bounds() @test
{
	World w;
	NativeSwapchain s;
	swapchain_world(&w, &s);
	fk.caps_min = rhift::MAX_SWAPCHAIN_IMAGES + 1;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_UNSUPPORTED);
	test::eq(fk.swapchain_creates, 0u);
	swapchain_world(&w, &s);
	fk.img_report1 = rhift::MAX_SWAPCHAIN_IMAGES + 1;
	fk.img_write = rhift::MAX_SWAPCHAIN_IMAGES;
	fk.img_report2 = rhift::MAX_SWAPCHAIN_IMAGES;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_UNSUPPORTED);
	test::eq(s.count, 0u);
	swapchain_world(&w, &s);
	fk.img_report1 = 0;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.cap.errors, 1u);
	test::eq(fk.image_calls, 1u);
	test::eq(s.count, 0u);
}

// G23 + G24: second count outside the first; a null image.
fn void h3j_swapchain_images_lie() @test
{
	World w;
	NativeSwapchain s;
	// Over-count at the boundary (cap + 1): the slots past the write hold non-null stale handles, and the needle pins
	// the G23 line, so G24 cannot mask a dropped or loosened G23.
	swapchain_world(&w, &s);
	w.cap.needle = "second count past the first";
	for (uint i = 2; i < rhift::MAX_SWAPCHAIN_IMAGES; i++) s.images[i] = (gen::VkImage)(0x700 + (ulong)i);
	fk.img_report2 = 3;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::@check(w.cap.needle_seen, "not refused by G23");
	test::eq(w.cap.errors, 1u);
	test::eq(s.count, 0u);
	// Second count past RHIFT_MAX_SWAPCHAIN_IMAGES (first = MAX).
	swapchain_world(&w, &s);
	w.cap.needle = "second count past the first";
	for (uint i = 0; i < rhift::MAX_SWAPCHAIN_IMAGES; i++) s.images[i] = (gen::VkImage)(0x700 + (ulong)i);
	fk.img_report1 = rhift::MAX_SWAPCHAIN_IMAGES;
	fk.img_write = rhift::MAX_SWAPCHAIN_IMAGES;
	fk.img_report2 = rhift::MAX_SWAPCHAIN_IMAGES + 1;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::@check(w.cap.needle_seen, "not refused by G23");
	test::eq(s.count, 0u);
	swapchain_world(&w, &s);
	fk.img_report2 = 0;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::eq(s.count, 0u);
	swapchain_world(&w, &s);
	fk.img_null_at = 2;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(s.count, 0u);
}

// G24 on resize: the rebuild's 2nd count stays within the 1st but the driver writes fewer handles than it reports.
// The unwritten slot must not keep the destroyed swapchain's image (non-null, so G24 alone would pass it).
fn void h3j_swapchain_resize_stale_image() @test
{
	World w;
	NativeSwapchain s;
	swapchain_world(&w, &s);
	fk.img_report1 = 3;
	fk.img_write = 3;
	fk.img_report2 = 3;
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_OK);
	test::eq(s.count, 3u);
	s.images[2] = (gen::VkImage)0xDEAD;  // the old swapchain's image 2 (destroyed by the rebuild below)
	fk.img_write = 2;  // the rebuild writes 2 handles, reports 3
	w.cap.needle = "null image";
	test::eq(vulkan::build(&s, 64, 64), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::@check(w.cap.needle_seen, "not refused by G24");
	test::eq(s.count, 0u);
}

// E23: acquire index past the image count: INTERNAL, the acquire dropped (semaphore consumed by a submit).
fn void h3j_acquire_index() @test
{
	World w;
	NativeSwapchain s;
	swapchain_world(&w, &s);
	NativeQueue q = { .dev = &w.d, .queue = (gen::VkQueue)(void*)(uptr)0x2000 };
	q.lock.init();
	defer q.lock.destroy();
	s.q = &q;
	s.count = 2;
	s.swapchain = (gen::VkSwapchainKHR)0x44;
	fk.acquire_index = 2;  // == count: the boundary
	uint index = 99;
	bool suboptimal;
	test::eq(vulkan::swapchain_acquire(&s, false, 0, &index, &suboptimal), rhift::STATUS_INTERNAL);
	test::eq(index, 0u);
	test::eq(fk.submits, 1u);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.cap.errors, 1u);
}

// E18 + E19: surface format counts: a sizing lie never sizes the allocation; a second count past it never read.
fn void h3j_surface_formats() @test
{
	World w;
	NativeSwapchain s;
	SwapchainDesc sd = { .size = SwapchainDesc::size, .format = rhift::FORMAT_BGRA8_UNORM,
		.usage = rhift::TEXTURE_USAGE_COLOR_ATTACHMENT, .present_mode = rhift::PRESENT_FIFO };
	swapchain_world(&w, &s);
	fk.fmt_value = gen::VK_FORMAT_B8G8R8A8_UNORM;
	fk.fmt_report1 = 0xFFFF_FFFF;
	fk.fmt_write = 1;
	fk.fmt_report2 = 1;
	test::eq(vulkan::pick_config(&s, &sd), rhift::STATUS_OK);
	test::@check(w.ta.max_size <= (usz)vulkan::MAX_SURFACE_FORMATS * gen::VkSurfaceFormatKHR::size, "size %s", w.ta.max_size);
	// Second count past the allocation, the wanted format planted past it.
	swapchain_world(&w, &s);
	gen::VkSurfaceFormatKHR rec = { .format = gen::VK_FORMAT_B8G8R8A8_UNORM, .colorSpace = gen::VK_COLOR_SPACE_SRGB_NONLINEAR_KHR };
	w.ta.tail = (char*)&rec;
	w.ta.tail_len = gen::VkSurfaceFormatKHR::size;
	w.ta.tail_reps = 2;
	fk.fmt_value = gen::VK_FORMAT_R8_UNORM;
	fk.fmt_report1 = 4;
	fk.fmt_write = 4;
	fk.fmt_report2 = 6;
	test::eq(vulkan::pick_config(&s, &sd), rhift::STATUS_UNSUPPORTED);
}

// E20: present mode count past modes[16].
fn void h3j_present_mode_count() @test
{
	World w;
	NativeSwapchain s;
	swapchain_world(&w, &s);
	fk.mode_report = 100;
	test::eq(vulkan::pick_mode(&s, rhift::PRESENT_MAILBOX), rhift::STATUS_UNSUPPORTED);
	test::eq(s.mode, gen::VK_PRESENT_MODE_FIFO_KHR);
}

// ---------------------------------------------------------------------------------------------------------------
// Limits / values core consumes.

// E24 + E25 + E26: push bytes clamped to 128; alignments power of two in [floor, 2^31]; dynamic count clamped.
fn void h3j_device_caps_values() @test
{
	World w;
	w.init();
	w.d.limits.maxPushConstantsSize = 4096;
	w.d.limits.minUniformBufferOffsetAlignment = 0;
	w.d.limits.optimalBufferCopyRowPitchAlignment = 3;
	w.d.limits.optimalBufferCopyOffsetAlignment = 1ul << 40;
	w.d.limits.minStorageBufferOffsetAlignment = 0;
	w.d.limits.maxDescriptorSetUniformBuffersDynamic = 1000;
	DeviceCaps caps;
	vulkan::device_caps(&w.d, &caps);
	test::eq(caps.max_push_bytes, 128u);
	test::eq(caps.uniform_offset_align, 1u);
	test::eq(caps.copy_row_pitch_align, 4u);
	test::eq(caps.copy_offset_align, 1u << 31);
	test::eq(caps.storage_offset_align, 4u);
	test::eq(caps.max_dynamic_uniform_buffers, rhift::MAX_DYNAMIC_OFFSETS);
	// Every reported alignment is a power of two (core divides / masks by them).
	foreach (a : (uint[4]){ caps.uniform_offset_align, caps.copy_row_pitch_align, caps.copy_offset_align, caps.storage_offset_align })
	{
		test::@check(a && !(a & (a - 1)), "alignment %s", a);
	}
}

// G25: a timeline value past the last serial handed out is never reported as completed.
fn void h3j_completed_past_submitted() @test
{
	World w;
	w.init();
	NativeQueue q = { .dev = &w.d, .submitted = 5 };
	ulong done;
	fk.counter = 100;
	test::eq(vulkan::queue_completed(&q, &done, false), rhift::STATUS_OK);
	test::eq(done, 5ul);
	fk.counter = 3;
	test::eq(vulkan::queue_completed(&q, &done, false), rhift::STATUS_OK);
	test::eq(done, 3ul);
}

// G28: queue_wait's first counter read clamped the same way: a value past the last submitted serial does not
// satisfy a wait on a later serial (backend entry, below core's serial check).
fn void h3j_wait_past_submitted() @test
{
	World w;
	w.init();
	NativeQueue q = { .dev = &w.d, .submitted = 5 };
	fk.counter = 100;
	test::eq(vulkan::queue_wait(&q, 5, 0), rhift::STATUS_OK);
	test::eq(vulkan::queue_wait(&q, 7, 0), rhift::STATUS_TIMEOUT);
}

fn gen::VkResult fk_create_win32_surface(gen::VkInstance i, gen::VkWin32SurfaceCreateInfoKHR* ci, gen::VkAllocationCallbacks* ac,
	gen::VkSurfaceKHR* out)
{
	*out = (gen::VkSurfaceKHR)next_handle();
	return gen::VK_SUCCESS;
}

// G27: vkCreate*SurfaceKHR VK_SUCCESS with a null surface (the loader dereferences it on every surface query).
fn void h3j_null_surface() @test
{
	for (uint at = 1; at <= 2; at++)
	{
		World w;
		w.init();
		w.ni.win32_surface = true;
		w.ni.vki.createWin32SurfaceKHR = &fk_create_win32_surface;
		NativeSwapchain s = { .dev = &w.d };
		NativeWindow win = { .kind = rhift::WINDOW_WIN32_HWND };
		fk.null_at = at;  // 1 = null, 2 = honest
		int status = vulkan::make_surface(&s, &win);
		if (at == 1)
		{
			test::eq(status, rhift::STATUS_INTERNAL);
			test::@check(w.cap.contract, "no driver-contract ERROR");
			test::eq(w.cap.errors, 1u);
			test::@check(!s.own_surface, "null surface owned");
			continue;
		}
		test::eq(status, rhift::STATUS_OK);
		test::@check(s.own_surface && (ulong)s.surface != 0, "honest surface");
	}
}

fn gen::VkResult fk_instance_version(uint* out)
{
	*out = gen::VK_API_VERSION_1_3;
	return gen::VK_SUCCESS;
}

fn gen::VkResult fk_create_instance(gen::VkInstanceCreateInfo* ci, gen::VkAllocationCallbacks* ac, gen::VkInstance* out)
{
	*out = (gen::VkInstance)null;
	return gen::VK_SUCCESS;
}

fn gen::PFN_vkVoidFunction fk_gipa(gen::VkInstance i, char* name) => null;

// G29: vkCreateInstance VK_SUCCESS with a null instance: INTERNAL (driver contract) like every other create, before
// any instance command is resolved against it.
fn void h3j_null_instance() @test
{
	World w;
	w.init();
	w.ni.gipa = &fk_gipa;
	w.ni.vkg.enumerateInstanceVersion = &fk_instance_version;
	w.ni.vkg.createInstance = &fk_create_instance;
	test::eq(vulkan::open_loaded(&w.ni, 0), rhift::STATUS_INTERNAL);
	test::@check(w.cap.contract, "no driver-contract ERROR");
	test::eq(w.cap.errors, 1u);
	test::@check((void*)w.ni.instance == null, "instance");
}

// E27 + E28: out-of-range enums: an unknown VkResult (and the contract code) → INTERNAL; an unknown deviceType →
// lowest-but-CPU rank, UNKNOWN kind.
fn void h3j_unknown_enums() @test
{
	test::eq(vulkan::status_of(-0x7FFF_0000), rhift::STATUS_INTERNAL);
	test::eq(vulkan::status_of(0x7FFF_0000), rhift::STATUS_INTERNAL);
	test::eq(vulkan::status_of(vulkan::NULL_HANDLE_ON_SUCCESS), rhift::STATUS_INTERNAL);
	test::eq(vulkan::rank_of(0x7FFF_FFFF), 2u);
	test::eq(vulkan::type_of(0x7FFF_FFFF), rhift::ADAPTER_TYPE_UNKNOWN);
	test::eq(vulkan::made(gen::VK_SUCCESS, true), gen::VK_SUCCESS);
	test::eq(vulkan::made(gen::VK_SUCCESS, false), vulkan::NULL_HANDLE_ON_SUCCESS);
	test::eq(vulkan::made(gen::VK_ERROR_OUT_OF_HOST_MEMORY, false), gen::VK_ERROR_OUT_OF_HOST_MEMORY);
}
