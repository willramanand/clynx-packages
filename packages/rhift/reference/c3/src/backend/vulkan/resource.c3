// Vulkan buffers, 2D textures, texture views (VK-1.5a, mirror of D3D12 1.4 P / 1.5 P). Buffer / image = one
// VkBuffer / VkImage + its own VkDeviceMemory (memory.c3); UPLOAD / READBACK buffers stay mapped for their life.
// Images: 2D, OPTIMAL tiling, EXCLUSIVE, initial layout UNDEFINED, created typed (no MUTABLE_FORMAT: the core refuses
// cast views in P). A view = one VkImageView (COLOR aspect) serving both SAMPLED and COLOR_ATTACHMENT roles. Every
// native object counts in live_children. Callers (rhift/resource.c3) hold the instance mutex.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::backend::vulkan::gen;

struct NativeBuffer
{
	NativeDevice* dev;
	gen::VkBuffer buffer;
	gen::VkDeviceMemory memory;
}

struct NativeTexture
{
	NativeDevice* dev;
	gen::VkImage image;
	gen::VkDeviceMemory memory;
	bool swapchain;  // a swapchain's VkImage (swapchain.c3): borrowed, never destroyed or counted here
}

struct NativeView
{
	NativeDevice* dev;
	gen::VkImageView view;
	uint format;  // the view's RHIFT_FORMAT_* (H.1 C1: integer targets clear through .uint32)
}

fn gen::VkFormat vk_format(uint format) @private
{
	switch (format)
	{
		case rhift::FORMAT_RGBA8_UNORM: return gen::VK_FORMAT_R8G8B8A8_UNORM;
		case rhift::FORMAT_RGBA8_SRGB: return gen::VK_FORMAT_R8G8B8A8_SRGB;
		case rhift::FORMAT_BGRA8_UNORM: return gen::VK_FORMAT_B8G8R8A8_UNORM;
		case rhift::FORMAT_BGRA8_SRGB: return gen::VK_FORMAT_B8G8R8A8_SRGB;
		case rhift::FORMAT_R8_UNORM: return gen::VK_FORMAT_R8_UNORM;
		case rhift::FORMAT_RG8_UNORM: return gen::VK_FORMAT_R8G8_UNORM;
		case rhift::FORMAT_RGBA16_FLOAT: return gen::VK_FORMAT_R16G16B16A16_SFLOAT;
		case rhift::FORMAT_R32_FLOAT: return gen::VK_FORMAT_R32_SFLOAT;
		case rhift::FORMAT_R32_UINT: return gen::VK_FORMAT_R32_UINT;
		case rhift::FORMAT_RGBA32_FLOAT: return gen::VK_FORMAT_R32G32B32A32_SFLOAT;
		default: return gen::VK_FORMAT_UNDEFINED;
	}
}

fn uint buffer_usage(uint usage) @private
{
	uint u;
	if (usage & rhift::BUFFER_USAGE_VERTEX) u |= gen::VK_BUFFER_USAGE_VERTEX_BUFFER_BIT;
	if (usage & rhift::BUFFER_USAGE_INDEX) u |= gen::VK_BUFFER_USAGE_INDEX_BUFFER_BIT;
	if (usage & rhift::BUFFER_USAGE_UNIFORM) u |= gen::VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT;
	if (usage & rhift::BUFFER_USAGE_STORAGE) u |= gen::VK_BUFFER_USAGE_STORAGE_BUFFER_BIT;
	if (usage & rhift::BUFFER_USAGE_INDIRECT) u |= gen::VK_BUFFER_USAGE_INDIRECT_BUFFER_BIT;
	if (usage & rhift::BUFFER_USAGE_COPY_SRC) u |= gen::VK_BUFFER_USAGE_TRANSFER_SRC_BIT;
	if (usage & rhift::BUFFER_USAGE_COPY_DST) u |= gen::VK_BUFFER_USAGE_TRANSFER_DST_BIT;
	return u;
}

fn int buffer_create(void* native_device, BufferDesc* d, void** out, void** mapped)
{
	*out = null;
	*mapped = null;
	NativeDevice* dev = native_device;
	NativeBuffer* b = pal::mem_alloc(dev.inst.alloc, NativeBuffer::size, NativeBuffer::alignment) ?? null;
	if (!b) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(b, 0, NativeBuffer::size);
	b.dev = dev;
	if (d.byte_size > dev.max_buffer_size)  // H.1 C2: VUID-VkBufferCreateInfo-size-06409; quiet like a driver OOM
	{
		pal::mem_free(dev.inst.alloc, b);
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	gen::VkBufferCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
		.size = d.byte_size,
		.usage = buffer_usage(d.usage),
		.sharingMode = gen::VK_SHARING_MODE_EXCLUSIVE,
	};
	int status = rhift::STATUS_OK;
	gen::VkResult r = dev.vkd.createBuffer(dev.device, &info, null, &b.buffer);
	r = made(r, (ulong)b.buffer != 0);  // H.3j G05
	if (r != gen::VK_SUCCESS)
	{
		b.buffer = (gen::VkBuffer)0;
		status = quiet_oom(dev, "vkCreateBuffer", r);
	}
	else
	{
		dev.live_children++;
		gen::VkMemoryRequirements req;
		dev.vkd.getBufferMemoryRequirements(dev.device, b.buffer, &req);
		status = memory_alloc(dev, d.memory, &req, d.byte_size, "buffer", &b.memory);
	}
	if (!status)
	{
		r = dev.vkd.bindBufferMemory(dev.device, b.buffer, b.memory, 0);
		if (r != gen::VK_SUCCESS) status = quiet_oom(dev, "vkBindBufferMemory", r);
	}
	if (!status && d.memory != rhift::MEMORY_DEVICE) status = map_persistent(dev, b.memory, mapped);
	if (status)
	{
		*mapped = null;
		buffer_destroy(b);
		return status;
	}
	*out = b;
	return rhift::STATUS_OK;
}

fn void buffer_destroy(void* native)
{
	NativeBuffer* b = native;
	if (!b) return;
	NativeDevice* dev = b.dev;
	if (b.buffer)
	{
		dev.vkd.destroyBuffer(dev.device, b.buffer, null);
		dev.live_children--;
	}
	memory_free(dev, &b.memory);
	pal::mem_free(dev.inst.alloc, b);
}

fn uint image_usage(uint usage) @private
{
	uint u;
	if (usage & rhift::TEXTURE_USAGE_SAMPLED) u |= gen::VK_IMAGE_USAGE_SAMPLED_BIT;
	if (usage & rhift::TEXTURE_USAGE_COLOR_ATTACHMENT) u |= gen::VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
	if (usage & rhift::TEXTURE_USAGE_COPY_SRC) u |= gen::VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
	if (usage & rhift::TEXTURE_USAGE_COPY_DST) u |= gen::VK_IMAGE_USAGE_TRANSFER_DST_BIT;
	return u;
}

<*
 Optimal-tiling features `usage` needs; missing → UNSUPPORTED (the ABI formats are all mandatory for these uses in
 Vulkan 1.3, so this only trips on a non-conformant driver).
*>
fn bool format_supports(NativeDevice* dev, gen::VkFormat f, uint usage) @private
{
	uint want;
	if (usage & rhift::TEXTURE_USAGE_SAMPLED) want |= gen::VK_FORMAT_FEATURE_SAMPLED_IMAGE_BIT;
	if (usage & rhift::TEXTURE_USAGE_COLOR_ATTACHMENT) want |= gen::VK_FORMAT_FEATURE_COLOR_ATTACHMENT_BIT;
	if (usage & rhift::TEXTURE_USAGE_COPY_SRC) want |= gen::VK_FORMAT_FEATURE_TRANSFER_SRC_BIT;
	if (usage & rhift::TEXTURE_USAGE_COPY_DST) want |= gen::VK_FORMAT_FEATURE_TRANSFER_DST_BIT;
	gen::VkFormatProperties props;
	dev.inst.vki.getPhysicalDeviceFormatProperties(dev.physical, f, &props);
	return (props.optimalTilingFeatures & want) == want;
}

fn int texture_create(void* native_device, TextureDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	gen::VkFormat f = vk_format(d.format);
	if (!format_supports(dev, f, d.usage)) return rhift::STATUS_UNSUPPORTED;
	// H0-6: a listed view format other than `format` (core checked: same texel class) → MUTABLE_FORMAT + the list
	// (own format first, duplicates dropped); every member must support the usage, as a view in it may serve it.
	gen::VkFormat[1 + rhift::MAX_VIEW_FORMATS] list;
	uint list_count = 1;
	list[0] = f;
	foreach (vf : d.view_formats)
	{
		if (!vf) continue;
		gen::VkFormat v = vk_format(vf);
		bool seen = false;
		for (uint i = 0; i < list_count; i++) if (list[i] == v) seen = true;
		if (seen) continue;
		if (!format_supports(dev, v, d.usage)) return rhift::STATUS_UNSUPPORTED;
		list[list_count++] = v;
	}
	gen::VkImageFormatListCreateInfo format_list = {
		.sType = gen::VK_STRUCTURE_TYPE_IMAGE_FORMAT_LIST_CREATE_INFO,
		.viewFormatCount = list_count,
		.pViewFormats = &list,
	};
	NativeTexture* t = pal::mem_alloc(dev.inst.alloc, NativeTexture::size, NativeTexture::alignment) ?? null;
	if (!t) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(t, 0, NativeTexture::size);
	t.dev = dev;
	gen::VkImageCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO,
		.pNext = list_count > 1 ? &format_list : null,
		.flags = list_count > 1 ? gen::VK_IMAGE_CREATE_MUTABLE_FORMAT_BIT : 0,
		.imageType = gen::VK_IMAGE_TYPE_2D,
		.format = f,
		.extent = { .width = d.width, .height = d.height, .depth = 1 },
		.mipLevels = d.mip_count,
		.arrayLayers = 1,
		.samples = gen::VK_SAMPLE_COUNT_1_BIT,
		.tiling = gen::VK_IMAGE_TILING_OPTIMAL,
		.usage = image_usage(d.usage),
		.sharingMode = gen::VK_SHARING_MODE_EXCLUSIVE,
		.initialLayout = gen::VK_IMAGE_LAYOUT_UNDEFINED,
	};
	int status = rhift::STATUS_OK;
	gen::VkResult r = dev.vkd.createImage(dev.device, &info, null, &t.image);
	r = made(r, (ulong)t.image != 0);  // H.3j G09
	if (r != gen::VK_SUCCESS)
	{
		t.image = (gen::VkImage)0;
		status = quiet_oom(dev, "vkCreateImage", r);
	}
	else
	{
		dev.live_children++;
		gen::VkMemoryRequirements req;
		dev.vkd.getImageMemoryRequirements(dev.device, t.image, &req);
		status = memory_alloc(dev, rhift::MEMORY_DEVICE, &req, 1, "texture", &t.memory);
	}
	if (!status)
	{
		r = dev.vkd.bindImageMemory(dev.device, t.image, t.memory, 0);
		if (r != gen::VK_SUCCESS) status = quiet_oom(dev, "vkBindImageMemory", r);
	}
	if (status)
	{
		texture_destroy(t);
		return status;
	}
	*out = t;
	return rhift::STATUS_OK;
}

fn void texture_destroy(void* native)
{
	NativeTexture* t = native;
	if (!t) return;
	NativeDevice* dev = t.dev;
	if (t.image && !t.swapchain)
	{
		dev.vkd.destroyImage(dev.device, t.image, null);
		dev.live_children--;
	}
	memory_free(dev, &t.memory);
	pal::mem_free(dev.inst.alloc, t);
}

<*
 One VkImageView over mips [mip_base, mip_base + mip_count), layer 0, identity swizzle. `usage` unused: a Vulkan view
 serves sampling and attachment alike (its image's usage decides).
*>
fn int view_create(void* native_device, void* texture, uint usage, uint format, uint mip_base, uint mip_count,
	void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeTexture* t = texture;
	NativeView* v = pal::mem_alloc(dev.inst.alloc, NativeView::size, NativeView::alignment) ?? null;
	if (!v) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(v, 0, NativeView::size);
	v.dev = dev;
	v.format = format;
	gen::VkImageViewCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
		.image = t.image,
		.viewType = gen::VK_IMAGE_VIEW_TYPE_2D,
		.format = vk_format(format),
		.components = {
			gen::VK_COMPONENT_SWIZZLE_IDENTITY, gen::VK_COMPONENT_SWIZZLE_IDENTITY,
			gen::VK_COMPONENT_SWIZZLE_IDENTITY, gen::VK_COMPONENT_SWIZZLE_IDENTITY },
		.subresourceRange = {
			.aspectMask = gen::VK_IMAGE_ASPECT_COLOR_BIT,
			.baseMipLevel = mip_base,
			.levelCount = mip_count,
			.baseArrayLayer = 0,
			.layerCount = 1,
		},
	};
	gen::VkResult r = dev.vkd.createImageView(dev.device, &info, null, &v.view);
	r = made(r, (ulong)v.view != 0);  // H.3j G10
	if (r != gen::VK_SUCCESS)
	{
		v.view = (gen::VkImageView)0;
		int status = quiet_oom(dev, "vkCreateImageView", r);
		view_destroy(v);
		return status;
	}
	dev.live_children++;
	*out = v;
	return rhift::STATUS_OK;
}

fn void view_destroy(void* native)
{
	NativeView* v = native;
	if (!v) return;
	NativeDevice* dev = v.dev;
	if (v.view)
	{
		dev.vkd.destroyImageView(dev.device, v.view, null);
		dev.live_children--;
	}
	pal::mem_free(dev.inst.alloc, v);
}
