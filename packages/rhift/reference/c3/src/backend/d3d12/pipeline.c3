// D3D12 pipeline layouts + graphics pipelines (M1 1.7 P). A layout = one root signature 1.1, root parameters in a
// fixed order: [push constants] then per set (host order) its dynamic-offset uniform buffers as root CBVs (ascending
// binding number: the ABI's dynamic offset order, rhift::set_dynamic_order, 1.7b), one CBV / SRV / UAV table, one
// sampler table (SetParams records each set's indices for bind groups, bindgroup.c3); static samplers become root-signature static samplers. Register =
// binding, space = set (lane S schema 1); the push block sits at (d3d_register, d3d_space). Every table range is one
// descriptor at OFFSET_APPEND in binding order. A pipeline = one PSO + an AddRef'd root signature (1.8 binds both).
// Callers (rhift/pipeline.c3) hold the instance mutex and pass validated library copies.
module rhift::backend::d3d12 @feat(WIN32);
import rhift, rhift::pal, rhift::core::text, rhift::backend::d3d12::gen;

const uint NO_PARAM = 0xFFFFFFFF;
const uint MAX_ROOT_PARAMS = 64;     // >= 1 + 32 root CBVs + 2 tables x 8 sets under the 64-DWORD budget
const usz ROOT_ERROR_BYTES = 512;    // serializer error text logged (bounded)
const float FLOAT32_MAX = 3.402823466e+38f;

<*
 Root parameter indices of one set (by host index): its first dynamic root CBV (dyn_count in a row, ascending
 binding), its CBV / SRV / UAV table and its sampler table (NO_PARAM = none).
*>
struct SetParams
{
	uint dyn_first;
	uint dyn_count;
	uint table;
	uint samplers;
}

struct NativeLayout
{
	NativeDevice* dev;
	void* root_sig;   // ID3D12RootSignature
	uint push_param;  // root parameter index of the push block, NO_PARAM = none
	uint push_dwords;
	SetParams[rhift::MAX_LAYOUT_SETS] sets;
}

struct NativePipeline
{
	NativeDevice* dev;
	void* pso;        // ID3D12PipelineState
	void* root_sig;   // ID3D12RootSignature (AddRef'd: the layout may die first)
	uint push_param;
	uint push_dwords;
	gen::D3DPrimitiveTopology topology;
	SetParams[rhift::MAX_LAYOUT_SETS] sets;  // the layout's (bind groups, 1.7b)
}

fn gen::D3D12DescriptorRangeType range_type(LayoutBinding* b) @private
{
	switch (b.kind)
	{
		case rhift::BINDING_KIND_UNIFORM_BUFFER: return gen::D3D12_DESCRIPTOR_RANGE_TYPE_CBV;
		case rhift::BINDING_KIND_STORAGE_BUFFER:
			return b.access == rhift::ACCESS_READ_WRITE ? gen::D3D12_DESCRIPTOR_RANGE_TYPE_UAV
				: gen::D3D12_DESCRIPTOR_RANGE_TYPE_SRV;
		case rhift::BINDING_KIND_TEXTURE: return gen::D3D12_DESCRIPTOR_RANGE_TYPE_SRV;
		case rhift::BINDING_KIND_STORAGE_TEXTURE: return gen::D3D12_DESCRIPTOR_RANGE_TYPE_UAV;
		default: return gen::D3D12_DESCRIPTOR_RANGE_TYPE_SAMPLER;
	}
}

<*
 Root parameter visibility from the union of the RHIFT_STAGE_* masks it covers (`all` = some binding had stages 0).
*>
fn gen::D3D12ShaderVisibility visibility(uint stages, bool all) @private
{
	if (all) return gen::D3D12_SHADER_VISIBILITY_ALL;
	if (stages == rhift::STAGE_VERTEX) return gen::D3D12_SHADER_VISIBILITY_VERTEX;
	if (stages == rhift::STAGE_FRAGMENT) return gen::D3D12_SHADER_VISIBILITY_PIXEL;
	return gen::D3D12_SHADER_VISIBILITY_ALL;
}

fn gen::D3D12TextureAddressMode address_mode(uint address) @private
{
	switch (address)
	{
		case rhift::ADDRESS_WRAP: return gen::D3D12_TEXTURE_ADDRESS_MODE_WRAP;
		case rhift::ADDRESS_MIRROR: return gen::D3D12_TEXTURE_ADDRESS_MODE_MIRROR;
		default: return gen::D3D12_TEXTURE_ADDRESS_MODE_CLAMP;
	}
}

<*
 Log the serializer's error blob (bounded) at ERROR, then release it.
*>
fn void log_error_blob(Log* log, void** blob) @private
{
	if (!*blob) return;
	char* p = ((gen::FnID3D10Blob_GetBufferPointer)slot(*blob, gen::ID3D10BLOB_GETBUFFERPOINTER))(*blob);
	usz n = ((gen::FnID3D10Blob_GetBufferSize)slot(*blob, gen::ID3D10BLOB_GETBUFFERSIZE))(*blob);
	if (n > ROOT_ERROR_BYTES) n = ROOT_ERROR_BYTES;
	if (!p) n = 0;  // H.2e: never read a null buffer pointer
	usz len;
	while (len < n && p[len] >= 0x20) len++;  // stop at NUL / newline; text only
	if (p) say(log, rhift::LOG_ERROR, "root signature: ", p[:len]);
	release(blob);
}

fn int layout_create(void* native_device, PipelineLayoutDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeInstance* ni = dev.inst;
	if (!ni.serialize_root)
	{
		say(dev.log, rhift::LOG_WARNING, "D3D12SerializeVersionedRootSignature missing: pipeline layouts UNSUPPORTED");
		return rhift::STATUS_UNSUPPORTED;
	}
	uint total;
	for (uint i = 0; i < d.set_count; i++) total += d.sets[i].binding_count;
	// Ranges + static samplers: at most one per binding.
	usz ranges_bytes = (usz)total * gen::D3D12DescriptorRange1::size;
	usz bytes = ranges_bytes + (usz)total * gen::D3D12StaticSamplerDesc::size + 8;
	char* scratch = pal::mem_alloc(ni.alloc, bytes, 8) ?? null;
	if (!scratch) return rhift::STATUS_OUT_OF_MEMORY;
	defer pal::mem_free(ni.alloc, scratch);
	pal::mem_set(scratch, 0, bytes);
	gen::D3D12DescriptorRange1* ranges = (gen::D3D12DescriptorRange1*)scratch;
	gen::D3D12StaticSamplerDesc* samplers = (gen::D3D12StaticSamplerDesc*)(scratch + ((ranges_bytes + 7) & ~(usz)7));
	gen::D3D12RootParameter1[MAX_ROOT_PARAMS] params;
	uint np;
	uint nr;
	uint ns;
	NativeLayout* l = pal::mem_alloc(ni.alloc, NativeLayout::size, NativeLayout::alignment) ?? null;
	if (!l) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(l, 0, NativeLayout::size);
	l.dev = dev;
	l.push_param = NO_PARAM;
	if (d.push)
	{
		l.push_param = np;
		l.push_dwords = d.push.size / 4;
		params[np++] = {
			.parameterType = gen::D3D12_ROOT_PARAMETER_TYPE_32BIT_CONSTANTS,
			.constants = { .shaderRegister = d.push.d3d_register, .registerSpace = d.push.d3d_space,
				.num32BitValues = d.push.size / 4 },
			.shaderVisibility = gen::D3D12_SHADER_VISIBILITY_ALL,
		};
	}
	for (uint i = 0; i < d.set_count; i++)
	{
		LayoutSet* s = &d.sets[i];
		SetParams* sp = &l.sets[i];
		*sp = { .dyn_first = np, .table = NO_PARAM, .samplers = NO_PARAM };
		uint[rhift::MAX_SET_BINDINGS] order;
		sp.dyn_count = rhift::set_dynamic_order(s, &order);
		for (uint k = 0; k < sp.dyn_count; k++)
		{
			LayoutBinding* b = &s.bindings[order[k]];
			params[np++] = {
				.parameterType = gen::D3D12_ROOT_PARAMETER_TYPE_CBV,
				// H.1 B3: 1.1 defaults root CBVs to DATA_STATIC_WHILE_SET_AT_EXECUTE (a copy into the buffer between
				// draws without a re-bind is undefined + a debug-layer error); Vulkan has no such rule.
				.descriptor = { .shaderRegister = b.binding, .registerSpace = s.set,
					.flags = gen::D3D12_ROOT_DESCRIPTOR_FLAG_DATA_VOLATILE },
				.shaderVisibility = visibility(b.stages, !b.stages),
			};
		}
		// Two passes over the set's bindings: the CBV / SRV / UAV table, then the sampler table.
		for (uint pass = 0; pass < 2; pass++)
		{
			uint first = nr;
			uint union_stages;
			bool any_all;
			for (uint j = 0; j < s.binding_count; j++)
			{
				LayoutBinding* b = &s.bindings[j];
				bool sampler = b.kind == rhift::BINDING_KIND_SAMPLER;
				if (sampler != (pass == 1)) continue;
				if (b.flags & rhift::BINDING_FLAG_DYNAMIC_OFFSET) continue;
				if (b.flags & rhift::BINDING_FLAG_STATIC_SAMPLER)
				{
					gen::D3D12TextureAddressMode m = address_mode(b.address);
					samplers[ns++] = {
						.filter = b.filter == rhift::FILTER_LINEAR ? gen::D3D12_FILTER_MIN_MAG_MIP_LINEAR
							: gen::D3D12_FILTER_MIN_MAG_MIP_POINT,
						.addressU = m, .addressV = m, .addressW = m,
						.maxAnisotropy = 1,
						.comparisonFunc = gen::D3D12_COMPARISON_FUNC_NEVER,
						.borderColor = gen::D3D12_STATIC_BORDER_COLOR_OPAQUE_BLACK,
						.maxLOD = FLOAT32_MAX,
						.shaderRegister = b.binding,
						.registerSpace = s.set,
						.shaderVisibility = visibility(b.stages, !b.stages),
					};
					continue;
				}
				union_stages |= b.stages;
				if (!b.stages) any_all = true;
				ranges[nr++] = {
					.rangeType = range_type(b),
					.numDescriptors = 1,
					.baseShaderRegister = b.binding,
					.registerSpace = s.set,
					.offsetInDescriptorsFromTableStart = gen::D3D12_DESCRIPTOR_RANGE_OFFSET_APPEND,
					// H.1 B3: CBV / SRV data may change between draws (copies, writes); UAV already volatile.
					// Descriptors stay STATIC (bind groups are immutable). Sampler ranges take no data flags.
					.flags = sampler ? 0 : gen::D3D12_DESCRIPTOR_RANGE_FLAG_DATA_VOLATILE,
				};
			}
			if (nr == first) continue;
			if (pass) { sp.samplers = np; } else { sp.table = np; }
			params[np++] = {
				.parameterType = gen::D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE,
				.descriptorTable = { .numDescriptorRanges = nr - first, .pDescriptorRanges = &ranges[first] },
				.shaderVisibility = visibility(union_stages, any_all),
			};
		}
	}
	gen::D3D12VersionedRootSignatureDesc vd = {
		.version = gen::D3D_ROOT_SIGNATURE_VERSION_1_1,
		.desc_1_1 = {
			.numParameters = np,
			.pParameters = np ? &params : null,
			.numStaticSamplers = ns,
			.pStaticSamplers = ns ? samplers : null,
			.flags = gen::D3D12_ROOT_SIGNATURE_FLAG_ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT,
		},
	};
	void* blob;
	void* errors;
	int hr = ni.serialize_root(&vd, &blob, &errors);
	log_error_blob(dev.log, &errors);
	if (hr < 0)
	{
		release(&blob);
		pal::mem_free(ni.alloc, l);
		return fail(dev.log, "D3D12SerializeVersionedRootSignature", hr);
	}
	void* p = ((gen::FnID3D10Blob_GetBufferPointer)slot(blob, gen::ID3D10BLOB_GETBUFFERPOINTER))(blob);
	usz n = ((gen::FnID3D10Blob_GetBufferSize)slot(blob, gen::ID3D10BLOB_GETBUFFERSIZE))(blob);
	hr = ((gen::FnID3D12Device_CreateRootSignature)slot(dev.device, gen::ID3D12DEVICE_CREATEROOTSIGNATURE))(
		dev.device, 0, p, n, &gen::iid_ID3D12RootSignature, &l.root_sig);
	release(&blob);
	if (!dev.info_queue1) drain(dev);
	if (hr < 0)
	{
		l.root_sig = null;
		pal::mem_free(ni.alloc, l);
		return fail(dev.log, "ID3D12Device::CreateRootSignature", hr);
	}
	*out = l;
	return rhift::STATUS_OK;
}

fn void layout_destroy(void* native)
{
	NativeLayout* l = native;
	if (!l) return;
	release(&l.root_sig);
	NativeDevice* dev = l.dev;
	pal::mem_free(dev.inst.alloc, l);
	if (!dev.info_queue1) drain(dev);
}

fn gen::DXGIFormat vertex_dxgi_format(uint format) @private
{
	switch (format)
	{
		case rhift::VERTEX_FORMAT_FLOAT32: return gen::DXGI_FORMAT_R32_FLOAT;
		case rhift::VERTEX_FORMAT_FLOAT32X2: return gen::DXGI_FORMAT_R32G32_FLOAT;
		case rhift::VERTEX_FORMAT_FLOAT32X3: return gen::DXGI_FORMAT_R32G32B32_FLOAT;
		case rhift::VERTEX_FORMAT_FLOAT32X4: return gen::DXGI_FORMAT_R32G32B32A32_FLOAT;
		case rhift::VERTEX_FORMAT_UINT32: return gen::DXGI_FORMAT_R32_UINT;
		case rhift::VERTEX_FORMAT_UINT32X2: return gen::DXGI_FORMAT_R32G32_UINT;
		case rhift::VERTEX_FORMAT_UINT32X3: return gen::DXGI_FORMAT_R32G32B32_UINT;
		case rhift::VERTEX_FORMAT_UINT32X4: return gen::DXGI_FORMAT_R32G32B32A32_UINT;
		case rhift::VERTEX_FORMAT_SINT32: return gen::DXGI_FORMAT_R32_SINT;
		case rhift::VERTEX_FORMAT_SINT32X2: return gen::DXGI_FORMAT_R32G32_SINT;
		case rhift::VERTEX_FORMAT_SINT32X3: return gen::DXGI_FORMAT_R32G32B32_SINT;
		case rhift::VERTEX_FORMAT_SINT32X4: return gen::DXGI_FORMAT_R32G32B32A32_SINT;
		case rhift::VERTEX_FORMAT_UNORM8X4: return gen::DXGI_FORMAT_R8G8B8A8_UNORM;
		default: return gen::DXGI_FORMAT_UNKNOWN;
	}
}

<*
 RHIFT_BLEND_FACTOR_* (core-checked: ZERO .. SRC_ALPHA_SATURATE) -> D3D12_BLEND. Alpha slots never see a *_COLOR
 factor (core INVALID_ARG), so the colour names are right for both slots.
*>
fn gen::D3D12Blend d3d12_factor(uint f) @private
{
	switch (f)
	{
		case rhift::BLEND_FACTOR_ZERO: return gen::D3D12_BLEND_ZERO;
		case rhift::BLEND_FACTOR_ONE: return gen::D3D12_BLEND_ONE;
		case rhift::BLEND_FACTOR_SRC_COLOR: return gen::D3D12_BLEND_SRC_COLOR;
		case rhift::BLEND_FACTOR_ONE_MINUS_SRC_COLOR: return gen::D3D12_BLEND_INV_SRC_COLOR;
		case rhift::BLEND_FACTOR_DST_COLOR: return gen::D3D12_BLEND_DEST_COLOR;
		case rhift::BLEND_FACTOR_ONE_MINUS_DST_COLOR: return gen::D3D12_BLEND_INV_DEST_COLOR;
		case rhift::BLEND_FACTOR_SRC_ALPHA: return gen::D3D12_BLEND_SRC_ALPHA;
		case rhift::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA: return gen::D3D12_BLEND_INV_SRC_ALPHA;
		case rhift::BLEND_FACTOR_DST_ALPHA: return gen::D3D12_BLEND_DEST_ALPHA;
		case rhift::BLEND_FACTOR_ONE_MINUS_DST_ALPHA: return gen::D3D12_BLEND_INV_DEST_ALPHA;
		case rhift::BLEND_FACTOR_SRC_ALPHA_SATURATE: return gen::D3D12_BLEND_SRC_ALPHA_SAT;
		default: return gen::D3D12_BLEND_ONE;
	}
}

fn gen::D3D12BlendOp d3d12_blend_op(uint op) @private
{
	switch (op)
	{
		case rhift::BLEND_OP_SUBTRACT: return gen::D3D12_BLEND_OP_SUBTRACT;
		case rhift::BLEND_OP_REVERSE_SUBTRACT: return gen::D3D12_BLEND_OP_REV_SUBTRACT;
		case rhift::BLEND_OP_MIN: return gen::D3D12_BLEND_OP_MIN;
		case rhift::BLEND_OP_MAX: return gen::D3D12_BLEND_OP_MAX;
		default: return gen::D3D12_BLEND_OP_ADD;
	}
}

<*
 Color-target blend state. Core normalised the target (rhift/pipeline.c3 color_target_check): blend is NONE (off,
 or c null = unused slot) or CUSTOM with valid factors / ops. MIN / MAX ignore factors: ONE / ONE there (the debug
 layer warns on others). Write mask = ~write_disable (same R1 G2 B4 A8 bits). Every field valid even when off.
*>
fn void blend_state(gen::D3D12RenderTargetBlendDesc* rt, ColorTarget* c) @private
{
	*rt = {
		.blendEnable = 0,
		.srcBlend = gen::D3D12_BLEND_ONE,
		.destBlend = gen::D3D12_BLEND_ZERO,
		.blendOp = gen::D3D12_BLEND_OP_ADD,
		.srcBlendAlpha = gen::D3D12_BLEND_ONE,
		.destBlendAlpha = gen::D3D12_BLEND_ZERO,
		.blendOpAlpha = gen::D3D12_BLEND_OP_ADD,
		.logicOp = gen::D3D12_LOGIC_OP_NOOP,
		.renderTargetWriteMask = (char)gen::D3D12_COLOR_WRITE_ENABLE_ALL,
	};
	if (!c) return;
	rt.renderTargetWriteMask = (char)(~c.write_disable & gen::D3D12_COLOR_WRITE_ENABLE_ALL);
	if (c.blend != rhift::BLEND_CUSTOM) return;
	rt.blendEnable = 1;
	rt.blendOp = d3d12_blend_op(c.color_op);
	rt.blendOpAlpha = d3d12_blend_op(c.alpha_op);
	bool color_minmax = c.color_op == rhift::BLEND_OP_MIN || c.color_op == rhift::BLEND_OP_MAX;
	bool alpha_minmax = c.alpha_op == rhift::BLEND_OP_MIN || c.alpha_op == rhift::BLEND_OP_MAX;
	rt.srcBlend = color_minmax ? gen::D3D12_BLEND_ONE : d3d12_factor(c.src_color);
	rt.destBlend = color_minmax ? gen::D3D12_BLEND_ONE : d3d12_factor(c.dst_color);
	rt.srcBlendAlpha = alpha_minmax ? gen::D3D12_BLEND_ONE : d3d12_factor(c.src_alpha);
	rt.destBlendAlpha = alpha_minmax ? gen::D3D12_BLEND_ONE : d3d12_factor(c.dst_alpha);
}

fn int pipeline_create(void* native_device, void* layout, GraphicsPipelineDesc* d, void** out)
{
	*out = null;
	NativeDevice* dev = native_device;
	NativeLayout* l = layout;
	gen::D3D12InputElementDesc[rhift::MAX_VERTEX_ATTRS] elems;
	for (uint i = 0; i < d.attr_count; i++)
	{
		VertexAttr* a = &d.attrs[i];
		bool inst = d.streams[a.stream].per_instance != 0;
		elems[i] = {
			.semanticName = a.semantic,
			.semanticIndex = a.semantic_index,
			.format = vertex_dxgi_format(a.format),
			.inputSlot = a.stream,
			.alignedByteOffset = a.offset,
			.inputSlotClass = inst ? gen::D3D12_INPUT_CLASSIFICATION_PER_INSTANCE_DATA
				: gen::D3D12_INPUT_CLASSIFICATION_PER_VERTEX_DATA,
			.instanceDataStepRate = inst ? 1 : 0,
		};
	}
	gen::D3D12PrimitiveTopologyType type;
	gen::D3DPrimitiveTopology topology;
	switch (d.topology)
	{
		case rhift::TOPOLOGY_TRIANGLE_STRIP:
			type = gen::D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;
			topology = gen::D3D_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP;
		case rhift::TOPOLOGY_LINE_LIST:
			type = gen::D3D12_PRIMITIVE_TOPOLOGY_TYPE_LINE;
			topology = gen::D3D_PRIMITIVE_TOPOLOGY_LINELIST;
		case rhift::TOPOLOGY_LINE_STRIP:
			type = gen::D3D12_PRIMITIVE_TOPOLOGY_TYPE_LINE;
			topology = gen::D3D_PRIMITIVE_TOPOLOGY_LINESTRIP;
		case rhift::TOPOLOGY_POINT_LIST:
			type = gen::D3D12_PRIMITIVE_TOPOLOGY_TYPE_POINT;
			topology = gen::D3D_PRIMITIVE_TOPOLOGY_POINTLIST;
		default:
			type = gen::D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;
			topology = gen::D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST;
	}
	gen::D3D12CullMode cull;
	switch (d.cull_mode)
	{
		case rhift::CULL_FRONT: cull = gen::D3D12_CULL_MODE_FRONT;
		case rhift::CULL_BACK: cull = gen::D3D12_CULL_MODE_BACK;
		default: cull = gen::D3D12_CULL_MODE_NONE;
	}
	gen::D3D12DepthStencilopDesc keep = {
		.stencilFailOp = gen::D3D12_STENCIL_OP_KEEP,
		.stencilDepthFailOp = gen::D3D12_STENCIL_OP_KEEP,
		.stencilPassOp = gen::D3D12_STENCIL_OP_KEEP,
		.stencilFunc = gen::D3D12_COMPARISON_FUNC_ALWAYS,
	};
	gen::D3D12GraphicsPipelineStateDesc pd = {
		.pRootSignature = l.root_sig,
		.vs = { .pShaderBytecode = d.vertex.bytes, .bytecodeLength = (usz)d.vertex.byte_size },
		.ps = { .pShaderBytecode = d.fragment.bytes, .bytecodeLength = (usz)d.fragment.byte_size },
		.blendState = { .independentBlendEnable = 1 },  // per-target blend (FALSE = renderTarget[0] for all)
		.sampleMask = 0xFFFFFFFF,
		.rasterizerState = {
			.fillMode = d.fill_mode == rhift::FILL_WIREFRAME ? gen::D3D12_FILL_MODE_WIREFRAME : gen::D3D12_FILL_MODE_SOLID,
			.cullMode = cull,
			.frontCounterClockwise = d.front_face == rhift::FRONT_FACE_CCW ? 1 : 0,
			.depthClipEnable = 1,
			.conservativeRaster = gen::D3D12_CONSERVATIVE_RASTERIZATION_MODE_OFF,
		},
		.depthStencilState = {
			.depthEnable = 0,
			.depthWriteMask = gen::D3D12_DEPTH_WRITE_MASK_ZERO,
			.depthFunc = gen::D3D12_COMPARISON_FUNC_ALWAYS,
			.stencilEnable = 0,
			.stencilReadMask = (char)gen::D3D12_DEFAULT_STENCIL_READ_MASK,
			.stencilWriteMask = (char)gen::D3D12_DEFAULT_STENCIL_WRITE_MASK,
			.frontFace = keep,
			.backFace = keep,
		},
		.inputLayout = { .pInputElementDescs = d.attr_count ? &elems : null, .numElements = d.attr_count },
		.primitiveTopologyType = type,
		.numRenderTargets = d.color_count,
		.dsvFormat = gen::DXGI_FORMAT_UNKNOWN,
		.sampleDesc = { .count = 1, .quality = 0 },
		.flags = gen::D3D12_PIPELINE_STATE_FLAG_NONE,
	};
	for (uint i = 0; i < rhift::MAX_COLOR_TARGETS; i++)
	{
		blend_state(&pd.blendState.renderTarget[i], i < d.color_count ? &d.colors[i] : null);
		if (i < d.color_count) pd.rtvFormats[i] = dxgi_format(d.colors[i].format);
	}
	NativePipeline* p = pal::mem_alloc(dev.inst.alloc, NativePipeline::size, NativePipeline::alignment) ?? null;
	if (!p) return rhift::STATUS_OUT_OF_MEMORY;
	pal::mem_set(p, 0, NativePipeline::size);
	p.dev = dev;
	p.topology = topology;
	p.push_param = l.push_param;
	p.push_dwords = l.push_dwords;
	p.sets = l.sets;
	int hr = ((gen::FnID3D12Device_CreateGraphicsPipelineState)slot(dev.device,
		gen::ID3D12DEVICE_CREATEGRAPHICSPIPELINESTATE))(dev.device, &pd, &gen::iid_ID3D12PipelineState, &p.pso);
	if (!dev.info_queue1) drain(dev);
	if (hr < 0)
	{
		p.pso = null;
		pal::mem_free(dev.inst.alloc, p);
		// E_INVALIDARG = the runtime / driver refused the bytecode or state the core could not prove (signature
		// mismatch, entry layout): INVALID_ARG, not INTERNAL.
		if (hr == gen::E_INVALIDARG)
		{
			fail(dev.log, "ID3D12Device::CreateGraphicsPipelineState", hr);
			return rhift::STATUS_INVALID_ARG;
		}
		return fail(dev.log, "ID3D12Device::CreateGraphicsPipelineState", hr);
	}
	((gen::FnIUnknown_AddRef)slot(l.root_sig, gen::IUNKNOWN_ADDREF))(l.root_sig);
	p.root_sig = l.root_sig;
	*out = p;
	return rhift::STATUS_OK;
}

fn void pipeline_destroy(void* native)
{
	NativePipeline* p = native;
	if (!p) return;
	release(&p.pso);
	release(&p.root_sig);
	NativeDevice* dev = p.dev;
	pal::mem_free(dev.inst.alloc, p);
	if (!dev.info_queue1) drain(dev);
}
