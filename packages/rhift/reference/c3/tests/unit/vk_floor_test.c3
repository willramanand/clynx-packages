// 2.4h B7: the Vulkan T0 floor (t0_floor) over hand-built facts. No real adapter sits below the floor (5090 and
// lavapipe both pass), so each missing piece is driven here: a T0 device passes with an empty `missing` and family 0;
// each piece removed alone fails and is named; a graphics-only family (the dropped fallback) fails.
module rhift_vk_floor_test;
import rhift, rhift::core::text, rhift::backend::vulkan, rhift::backend::vulkan::gen, std::core::test;

fn T0Facts t0_device()
{
	T0Facts f = {
		.api = gen::VK_API_VERSION_1_3,
		.dynamic_rendering = true, .synchronization2 = true, .timeline_semaphore = true,
		.shader_draw_parameters = true, .full_draw_index_uint32 = true,
		.max_image_2d = 16384, .max_color_attachments = 8,
		.max_viewport_dimensions = { 16384, 16384 }, .viewport_bounds = { -32768.0f, 32767.0f },
		.max_uniform_range = 65536, .max_framebuffer = { 16384, 16384 },
		.family_count = 2,
	};
	f.family_flags[0] = gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT | gen::VK_QUEUE_TRANSFER_BIT;
	f.family_queues[0] = 1;
	f.family_flags[1] = gen::VK_QUEUE_TRANSFER_BIT;
	f.family_queues[1] = 2;
	return f;
}

fn bool has(TextBuf* t, char[] s)
{
	char[] v = t.view();
	if (s.len > v.len) return false;
	for (usz i = 0; i + s.len <= v.len; i++)
	{
		if (v[i:s.len] == s) return true;
	}
	return false;
}

// Floor fails with exactly the named piece.
macro void below(T0Facts f, char[] name)
{
	TextBuf t;
	vulkan::t0_floor(&f, &t);
	test::@check(t.len > 0, "%s: floor passed", name);
	test::@check(has(&t, name), "%s: missing text lacks it: %s", name, (String)t.view());
}

fn void t0_floor_met() @test
{
	T0Facts f = t0_device();
	TextBuf t;
	test::eq(vulkan::t0_floor(&f, &t), 0u);
	test::eq(t.len, 0u);
	// Above the floor everywhere (5090 / lavapipe shape): still met; family = first graphics + compute.
	f.api = gen::VK_API_VERSION_1_3 | 280;
	f.max_viewport_dimensions = { 32768, 32768 };
	f.viewport_bounds = { -65536.0f, 65536.0f };
	f.family_flags[0] = gen::VK_QUEUE_TRANSFER_BIT;
	f.family_flags[1] = gen::VK_QUEUE_GRAPHICS_BIT | gen::VK_QUEUE_COMPUTE_BIT;
	TextBuf u;
	test::eq(vulkan::t0_floor(&f, &u), 1u);
	test::eq(u.len, 0u);
}

fn void t0_floor_each_piece() @test
{
	T0Facts f;
	f = t0_device(); f.api = (1u << 22) | (2u << 12); below(f, "< 1.3");
	f = t0_device(); f.dynamic_rendering = false; below(f, "dynamicRendering");
	f = t0_device(); f.synchronization2 = false; below(f, "synchronization2");
	f = t0_device(); f.timeline_semaphore = false; below(f, "timelineSemaphore");
	f = t0_device(); f.shader_draw_parameters = false; below(f, "shaderDrawParameters");
	f = t0_device(); f.full_draw_index_uint32 = false; below(f, "fullDrawIndexUint32");
	f = t0_device(); f.max_image_2d = 8192; below(f, "maxImageDimension2D 8192");
	f = t0_device(); f.max_color_attachments = 4; below(f, "maxColorAttachments 4");
	f = t0_device(); f.max_viewport_dimensions = { 16384, 8192 }; below(f, "maxViewportDimensions 8192");
	f = t0_device(); f.viewport_bounds = { -8192.0f, 8191.0f }; below(f, "viewportBoundsRange [-8192, 8191]");
	f = t0_device(); f.viewport_bounds = { -32768.0f, 32766.0f }; below(f, "viewportBoundsRange");
	f = t0_device(); f.viewport_bounds = { -32767.0f, 32767.0f }; below(f, "viewportBoundsRange");
	f = t0_device(); f.viewport_bounds = { bitcast(0x7FC0_0000u, float), 32767.0f }; below(f, "viewportBoundsRange");
	// H.1 C6.
	f = t0_device(); f.max_uniform_range = 65535; below(f, "maxUniformBufferRange 65535");
	f = t0_device(); f.max_framebuffer = { 8192, 16384 }; below(f, "maxFramebufferWidth/Height 8192");
	f = t0_device(); f.max_framebuffer = { 16384, 4096 }; below(f, "maxFramebufferWidth/Height 4096");
}

fn void t0_floor_queue_family() @test
{
	// Graphics-only family: was the fallback, now below the floor (compute dispatch records on GRAPHICS lists).
	T0Facts f = t0_device();
	f.family_flags[0] = gen::VK_QUEUE_GRAPHICS_BIT;
	TextBuf t;
	test::eq(vulkan::t0_floor(&f, &t), vulkan::NO_FAMILY);
	test::@check(has(&t, "graphics+compute queue family"), "%s", (String)t.view());
	// Graphics + compute with 0 queues does not count; none at all neither.
	f = t0_device();
	f.family_queues[0] = 0;
	TextBuf u;
	test::eq(vulkan::t0_floor(&f, &u), vulkan::NO_FAMILY);
	f = t0_device();
	f.family_count = 0;
	TextBuf w;
	test::eq(vulkan::t0_floor(&f, &w), vulkan::NO_FAMILY);
}
