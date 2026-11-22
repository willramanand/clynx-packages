// H.1 fix C: pure Vulkan backend helpers that real adapters cannot drive red (status map, limit guards, clear
// conversion, feature chain shape). Each test names the finding it covers.
module rhift_vk_backend_test;
import rhift, rhift::backend::vulkan, rhift::backend::vulkan::gen, std::core::test;

// C9: driver result codes the old map sent to INTERNAL.
fn void c9_status_map() @test
{
	test::eq(vulkan::status_of(gen::VK_ERROR_TOO_MANY_OBJECTS), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(vulkan::status_of(gen::VK_ERROR_FRAGMENTATION), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(vulkan::status_of(gen::VK_ERROR_OUT_OF_POOL_MEMORY), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(vulkan::status_of(gen::VK_ERROR_FRAGMENTED_POOL), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(vulkan::status_of(gen::VK_ERROR_SURFACE_LOST_KHR), rhift::STATUS_OUT_OF_DATE);
	test::eq(vulkan::status_of(gen::VK_ERROR_NATIVE_WINDOW_IN_USE_KHR), rhift::STATUS_INVALID_ARG);
	// Unchanged rows.
	test::eq(vulkan::status_of(gen::VK_ERROR_OUT_OF_DEVICE_MEMORY), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(vulkan::status_of(gen::VK_ERROR_DEVICE_LOST), rhift::STATUS_LOST);
	test::eq(vulkan::status_of(gen::VK_ERROR_UNKNOWN), rhift::STATUS_INTERNAL);
}

// H.2d: mutable-format refusal (no real driver lacks VK_KHR_swapchain_mutable_format) + the view-format list it counts.
fn void h2d_mutable_format_refusal() @test
{
	gen::VkFormat[rhift::MAX_VIEW_FORMATS + 1] out;
	gen::VkFormat[rhift::MAX_VIEW_FORMATS] none;
	test::eq(vulkan::view_format_list(gen::VK_FORMAT_B8G8R8A8_UNORM, &none, &out), 1u);
	gen::VkFormat[rhift::MAX_VIEW_FORMATS] same = { gen::VK_FORMAT_B8G8R8A8_UNORM, 0, gen::VK_FORMAT_B8G8R8A8_UNORM, 0 };
	test::eq(vulkan::view_format_list(gen::VK_FORMAT_B8G8R8A8_UNORM, &same, &out), 1u);  // only the image format
	gen::VkFormat[rhift::MAX_VIEW_FORMATS] srgb = { gen::VK_FORMAT_B8G8R8A8_SRGB, gen::VK_FORMAT_B8G8R8A8_SRGB, 0, 0 };
	test::eq(vulkan::view_format_list(gen::VK_FORMAT_B8G8R8A8_UNORM, &srgb, &out), 2u);
	test::eq(out[0], gen::VK_FORMAT_B8G8R8A8_UNORM);
	test::eq(out[1], gen::VK_FORMAT_B8G8R8A8_SRGB);
	test::@check(vulkan::view_formats_refused(2, false), "SRGB view without the extension: refused");
	test::@check(!vulkan::view_formats_refused(2, true), "with the extension: MUTABLE_FORMAT");
	test::@check(!vulkan::view_formats_refused(1, false), "image format only: no extension needed");
}

// C2 / C4: allocation guard (5090: maxMemoryAllocationCount 2^32-1, so the count edge is unit-only).
fn void c2_c4_allocation_fits() @test
{
	ulong max = 1ul << 32;
	ulong heap = 32ul << 30;
	test::@check(vulkan::allocation_fits(4096, max, heap, 0, 4096), "small fits");
	test::@check(vulkan::allocation_fits(max, max, heap, 0, 4096), "size == maxMemoryAllocationSize fits");
	test::@check(!vulkan::allocation_fits(max + 1, max, heap, 0, 4096), "past maxMemoryAllocationSize");
	test::@check(!vulkan::allocation_fits(1ul << 40, (ulong)-1, heap, 0, 4096), "past heap size");
	test::@check(vulkan::allocation_fits(heap, (ulong)-1, heap, 0, 4096), "size == heap fits");
	test::@check(vulkan::allocation_fits(4096, max, heap, 4095, 4096), "last allocation under the count");
	test::@check(!vulkan::allocation_fits(4096, max, heap, 4096, 4096), "count at maxMemoryAllocationCount");
	test::@check(!vulkan::allocation_fits(4096, max, heap, 0, 0), "zero count limit");
}

// C19: sampler count guard (also the C4 count leg).
fn void c19_count_fits() @test
{
	test::@check(vulkan::count_fits(3999, 4000), "4000th sampler fits");
	test::@check(!vulkan::count_fits(4000, 4000), "4001st refused");
	test::@check(!vulkan::count_fits(0, 0), "zero limit");
}

// C5: pool SAMPLER count = dynamic budget + one static sampler per set (the 5090 / lavapipe over-commit pools, so the
// GPU test cannot go red there).
fn void c5_pool_sampler_count() @test
{
	test::eq(vulkan::pool_sampler_count(256, 4096), 4352u);
	test::eq(vulkan::pool_sampler_count(1, 64), 65u);
	test::eq(vulkan::pool_sampler_count(0xFFFF_FFF0, 64), 0xFFFF_FFFFu);
}

// C18: colour attachments count toward maxPerStageResources (5090 / lavapipe limits are huge: unit-only).
fn void c18_stage_fits() @test
{
	test::@check(vulkan::stage_fits(120, 8, 128), "exactly at the limit");
	test::@check(!vulkan::stage_fits(121, 8, 128), "colour attachments push it over");
	test::@check(vulkan::stage_fits(128, 0, 128), "no attachments");
	test::@check(!vulkan::stage_fits(0xFFFF_FFFF, 8, 0xFFFF_FFFF), "no wrap");
}

// C1 + B10: integer clear conversion, one core rule for both backends (trunc toward zero, NaN / negative -> 0,
// saturate at the largest float below 2^32 / 2^31 so D3D12's float clear and Vulkan's uint32 agree); out-of-range is
// unit-only (NVIDIA D3D12 wraps there, so the GPU test stays in range).
fn void c1_clear_uint() @test
{
	test::eq(rhift::clear_uint(1.0f), 1u);
	test::eq(rhift::clear_uint(7.9f), 7u);
	test::eq(rhift::clear_uint(2147483648.0f), 0x8000_0000u);
	test::eq(rhift::clear_uint(4294967040.0f), 0xFFFF_FF00u);
	test::eq(rhift::clear_uint(4294967296.0f), 0xFFFF_FF00u);
	test::eq(rhift::clear_uint(5e9f), 0xFFFF_FF00u);
	test::eq(rhift::clear_uint(-3.0f), 0u);
	test::eq(rhift::clear_uint(0.5f), 0u);
	test::eq(rhift::clear_uint(bitcast(0x7FC0_0000u, float)), 0u);
	test::eq(rhift::clear_int(-7.9f), -7);
	test::eq(rhift::clear_int(3e9f), 0x7FFF_FF80);  // largest float below 2^31 (D3D12 clears through floats)
	test::eq(rhift::clear_int(-3e9f), (int)0x8000_0000u);
	test::eq(rhift::clear_int(bitcast(0x7FC0_0000u, float)), 0);
	float[4] k = { 5e9f, -1.0f, 7.5f, bitcast(0x7FC0_0000u, float) };
	rhift::clear_canon(rhift::FORMAT_R32_UINT, &k);
	test::eq(k[0], 4294967040.0f);
	test::eq(k[1], 0.0f);
	test::eq(k[2], 7.0f);
	test::eq(k[3], 0.0f);
	gen::VkClearColorValue v;
	float[4] c = { 1.0f, 2.0f, 3.0f, 4.0f };
	vulkan::clear_color(rhift::FORMAT_R32_UINT, &c, &v);
	test::eq(v.uint32[0], 1u);
	test::eq(v.uint32[3], 4u);
	vulkan::clear_color(rhift::FORMAT_RGBA8_UNORM, &c, &v);
	test::eq(v.float32[1], 2.0f);
}

// C17: leak errors are those raised on the thread inside vkDestroyDevice (a foreign thread's error is not a leak).
fn void c17_closing_match() @test
{
	test::@check(vulkan::closing_match(42, 42), "destroying thread");
	test::@check(!vulkan::closing_match(42, 7), "other thread");
	test::@check(!vulkan::closing_match(0, 0), "no device closing");
}

// C14: feature structs chained only for the versions that define them (no 1.2 / 1.3 adapter here: unit-only).
fn void c14_chain_features() @test
{
	gen::VkPhysicalDeviceFeatures2 f2;
	gen::VkPhysicalDeviceVulkan11Features f11;
	gen::VkPhysicalDeviceVulkan12Features f12;
	gen::VkPhysicalDeviceVulkan13Features f13;
	vulkan::chain_features(gen::VK_API_VERSION_1_3 | 280, &f2, &f11, &f12, &f13);
	test::@check(f2.pNext == &f11 && f11.pNext == &f12 && f12.pNext == &f13 && f13.pNext == null, "1.3 chain");
	vulkan::chain_features(gen::VK_API_VERSION_1_2 | 7, &f2, &f11, &f12, &f13);
	test::@check(f2.pNext == &f11 && f11.pNext == &f12 && f12.pNext == null, "1.2: no 1.3 struct");
	vulkan::chain_features(gen::VK_API_VERSION_1_1, &f2, &f11, &f12, &f13);
	test::@check(f2.pNext == null, "1.1: no 1.2 structs");
}

// C15: every instance command the backend calls is checked (a loader / ICD lacking one fails cleanly at create).
fn void c15_instance_commands() @test
{
	gen::VkInstanceFns f;
	mem::set(&f, 0xFF, gen::VkInstanceFns::size);
	test::@check(vulkan::core_commands_ok(&f) && vulkan::surface_commands_ok(&f), "all present");
	gen::VkInstanceFns g = f;
	g.getPhysicalDeviceProperties = null;
	test::@check(!vulkan::core_commands_ok(&g), "Properties");
	g = f;
	g.getPhysicalDeviceFeatures = null;
	test::@check(!vulkan::core_commands_ok(&g), "Features");
	g = f;
	g.getPhysicalDeviceFormatProperties = null;
	test::@check(!vulkan::core_commands_ok(&g), "FormatProperties");
	g = f;
	g.enumerateDeviceExtensionProperties = null;
	test::@check(!vulkan::core_commands_ok(&g), "EnumerateDeviceExtensionProperties");
	g = f;
	g.getPhysicalDeviceSurfacePresentModesKHR = null;
	test::@check(!vulkan::surface_commands_ok(&g), "SurfacePresentModes");
}

// C1: the clear conversion keys on the format's texel kind; every known format has one (a new format added without a
// kind fails here instead of silently clearing as float).
fn void c1_format_texel() @test
{
	for (uint f = 1; f <= rhift::FORMAT_LAST; f++) test::@check(rhift::format_texel(f) != 0, "format without a texel kind");
	test::eq(rhift::format_texel(rhift::FORMAT_R32_UINT), rhift::TEXEL_UINT);
	test::eq(rhift::format_texel(rhift::FORMAT_RGBA16_FLOAT), rhift::TEXEL_HALF);
	test::eq(rhift::format_texel(rhift::FORMAT_UNDEFINED), 0u);
	test::eq(rhift::clear_int(-3.9f), -3);
	test::eq(rhift::clear_int(7.9f), 7);
	test::eq(rhift::clear_int(2147483520.0f), 0x7FFF_FF80);
}

// H.2a (H.1 C7 coverage): acquire after a slot queue wait shares one deadline: the two waits together stay about
// timeout, never 2x. Poll + INFINITE pass through; a deadline past ulong::max saturates.
fn void c7_acquire_shared_deadline() @test
{
	ulong ms = 1_000_000;
	test::eq(vulkan::acquire_left(50 * ms, 1000 * ms, 1030 * ms), 20 * ms);  // queue wait took 30 of 50
	test::eq(vulkan::acquire_left(50 * ms, 1000 * ms, 1050 * ms), 0ul);      // spent: acquire polls
	test::eq(vulkan::acquire_left(50 * ms, 1000 * ms, 2000 * ms), 0ul);
	test::eq(vulkan::acquire_left(50 * ms, 1000 * ms, 1000 * ms), 50 * ms);  // queue wait was instant
	test::eq(vulkan::acquire_left(0, 1000 * ms, 1030 * ms), 0ul);
	test::eq(vulkan::acquire_left(rhift::TIMEOUT_INFINITE, 1000 * ms, 9000 * ms), rhift::TIMEOUT_INFINITE);
	ulong start = ulong::max - 10;
	test::eq(vulkan::acquire_left(ulong::max - 1, start, start + 5), 5ul);  // saturated deadline: max - now
}

// H.2f (R139): no-INDEPENDENT_BLEND path (every test adapter reports independentBlend): per-target blend state
// refused, identical states (formats may differ) and single targets accepted; with the feature anything goes.
fn void h2f_blend_fits_without_independent_blend() @test
{
	rhift::GraphicsPipelineDesc d;
	d.color_count = 2;
	d.colors[0] = { .format = rhift::FORMAT_RGBA8_UNORM, .blend = rhift::BLEND_CUSTOM, .src_color = rhift::BLEND_FACTOR_ONE,
		.dst_color = rhift::BLEND_FACTOR_ONE, .src_alpha = rhift::BLEND_FACTOR_ONE, .dst_alpha = rhift::BLEND_FACTOR_ONE };
	d.colors[1] = d.colors[0];
	d.colors[1].format = rhift::FORMAT_RGBA8_SRGB;
	test::@check(vulkan::blend_fits(&d, false), "identical blend, formats differ");
	d.colors[1].color_op = rhift::BLEND_OP_MIN;
	test::@check(!vulkan::blend_fits(&d, false), "color op differs");
	test::@check(vulkan::blend_fits(&d, true), "independentBlend on");
	d.colors[1] = d.colors[0];
	d.colors[1].write_disable = rhift::WRITE_DISABLE_G;
	test::@check(!vulkan::blend_fits(&d, false), "write mask differs");
	d.colors[1] = d.colors[0];
	d.colors[1].blend = rhift::BLEND_NONE;
	test::@check(!vulkan::blend_fits(&d, false), "blend on / off differs");
	d.color_count = 1;
	test::@check(vulkan::blend_fits(&d, false), "one target");
	d.color_count = 0;
	test::@check(vulkan::blend_fits(&d, false), "depth-only / no targets");
}

// H.2f (R150): the bind group budget rule both backends charge, and Vulkan's overflow-safe fit.
fn void h2f_group_budget_rule() @test
{
	rhift::LayoutBinding[5] b;
	b[0].kind = rhift::BINDING_KIND_UNIFORM_BUFFER;
	b[1].kind = rhift::BINDING_KIND_UNIFORM_BUFFER;
	b[1].flags = rhift::BINDING_FLAG_DYNAMIC_OFFSET;
	b[2].kind = rhift::BINDING_KIND_TEXTURE;
	b[3].kind = rhift::BINDING_KIND_SAMPLER;
	b[4].kind = rhift::BINDING_KIND_SAMPLER;
	b[4].flags = rhift::BINDING_FLAG_STATIC_SAMPLER;
	rhift::LayoutSet s = { .binding_count = 5, .bindings = &b };
	test::@check(rhift::group_view_slots(&s) == 2, "view slots");  // UB + texture; dynamic-offset UB is a root descriptor
	test::@check(rhift::group_sampler_slots(&s) == 1, "sampler slots");  // dynamic sampler; static lives in the layout
	s.bindings = &b[1];  // the dynamic-offset UB alone: no view-table binding
	s.binding_count = 1;
	test::@check(rhift::group_view_slots(&s) == 1, "dynamic-only group: the 1-slot minimum");
	test::@check(rhift::group_sampler_slots(&s) == 0, "dynamic-only group: no sampler slot");
	s.bindings = &b[3];
	s.binding_count = 2;  // dynamic + static sampler
	test::@check(rhift::group_view_slots(&s) == 1, "sampler-only group: the 1-slot minimum");
	s.binding_count = 0;
	test::@check(rhift::group_view_slots(&s) == 1, "empty set: the 1-slot minimum");
	test::@check(vulkan::slots_fit(3, 2, 5), "exactly full");
	test::@check(!vulkan::slots_fit(4, 2, 5), "one over");
	test::@check(vulkan::slots_fit(5, 0, 5), "zero slots at full");
	test::@check(!vulkan::slots_fit(1, 0xFFFF_FFFF, 5), "no overflow wrap");
}
