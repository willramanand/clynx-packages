// Vulkan samplers + bind groups (M1 1.7b P). One VkDescriptorPool per device (FREE_DESCRIPTOR_SET: groups come and
// go one by one), sized from RhiftDeviceDesc (descriptor_capacity sets and per buffer / image type, sampler_capacity
// samplers); destroyed in close_device. A group = one VkDescriptorSet of the layout's set layout for that set number,
// written once (vkUpdateDescriptorSets; static samplers are immutable in the set layout, so not written). Textures are
// read in SHADER_READ_ONLY_OPTIMAL (the SAMPLED barrier state). Bind = vkCmdBindDescriptorSets with the pipeline's
// layout; dynamic offsets go through in ascending binding order, which is the order Vulkan wants.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::backend::vulkan::gen;

struct NativeSampler
{
	NativeDevice* dev;
	gen::VkSampler sampler;
}

struct NativeGroup
{
	NativeDevice* dev;
	gen::VkDescriptorSet set;
	uint view_slots;     // what this group charged (NativeDevice.view_slots / sampler_slots)
	uint sampler_slots;
}

fn int device_bind_open(void* native, uint descriptors, uint samplers)
{
	NativeDevice* d = native;
	if (!d.vkd.createDescriptorPool || !d.vkd.destroyDescriptorPool || !d.vkd.allocateDescriptorSets
		|| !d.vkd.freeDescriptorSets || !d.vkd.updateDescriptorSets || !d.vkd.cmdBindDescriptorSets
		|| !d.vkd.cmdCopyBufferToImage || !d.vkd.cmdCopyBuffer)
	{
		say(d.log, rhift::LOG_ERROR, "vulkan: device lacks descriptor / copy commands");
		return rhift::STATUS_INTERNAL;
	}
	gen::VkDescriptorPoolSize[5] sizes = {
		{ .type = gen::VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, .descriptorCount = descriptors },
		{ .type = gen::VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, .descriptorCount = descriptors },
		{ .type = gen::VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = descriptors },
		{ .type = gen::VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE, .descriptorCount = descriptors },
		{ .type = gen::VK_DESCRIPTOR_TYPE_SAMPLER, .descriptorCount = pool_sampler_count(samplers, descriptors) },
	};
	gen::VkDescriptorPoolCreateInfo ci = {
		.sType = gen::VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO,
		.flags = gen::VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT,
		.maxSets = descriptors,
		.poolSizeCount = 5,
		.pPoolSizes = &sizes,
	};
	gen::VkResult r = d.vkd.createDescriptorPool(d.device, &ci, null, &d.descriptor_pool);
	r = made(r, (ulong)d.descriptor_pool != 0);  // H.3j G17
	if (r != gen::VK_SUCCESS)
	{
		d.descriptor_pool = (gen::VkDescriptorPool)0;
		return quiet_oom(d, "vkCreateDescriptorPool", r);
	}
	d.live_children++;
	d.descriptor_capacity = descriptors;
	d.sampler_capacity = samplers;
	return rhift::STATUS_OK;
}

<*
 H.1 C5: the pool's SAMPLER descriptors. Immutable (static) samplers still take pool SAMPLER descriptors when a set is
 allocated, while D3D12 static samplers live in the root signature and cost no heap slot; so the pool reserves one
 static sampler per set (maxSets = descriptor_capacity) on top of the dynamic `samplers` budget. Sets averaging more
 than one static sampler can still exhaust it (OUT_OF_MEMORY + the "descriptor pool full" WARNING). Saturates.
*>
fn uint pool_sampler_count(uint samplers, uint descriptors) @inline
{
	return samplers > 0xFFFF_FFFF - descriptors ? 0xFFFF_FFFF : samplers + descriptors;
}

<*
 H.2f: `n` more slots fit a budget with `used` taken (overflow-safe; used <= cap holds).
*>
fn bool slots_fit(uint used, uint n, uint cap) @inline => used <= cap && n <= cap - used;

<*
 close_device, before vkDestroyDevice: every group is gone by then (the core frees children first).
*>
fn void descriptor_pool_close(NativeDevice* d)
{
	if (!d.descriptor_pool) return;
	d.vkd.destroyDescriptorPool(d.device, d.descriptor_pool, null);
	d.descriptor_pool = (gen::VkDescriptorPool)0;
	d.live_children--;
}

fn gen::VkFilter filter(uint f) @inline @private => f == rhift::FILTER_LINEAR ? gen::VK_FILTER_LINEAR : gen::VK_FILTER_NEAREST;

fn int sampler_create(void* native_device, SamplerDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeSampler* s = pal::mem_alloc(dev.inst.alloc, NativeSampler::size, NativeSampler::alignment) ?? null;
	if (!s) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(s, 0, NativeSampler::size);
	s.dev = dev;
	gen::VkSamplerCreateInfo si = {
		.sType = gen::VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
		.magFilter = filter(d.mag_filter),
		.minFilter = filter(d.min_filter),
		.mipmapMode = d.mip_filter == rhift::FILTER_LINEAR ? gen::VK_SAMPLER_MIPMAP_MODE_LINEAR
			: gen::VK_SAMPLER_MIPMAP_MODE_NEAREST,
		.addressModeU = address_mode(d.address_u),
		.addressModeV = address_mode(d.address_v),
		.addressModeW = address_mode(d.address_w),
		.maxAnisotropy = 1.0f,
		.compareOp = gen::VK_COMPARE_OP_NEVER,
		.maxLod = gen::VK_LOD_CLAMP_NONE,
		.borderColor = gen::VK_BORDER_COLOR_FLOAT_OPAQUE_BLACK,
	};
	if (!count_fits(dev.samplers, dev.limits.maxSamplerAllocationCount))  // H.1 C19: quiet like a driver OOM
	{
		pal::mem_free(dev.inst.alloc, s);
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	gen::VkResult r = dev.vkd.createSampler(dev.device, &si, null, &s.sampler);
	r = made(r, (ulong)s.sampler != 0);  // H.3j G11
	if (r != gen::VK_SUCCESS)
	{
		pal::mem_free(dev.inst.alloc, s);
		return quiet_oom(dev, "vkCreateSampler", r);
	}
	dev.live_children++;
	dev.samplers++;
	*out = s;
	return rhift::STATUS_OK;
}

fn void sampler_destroy(void* native)
{
	NativeSampler* s = native;
	if (!s) return;
	NativeDevice* dev = s.dev;
	dev.vkd.destroySampler(dev.device, s.sampler, null);
	dev.live_children--;
	dev.samplers--;
	pal::mem_free(dev.inst.alloc, s);
}

fn int group_create(void* native_device, void* layout, LayoutSet* s, BindItem* items, uint* dyn_items, uint dyn_count,
	void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeLayout* l = layout;
	if (!dev.descriptor_pool || s.set >= rhift::MAX_LAYOUT_SETS) return rhift::STATUS_INTERNAL;
	// H.2f (R150): charge the shared budget rule first, so this desc fails at the same count as on D3D12 whatever
	// the driver's pool does past its limits (lavapipe allocates past maxSets).
	uint views = rhift::group_view_slots(s);
	uint samplers = rhift::group_sampler_slots(s);
	if (!slots_fit(dev.view_slots, views, dev.descriptor_capacity))
	{
		say(dev.log, rhift::LOG_WARNING, "vulkan: descriptor pool full (RhiftDeviceDesc.descriptor_capacity)");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	if (!slots_fit(dev.sampler_slots, samplers, dev.sampler_capacity))
	{
		say(dev.log, rhift::LOG_WARNING, "vulkan: descriptor pool full (RhiftDeviceDesc.sampler_capacity)");
		return rhift::STATUS_OUT_OF_MEMORY;
	}
	NativeGroup* g = pal::mem_alloc(dev.inst.alloc, NativeGroup::size, NativeGroup::alignment) ?? null;
	if (!g) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(g, 0, NativeGroup::size);
	g.dev = dev;
	gen::VkDescriptorSetAllocateInfo ai = {
		.sType = gen::VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
		.descriptorPool = dev.descriptor_pool,
		.descriptorSetCount = 1,
		.pSetLayouts = &l.set_layouts[s.set],
	};
	gen::VkResult r = dev.vkd.allocateDescriptorSets(dev.device, &ai, &g.set);
	r = made(r, (ulong)g.set != 0);  // H.3j G26: a null set would be written + bound
	if (r != gen::VK_SUCCESS)
	{
		pal::mem_free(dev.inst.alloc, g);
		if (r == gen::VK_ERROR_OUT_OF_POOL_MEMORY || r == gen::VK_ERROR_FRAGMENTED_POOL)
		{
			say(dev.log, rhift::LOG_WARNING, "vulkan: descriptor pool full (RhiftDeviceDesc capacities)");
			return rhift::STATUS_OUT_OF_MEMORY;
		}
		return quiet_oom(dev, "vkAllocateDescriptorSets", r);
	}
	gen::VkWriteDescriptorSet[rhift::MAX_SET_BINDINGS] writes;
	gen::VkDescriptorBufferInfo[rhift::MAX_SET_BINDINGS] buffers;
	gen::VkDescriptorImageInfo[rhift::MAX_SET_BINDINGS] images;
	uint n;
	for (uint j = 0; j < s.binding_count; j++)
	{
		LayoutBinding* b = &s.bindings[j];
		if (b.kind == rhift::BINDING_KIND_SAMPLER && (b.flags & rhift::BINDING_FLAG_STATIC_SAMPLER)) continue;
		BindItem* it = &items[j];
		gen::VkWriteDescriptorSet* w = &writes[n++];
		*w = { .sType = gen::VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = g.set, .dstBinding = b.binding,
			.dstArrayElement = 0, .descriptorCount = 1, .descriptorType = descriptor_type(b) };
		switch (b.kind)
		{
			case rhift::BINDING_KIND_UNIFORM_BUFFER:
			case rhift::BINDING_KIND_STORAGE_BUFFER:
				NativeBuffer* buf = it.native;
				buffers[j] = { .buffer = buf.buffer, .offset = it.offset, .range = it.range };
				w.pBufferInfo = &buffers[j];
			case rhift::BINDING_KIND_TEXTURE:
				NativeView* v = it.native;
				images[j] = { .imageView = v.view, .imageLayout = gen::VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL };
				w.pImageInfo = &images[j];
			default:
				NativeSampler* sm = it.native;
				images[j] = { .sampler = sm.sampler };
				w.pImageInfo = &images[j];
		}
	}
	if (n) dev.vkd.updateDescriptorSets(dev.device, n, &writes, 0, null);
	g.view_slots = views;
	g.sampler_slots = samplers;
	dev.view_slots += views;
	dev.sampler_slots += samplers;
	*out = g;
	return rhift::STATUS_OK;
}

fn void group_destroy(void* native)
{
	NativeGroup* g = native;
	if (!g) return;
	NativeDevice* dev = g.dev;
	if (dev.descriptor_pool) dev.vkd.freeDescriptorSets(dev.device, dev.descriptor_pool, 1, &g.set);
	dev.view_slots -= g.view_slots;
	dev.sampler_slots -= g.sampler_slots;
	pal::mem_free(dev.inst.alloc, g);
}

fn void cmd_bind_group(void* native, void* pipeline, uint set, uint set_index, void* group, uint* dyn, uint dyn_count)
{
	NativeList* l = native;
	NativePipeline* p = pipeline;
	NativeGroup* g = group;
	l.dev.vkd.cmdBindDescriptorSets(l.cb, gen::VK_PIPELINE_BIND_POINT_GRAPHICS, p.layout, set, 1, &g.set, dyn_count,
		dyn_count ? dyn : null);
}

fn void cmd_copy_buffer_to_texture(void* native, void* buffer, ulong offset, uint row_pitch, void* texture, uint format,
	uint mip, Rect2D* rect)
{
	NativeList* l = native;
	NativeTexture* t = texture;
	NativeBuffer* b = buffer;
	gen::VkBufferImageCopy region = {
		.bufferOffset = offset,
		.bufferRowLength = row_pitch / rhift::texel_bytes(format),
		.bufferImageHeight = 0,
		.imageSubresource = { .aspectMask = gen::VK_IMAGE_ASPECT_COLOR_BIT, .mipLevel = mip, .baseArrayLayer = 0,
			.layerCount = 1 },
		.imageOffset = { .x = (int)rect.x, .y = (int)rect.y, .z = 0 },
		.imageExtent = { .width = rect.width, .height = rect.height, .depth = 1 },
	};
	l.dev.vkd.cmdCopyBufferToImage(l.cb, b.buffer, t.image, gen::VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region);
}

fn void cmd_copy_buffer(void* native, void* src, ulong src_offset, void* dst, ulong dst_offset, ulong size)
{
	NativeList* l = native;
	NativeBuffer* s = src;
	NativeBuffer* d = dst;
	gen::VkBufferCopy region = { .srcOffset = src_offset, .dstOffset = dst_offset, .size = size };
	l.dev.vkd.cmdCopyBuffer(l.cb, s.buffer, d.buffer, 1, &region);
}
