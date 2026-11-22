// Vulkan pipeline layouts + graphics pipelines (VK-1.7, mirror of D3D12 1.7 P). A layout = one VkDescriptorSetLayout
// per set index 0 .. highest declared set (gaps = empty set layouts: pSetLayouts is indexed by set number) + one
// VkPipelineLayout with the push range [0, size) for every stage. Bindings 1:1 (set = set, binding = binding, lane S
// schema 1); dynamic-offset uniform buffers → UNIFORM_BUFFER_DYNAMIC; static samplers → immutable VkSamplers owned by
// the layout. Device limits (maxBoundDescriptorSets, per-set + per-stage descriptor counts, dynamic UBs) checked
// before any object is made → UNSUPPORTED + one WARNING naming the count. A pipeline = one VkPipeline built for
// dynamic rendering (VkPipelineRenderingCreateInfo color formats), dynamic viewport + scissor; shader modules live
// only for the create call. The core keeps the layout alive while pipelines use it (LayoutObj.refs), so the pipeline
// copies the VkPipelineLayout handle for VK-1.8 binds. Viewport convention: the ABI is D3D (NDC y up); VK-1.8 sets a
// negative-height viewport (y = top + height, height = -height; core since 1.1), which makes the clip → framebuffer
// mapping identical to D3D12, so front_face maps 1:1 (both APIs judge winding in framebuffer space). Every native
// object counts in live_children. Callers (rhift/pipeline.c3) hold the instance mutex and pass validated copies.
module rhift::backend::vulkan;
import rhift, rhift::pal, rhift::core::text, rhift::backend::vulkan::gen;

const uint STAGES = gen::VK_SHADER_STAGE_ALL;  // push range + every binding (graphics + compute share one layout)

struct NativeLayout
{
	NativeDevice* dev;
	gen::VkPipelineLayout layout;
	uint set_layout_count;
	gen::VkDescriptorSetLayout[rhift::MAX_LAYOUT_SETS] set_layouts;
	uint sampler_count;
	gen::VkSampler* samplers;  // immutable samplers (static), sampler_count
	uint push_bytes;
	uint stage_resources;  // H.1 C18: non-sampler descriptors (all visible to the fragment stage)
}

struct NativePipeline
{
	NativeDevice* dev;
	gen::VkPipeline pipeline;
	gen::VkPipelineLayout layout;  // the layout's (kept alive by the core reference)
	uint push_bytes;
	uint push_stages;
}

<*
 A binding's `stages` (RHIFT_STAGE_* mask, 0 = all) -> VkShaderStageFlags.
*>
fn uint stage_flags(uint stages) @private
{
	if (!stages) return STAGES;
	uint f;
	if (stages & rhift::STAGE_VERTEX) f |= (uint)gen::VK_SHADER_STAGE_VERTEX_BIT;
	if (stages & rhift::STAGE_FRAGMENT) f |= (uint)gen::VK_SHADER_STAGE_FRAGMENT_BIT;
	if (stages & rhift::STAGE_COMPUTE) f |= (uint)gen::VK_SHADER_STAGE_COMPUTE_BIT;
	return f;
}

fn gen::VkDescriptorType descriptor_type(LayoutBinding* b) @private
{
	switch (b.kind)
	{
		case rhift::BINDING_KIND_UNIFORM_BUFFER:
			return b.flags & rhift::BINDING_FLAG_DYNAMIC_OFFSET ? gen::VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC
				: gen::VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER;
		case rhift::BINDING_KIND_STORAGE_BUFFER: return gen::VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
		case rhift::BINDING_KIND_TEXTURE: return gen::VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE;
		case rhift::BINDING_KIND_STORAGE_TEXTURE: return gen::VK_DESCRIPTOR_TYPE_STORAGE_IMAGE;
		default: return gen::VK_DESCRIPTOR_TYPE_SAMPLER;
	}
}

fn gen::VkSamplerAddressMode address_mode(uint address) @private
{
	switch (address)
	{
		case rhift::ADDRESS_WRAP: return gen::VK_SAMPLER_ADDRESS_MODE_REPEAT;
		case rhift::ADDRESS_MIRROR: return gen::VK_SAMPLER_ADDRESS_MODE_MIRRORED_REPEAT;
		default: return gen::VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
	}
}

<*
 `need` > `limit` → WARNING "pipeline layout needs <need> <what> (device limit <limit>): UNSUPPORTED", true.
*>
fn bool over_limit(NativeDevice* dev, uint need, uint limit, char[] what) @private
{
	if (need <= limit) return false;
	TextBuf t;
	t.put("rhift vulkan: pipeline layout needs ");
	t.put_uint(need);
	t.put(" ");
	t.put(what);
	t.put(" (device limit ");
	t.put_uint(limit);
	t.put("): UNSUPPORTED");
	dev.log.line(rhift::LOG_WARNING, t.view());
	return true;
}

<*
 Device limits for the whole layout (every binding visible to every stage, so per-stage limits see the totals).
*>
fn bool layout_fits(NativeDevice* dev, PipelineLayoutDesc* d, uint set_layouts, uint* stage_resources) @private
{
	uint samplers;
	uint uniform;
	uint dynamic;
	uint storage;
	uint sampled;
	uint images;
	for (uint i = 0; i < d.set_count; i++)
	{
		LayoutSet* s = &d.sets[i];
		for (uint j = 0; j < s.binding_count; j++)
		{
			LayoutBinding* b = &s.bindings[j];
			switch (b.kind)
			{
				case rhift::BINDING_KIND_UNIFORM_BUFFER:
					uniform++;
					if (b.flags & rhift::BINDING_FLAG_DYNAMIC_OFFSET) dynamic++;
				case rhift::BINDING_KIND_STORAGE_BUFFER: storage++;
				case rhift::BINDING_KIND_TEXTURE: sampled++;
				case rhift::BINDING_KIND_STORAGE_TEXTURE: images++;
				default: samplers++;
			}
		}
	}
	gen::VkPhysicalDeviceLimits* l = &dev.limits;
	uint uniform_limit = l.maxDescriptorSetUniformBuffers < l.maxPerStageDescriptorUniformBuffers
		? l.maxDescriptorSetUniformBuffers : l.maxPerStageDescriptorUniformBuffers;
	uint storage_limit = l.maxDescriptorSetStorageBuffers < l.maxPerStageDescriptorStorageBuffers
		? l.maxDescriptorSetStorageBuffers : l.maxPerStageDescriptorStorageBuffers;
	uint sampled_limit = l.maxDescriptorSetSampledImages < l.maxPerStageDescriptorSampledImages
		? l.maxDescriptorSetSampledImages : l.maxPerStageDescriptorSampledImages;
	uint image_limit = l.maxDescriptorSetStorageImages < l.maxPerStageDescriptorStorageImages
		? l.maxDescriptorSetStorageImages : l.maxPerStageDescriptorStorageImages;
	uint sampler_limit = l.maxDescriptorSetSamplers < l.maxPerStageDescriptorSamplers
		? l.maxDescriptorSetSamplers : l.maxPerStageDescriptorSamplers;
	if (over_limit(dev, set_layouts, l.maxBoundDescriptorSets, "descriptor sets")) return false;
	if (over_limit(dev, dynamic, l.maxDescriptorSetUniformBuffersDynamic, "dynamic uniform buffers")) return false;
	if (over_limit(dev, uniform, uniform_limit, "uniform buffers")) return false;
	if (over_limit(dev, storage, storage_limit, "storage buffers")) return false;
	if (over_limit(dev, sampled, sampled_limit, "sampled images")) return false;
	if (over_limit(dev, images, image_limit, "storage images")) return false;
	if (over_limit(dev, samplers, sampler_limit, "samplers")) return false;
	*stage_resources = uniform + storage + sampled + images;
	if (!stage_fits(*stage_resources, 0, l.maxPerStageResources))
	{
		over_limit(dev, *stage_resources, l.maxPerStageResources, "per-stage resources");
		return false;
	}
	return true;
}

<*
 H.1 C18: maxPerStageResources counts the fragment stage's non-sampler descriptors plus its colour attachments.
*>
fn bool stage_fits(uint descriptors, uint colors, uint limit) @inline => (ulong)descriptors + colors <= limit;

fn int layout_create(void* native_device, PipelineLayoutDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	uint set_layouts;
	uint total;
	uint statics;
	for (uint i = 0; i < d.set_count; i++)
	{
		LayoutSet* s = &d.sets[i];
		if (s.set + 1 > set_layouts) set_layouts = s.set + 1;
		total += s.binding_count;
		for (uint j = 0; j < s.binding_count; j++)
		{
			if (s.bindings[j].flags & rhift::BINDING_FLAG_STATIC_SAMPLER) statics++;
		}
	}
	uint stage_resources;
	if (!layout_fits(dev, d, set_layouts, &stage_resources)) return rhift::STATUS_UNSUPPORTED;
	NativeLayout* l = pal::mem_alloc(dev.inst.alloc, NativeLayout::size, NativeLayout::alignment) ?? null;
	if (!l) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(l, 0, NativeLayout::size);
	l.dev = dev;
	l.push_bytes = d.push ? d.push.size : 0;
	l.stage_resources = stage_resources;
	int status = build_layout(dev, l, d, set_layouts, total, statics);
	if (status)
	{
		layout_destroy(l);
		return status;
	}
	*out = l;
	return rhift::STATUS_OK;
}

fn int build_layout(NativeDevice* dev, NativeLayout* l, PipelineLayoutDesc* d, uint set_layouts, uint total,
	uint statics) @private
{
	// Scratch: one VkDescriptorSetLayoutBinding per binding of the largest set (reused per set).
	uint widest = 1;
	for (uint i = 0; i < d.set_count; i++) if (d.sets[i].binding_count > widest) widest = d.sets[i].binding_count;
	usz bytes = (usz)widest * gen::VkDescriptorSetLayoutBinding::size;
	gen::VkDescriptorSetLayoutBinding* scratch = pal::mem_alloc(dev.inst.alloc, bytes, 8) ?? null;
	if (!scratch) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(dev.inst.alloc, scratch);
	if (statics)
	{
		l.samplers = pal::mem_alloc(dev.inst.alloc, (usz)statics * gen::VkSampler::size, 8) ?? null;
		if (!l.samplers) return rhift::STATUS_OUT_OF_MEMORY;
		pal::mem_set(l.samplers, 0, (usz)statics * gen::VkSampler::size);
	}
	for (uint index = 0; index < set_layouts; index++)
	{
		LayoutSet* s = null;
		for (uint i = 0; i < d.set_count; i++) if (d.sets[i].set == index) s = &d.sets[i];
		uint n = s ? s.binding_count : 0;
		for (uint j = 0; j < n; j++)
		{
			LayoutBinding* b = &s.bindings[j];
			scratch[j] = { .binding = b.binding, .descriptorType = descriptor_type(b), .descriptorCount = 1,
				.stageFlags = stage_flags(b.stages) };
			if (!(b.flags & rhift::BINDING_FLAG_STATIC_SAMPLER)) continue;
			gen::VkFilter f = b.filter == rhift::FILTER_LINEAR ? gen::VK_FILTER_LINEAR : gen::VK_FILTER_NEAREST;
			gen::VkSamplerAddressMode m = address_mode(b.address);
			gen::VkSamplerCreateInfo si = {
				.sType = gen::VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
				.magFilter = f,
				.minFilter = f,
				.mipmapMode = b.filter == rhift::FILTER_LINEAR ? gen::VK_SAMPLER_MIPMAP_MODE_LINEAR
					: gen::VK_SAMPLER_MIPMAP_MODE_NEAREST,
				.addressModeU = m, .addressModeV = m, .addressModeW = m,
				.maxAnisotropy = 1.0f,
				.compareOp = gen::VK_COMPARE_OP_NEVER,
				.maxLod = gen::VK_LOD_CLAMP_NONE,
				.borderColor = gen::VK_BORDER_COLOR_FLOAT_OPAQUE_BLACK,
			};
			gen::VkSampler* slot = &l.samplers[l.sampler_count];
			if (!count_fits(dev.samplers, dev.limits.maxSamplerAllocationCount)) return rhift::STATUS_OUT_OF_MEMORY;  // H.1 C19
			gen::VkResult r = dev.vkd.createSampler(dev.device, &si, null, slot);
			r = made(r, (ulong)*slot != 0);  // H.3j G12
			if (r != gen::VK_SUCCESS)
			{
				*slot = (gen::VkSampler)0;
				return quiet_oom(dev, "vkCreateSampler", r);
			}
			l.sampler_count++;
			dev.live_children++;
			dev.samplers++;
			scratch[j].pImmutableSamplers = slot;
		}
		gen::VkDescriptorSetLayoutCreateInfo info = {
			.sType = gen::VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
			.bindingCount = n,
			.pBindings = n ? scratch : null,
		};
		gen::VkResult r = dev.vkd.createDescriptorSetLayout(dev.device, &info, null, &l.set_layouts[index]);
		r = made(r, (ulong)l.set_layouts[index] != 0);  // H.3j G13
		if (r != gen::VK_SUCCESS)
		{
			l.set_layouts[index] = (gen::VkDescriptorSetLayout)0;
			return quiet_oom(dev, "vkCreateDescriptorSetLayout", r);
		}
		l.set_layout_count++;
		dev.live_children++;
	}
	gen::VkPushConstantRange range = { .stageFlags = STAGES, .offset = 0, .size = l.push_bytes };
	gen::VkPipelineLayoutCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.setLayoutCount = set_layouts,
		.pSetLayouts = set_layouts ? &l.set_layouts : null,
		.pushConstantRangeCount = l.push_bytes ? 1 : 0,
		.pPushConstantRanges = l.push_bytes ? &range : null,
	};
	gen::VkResult r = dev.vkd.createPipelineLayout(dev.device, &info, null, &l.layout);
	r = made(r, (ulong)l.layout != 0);  // H.3j G14
	if (r != gen::VK_SUCCESS)
	{
		l.layout = (gen::VkPipelineLayout)0;
		return quiet_oom(dev, "vkCreatePipelineLayout", r);
	}
	dev.live_children++;
	return rhift::STATUS_OK;
}

<*
 Tolerates a half-built layout (failed create unwinds through here).
*>
fn void layout_destroy(void* native)
{
	NativeLayout* l = native;
	if (!l) return;
	NativeDevice* dev = l.dev;
	if (l.layout)
	{
		dev.vkd.destroyPipelineLayout(dev.device, l.layout, null);
		dev.live_children--;
	}
	for (uint i = 0; i < l.set_layout_count; i++)
	{
		dev.vkd.destroyDescriptorSetLayout(dev.device, l.set_layouts[i], null);
		dev.live_children--;
	}
	for (uint i = 0; i < l.sampler_count; i++)
	{
		dev.vkd.destroySampler(dev.device, l.samplers[i], null);
		dev.live_children--;
		dev.samplers--;
	}
	if (l.samplers) pal::mem_free(dev.inst.alloc, l.samplers);
	pal::mem_free(dev.inst.alloc, l);
}

fn gen::VkFormat vertex_vk_format(uint format) @private
{
	switch (format)
	{
		case rhift::VERTEX_FORMAT_FLOAT32: return gen::VK_FORMAT_R32_SFLOAT;
		case rhift::VERTEX_FORMAT_FLOAT32X2: return gen::VK_FORMAT_R32G32_SFLOAT;
		case rhift::VERTEX_FORMAT_FLOAT32X3: return gen::VK_FORMAT_R32G32B32_SFLOAT;
		case rhift::VERTEX_FORMAT_FLOAT32X4: return gen::VK_FORMAT_R32G32B32A32_SFLOAT;
		case rhift::VERTEX_FORMAT_UINT32: return gen::VK_FORMAT_R32_UINT;
		case rhift::VERTEX_FORMAT_UINT32X2: return gen::VK_FORMAT_R32G32_UINT;
		case rhift::VERTEX_FORMAT_UINT32X3: return gen::VK_FORMAT_R32G32B32_UINT;
		case rhift::VERTEX_FORMAT_UINT32X4: return gen::VK_FORMAT_R32G32B32A32_UINT;
		case rhift::VERTEX_FORMAT_SINT32: return gen::VK_FORMAT_R32_SINT;
		case rhift::VERTEX_FORMAT_SINT32X2: return gen::VK_FORMAT_R32G32_SINT;
		case rhift::VERTEX_FORMAT_SINT32X3: return gen::VK_FORMAT_R32G32B32_SINT;
		case rhift::VERTEX_FORMAT_SINT32X4: return gen::VK_FORMAT_R32G32B32A32_SINT;
		case rhift::VERTEX_FORMAT_UNORM8X4: return gen::VK_FORMAT_R8G8B8A8_UNORM;
		default: return gen::VK_FORMAT_UNDEFINED;
	}
}

<*
 RHIFT_BLEND_FACTOR_* (core-checked: ZERO .. SRC_ALPHA_SATURATE) -> VkBlendFactor.
*>
fn gen::VkBlendFactor vk_factor(uint f) @private
{
	switch (f)
	{
		case rhift::BLEND_FACTOR_ZERO: return gen::VK_BLEND_FACTOR_ZERO;
		case rhift::BLEND_FACTOR_ONE: return gen::VK_BLEND_FACTOR_ONE;
		case rhift::BLEND_FACTOR_SRC_COLOR: return gen::VK_BLEND_FACTOR_SRC_COLOR;
		case rhift::BLEND_FACTOR_ONE_MINUS_SRC_COLOR: return gen::VK_BLEND_FACTOR_ONE_MINUS_SRC_COLOR;
		case rhift::BLEND_FACTOR_DST_COLOR: return gen::VK_BLEND_FACTOR_DST_COLOR;
		case rhift::BLEND_FACTOR_ONE_MINUS_DST_COLOR: return gen::VK_BLEND_FACTOR_ONE_MINUS_DST_COLOR;
		case rhift::BLEND_FACTOR_SRC_ALPHA: return gen::VK_BLEND_FACTOR_SRC_ALPHA;
		case rhift::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA: return gen::VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
		case rhift::BLEND_FACTOR_DST_ALPHA: return gen::VK_BLEND_FACTOR_DST_ALPHA;
		case rhift::BLEND_FACTOR_ONE_MINUS_DST_ALPHA: return gen::VK_BLEND_FACTOR_ONE_MINUS_DST_ALPHA;
		case rhift::BLEND_FACTOR_SRC_ALPHA_SATURATE: return gen::VK_BLEND_FACTOR_SRC_ALPHA_SATURATE;
		default: return gen::VK_BLEND_FACTOR_ONE;
	}
}

fn gen::VkBlendOp vk_blend_op(uint op) @private
{
	switch (op)
	{
		case rhift::BLEND_OP_SUBTRACT: return gen::VK_BLEND_OP_SUBTRACT;
		case rhift::BLEND_OP_REVERSE_SUBTRACT: return gen::VK_BLEND_OP_REVERSE_SUBTRACT;
		case rhift::BLEND_OP_MIN: return gen::VK_BLEND_OP_MIN;
		case rhift::BLEND_OP_MAX: return gen::VK_BLEND_OP_MAX;
		default: return gen::VK_BLEND_OP_ADD;
	}
}

<*
 Core normalised the target (rhift/pipeline.c3 color_target_check): blend NONE (off) or CUSTOM with valid factors /
 ops. MIN / MAX: factors ONE / ONE (ignored; same as the D3D12 backend). Write mask = ~write_disable (R1 G2 B4 A8).
*>
fn void blend_state(gen::VkPipelineColorBlendAttachmentState* a, ColorTarget* c) @private
{
	bool on = c.blend == rhift::BLEND_CUSTOM;
	bool color_minmax = c.color_op == rhift::BLEND_OP_MIN || c.color_op == rhift::BLEND_OP_MAX;
	bool alpha_minmax = c.alpha_op == rhift::BLEND_OP_MIN || c.alpha_op == rhift::BLEND_OP_MAX;
	*a = {
		.blendEnable = on ? 1 : 0,
		.srcColorBlendFactor = on && !color_minmax ? vk_factor(c.src_color) : gen::VK_BLEND_FACTOR_ONE,
		.dstColorBlendFactor = on ? (color_minmax ? gen::VK_BLEND_FACTOR_ONE : vk_factor(c.dst_color))
			: gen::VK_BLEND_FACTOR_ZERO,
		.colorBlendOp = on ? vk_blend_op(c.color_op) : gen::VK_BLEND_OP_ADD,
		.srcAlphaBlendFactor = on && !alpha_minmax ? vk_factor(c.src_alpha) : gen::VK_BLEND_FACTOR_ONE,
		.dstAlphaBlendFactor = on ? (alpha_minmax ? gen::VK_BLEND_FACTOR_ONE : vk_factor(c.dst_alpha))
			: gen::VK_BLEND_FACTOR_ZERO,
		.alphaBlendOp = on ? vk_blend_op(c.alpha_op) : gen::VK_BLEND_OP_ADD,
		.colorWriteMask = ~c.write_disable & (gen::VK_COLOR_COMPONENT_R_BIT | gen::VK_COLOR_COMPONENT_G_BIT
			| gen::VK_COLOR_COMPONENT_B_BIT | gen::VK_COLOR_COMPONENT_A_BIT),
	};
}

fn gen::VkPrimitiveTopology vk_topology(uint topology) @private
{
	switch (topology)
	{
		case rhift::TOPOLOGY_TRIANGLE_STRIP: return gen::VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP;
		case rhift::TOPOLOGY_LINE_LIST: return gen::VK_PRIMITIVE_TOPOLOGY_LINE_LIST;
		case rhift::TOPOLOGY_LINE_STRIP: return gen::VK_PRIMITIVE_TOPOLOGY_LINE_STRIP;
		case rhift::TOPOLOGY_POINT_LIST: return gen::VK_PRIMITIVE_TOPOLOGY_POINT_LIST;
		default: return gen::VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
	}
}

fn int shader_module(NativeDevice* dev, ShaderBlob* blob, gen::VkShaderModule* out) @private
{
	gen::VkShaderModuleCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
		.codeSize = (usz)blob.byte_size,
		.pCode = (uint*)blob.bytes,
	};
	gen::VkResult r = dev.vkd.createShaderModule(dev.device, &info, null, out);
	r = made(r, (ulong)*out != 0);  // H.3j G15
	if (r == gen::VK_SUCCESS)
	{
		dev.live_children++;
		return rhift::STATUS_OK;
	}
	*out = (gen::VkShaderModule)0;
	return quiet_oom(dev, "vkCreateShaderModule", r);
}

fn void module_destroy(NativeDevice* dev, gen::VkShaderModule* m) @private
{
	if (!*m) return;
	dev.vkd.destroyShaderModule(dev.device, *m, null);
	dev.live_children--;
	*m = (gen::VkShaderModule)0;
}

<*
 H.2f (R139): independentBlend off -> every attachment state identical (blend, factors, ops, write mask; format may
 differ). Pure: the unit test drives the caps-off path no test adapter has (WARP / lavapipe / the 5090 all report it).
*>
fn bool blend_fits(GraphicsPipelineDesc* d, bool independent_blend)
{
	if (independent_blend) return true;
	for (uint i = 1; i < d.color_count; i++)
	{
		ColorTarget* a = &d.colors[i];
		ColorTarget* b = &d.colors[0];
		if (a.blend != b.blend || a.src_color != b.src_color || a.dst_color != b.dst_color || a.color_op != b.color_op
			|| a.src_alpha != b.src_alpha || a.dst_alpha != b.dst_alpha || a.alpha_op != b.alpha_op
			|| a.write_disable != b.write_disable) return false;
	}
	return true;
}

<*
 Optional device features a desc needs (enabled at device open when present): missing → WARNING + UNSUPPORTED.
*>
fn bool features_ok(NativeDevice* dev, GraphicsPipelineDesc* d) @private
{
	if (d.fill_mode == rhift::FILL_WIREFRAME && !dev.fill_mode_non_solid)
	{
		say(dev.log, rhift::LOG_WARNING, "wireframe fill needs fillModeNonSolid (not supported): UNSUPPORTED");
		return false;
	}
	if (d.topology == rhift::TOPOLOGY_POINT_LIST && !dev.maintenance5)
	{
		say(dev.log, rhift::LOG_WARNING, "point lists need VK_KHR_maintenance5 (shaders write no PointSize): UNSUPPORTED");
		return false;
	}
	if (!blend_fits(d, dev.independent_blend))
	{
		say(dev.log, rhift::LOG_WARNING, "per-target blend needs independentBlend (not supported): UNSUPPORTED");
		return false;
	}
	return true;
}

fn int pipeline_create(void* native_device, void* layout, GraphicsPipelineDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeLayout* l = layout;
	if (!features_ok(dev, d)) return rhift::STATUS_UNSUPPORTED;
	if (!stage_fits(l.stage_resources, d.color_count, dev.limits.maxPerStageResources))  // H.1 C18
	{
		over_limit(dev, l.stage_resources + d.color_count, dev.limits.maxPerStageResources,
			"per-stage resources with colour attachments");
		return rhift::STATUS_UNSUPPORTED;
	}
	gen::VkVertexInputBindingDescription[rhift::MAX_VERTEX_STREAMS] streams;
	gen::VkVertexInputAttributeDescription[rhift::MAX_VERTEX_ATTRS] attrs;
	for (uint i = 0; i < d.stream_count; i++)
	{
		streams[i] = { .binding = i, .stride = d.streams[i].stride,
			.inputRate = d.streams[i].per_instance ? gen::VK_VERTEX_INPUT_RATE_INSTANCE : gen::VK_VERTEX_INPUT_RATE_VERTEX };
	}
	for (uint i = 0; i < d.attr_count; i++)
	{
		VertexAttr* a = &d.attrs[i];
		attrs[i] = { .location = a.location, .binding = a.stream, .format = vertex_vk_format(a.format), .offset = a.offset };
	}
	gen::VkShaderModule[2] modules;
	defer
	{
		module_destroy(dev, &modules[0]);
		module_destroy(dev, &modules[1]);
	}
	bool has_fragment = d.fragment.byte_size != 0;
	int status = shader_module(dev, &d.vertex, &modules[0]);
	if (!status && has_fragment) status = shader_module(dev, &d.fragment, &modules[1]);
	if (status) return status;
	gen::VkPipelineShaderStageCreateInfo[2] stages = {
		{ .sType = gen::VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = gen::VK_SHADER_STAGE_VERTEX_BIT,
			.module_ = modules[0], .pName = d.vertex.entry },
		{ .sType = gen::VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = gen::VK_SHADER_STAGE_FRAGMENT_BIT,
			.module_ = modules[1], .pName = d.fragment.entry },
	};
	gen::VkPipelineVertexInputStateCreateInfo vertex_input = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		.vertexBindingDescriptionCount = d.stream_count,
		.pVertexBindingDescriptions = d.stream_count ? &streams : null,
		.vertexAttributeDescriptionCount = d.attr_count,
		.pVertexAttributeDescriptions = d.attr_count ? &attrs : null,
	};
	gen::VkPipelineInputAssemblyStateCreateInfo assembly = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.topology = vk_topology(d.topology),
	};
	gen::VkPipelineViewportStateCreateInfo viewport = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.viewportCount = 1,
		.scissorCount = 1,
	};
	uint cull;
	switch (d.cull_mode)
	{
		case rhift::CULL_FRONT: cull = gen::VK_CULL_MODE_FRONT_BIT;
		case rhift::CULL_BACK: cull = gen::VK_CULL_MODE_BACK_BIT;
		default: cull = gen::VK_CULL_MODE_NONE;
	}
	gen::VkPipelineRasterizationStateCreateInfo raster = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.depthClampEnable = 0,  // = D3D12 DepthClipEnable TRUE
		.polygonMode = d.fill_mode == rhift::FILL_WIREFRAME ? gen::VK_POLYGON_MODE_LINE : gen::VK_POLYGON_MODE_FILL,
		.cullMode = cull,
		.frontFace = d.front_face == rhift::FRONT_FACE_CW ? gen::VK_FRONT_FACE_CLOCKWISE
			: gen::VK_FRONT_FACE_COUNTER_CLOCKWISE,
		.lineWidth = 1.0f,
	};
	gen::VkPipelineMultisampleStateCreateInfo multisample = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.rasterizationSamples = gen::VK_SAMPLE_COUNT_1_BIT,
		.minSampleShading = 1.0f,
	};
	gen::VkStencilOpState keep = {
		.failOp = gen::VK_STENCIL_OP_KEEP,
		.passOp = gen::VK_STENCIL_OP_KEEP,
		.depthFailOp = gen::VK_STENCIL_OP_KEEP,
		.compareOp = gen::VK_COMPARE_OP_ALWAYS,
	};
	gen::VkPipelineDepthStencilStateCreateInfo depth = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
		.depthCompareOp = gen::VK_COMPARE_OP_ALWAYS,
		.front = keep,
		.back = keep,
		.maxDepthBounds = 1.0f,
	};
	gen::VkPipelineColorBlendAttachmentState[rhift::MAX_COLOR_TARGETS] blends;
	gen::VkFormat[rhift::MAX_COLOR_TARGETS] formats;
	for (uint i = 0; i < d.color_count; i++)
	{
		blend_state(&blends[i], &d.colors[i]);
		formats[i] = vk_format(d.colors[i].format);
	}
	gen::VkPipelineColorBlendStateCreateInfo blend = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.logicOp = gen::VK_LOGIC_OP_NO_OP,
		.attachmentCount = d.color_count,
		.pAttachments = d.color_count ? &blends : null,
	};
	gen::VkDynamicState[2] dynamic_states = { gen::VK_DYNAMIC_STATE_VIEWPORT, gen::VK_DYNAMIC_STATE_SCISSOR };
	gen::VkPipelineDynamicStateCreateInfo dynamic = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		.dynamicStateCount = 2,
		.pDynamicStates = &dynamic_states,
	};
	gen::VkPipelineRenderingCreateInfo rendering = {
		.sType = gen::VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
		.colorAttachmentCount = d.color_count,
		.pColorAttachmentFormats = d.color_count ? &formats : null,
		.depthAttachmentFormat = gen::VK_FORMAT_UNDEFINED,
		.stencilAttachmentFormat = gen::VK_FORMAT_UNDEFINED,
	};
	gen::VkGraphicsPipelineCreateInfo info = {
		.sType = gen::VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
		.pNext = &rendering,
		.stageCount = has_fragment ? 2 : 1,
		.pStages = &stages,
		.pVertexInputState = &vertex_input,
		.pInputAssemblyState = &assembly,
		.pViewportState = &viewport,
		.pRasterizationState = &raster,
		.pMultisampleState = &multisample,
		.pDepthStencilState = &depth,
		.pColorBlendState = &blend,
		.pDynamicState = &dynamic,
		.layout = l.layout,
		.basePipelineIndex = -1,
	};
	NativePipeline* p = pal::mem_alloc(dev.inst.alloc, NativePipeline::size, NativePipeline::alignment) ?? null;
	if (!p) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(p, 0, NativePipeline::size);
	p.dev = dev;
	p.layout = l.layout;
	p.push_bytes = l.push_bytes;
	p.push_stages = STAGES;
	gen::VkResult r = dev.vkd.createGraphicsPipelines(dev.device, (gen::VkPipelineCache)0, 1, &info, null, &p.pipeline);
	r = made(r, (ulong)p.pipeline != 0);  // H.3j G16
	if (r != gen::VK_SUCCESS)
	{
		// Core Vulkan returns only OOM here (no driver-side refusal code, unlike D3D12 E_INVALIDARG: a bad interface
		// is a validation-layer error, not a VkResult); anything else → ERROR + INTERNAL.
		pal::mem_free(dev.inst.alloc, p);
		return quiet_oom(dev, "vkCreateGraphicsPipelines", r);
	}
	dev.live_children++;
	*out = p;
	return rhift::STATUS_OK;
}

fn void pipeline_destroy(void* native)
{
	NativePipeline* p = native;
	if (!p) return;
	NativeDevice* dev = p.dev;
	if (p.pipeline)
	{
		dev.vkd.destroyPipeline(dev.device, p.pipeline, null);
		dev.live_children--;
	}
	pal::mem_free(dev.inst.alloc, p);
}
