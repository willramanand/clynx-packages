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
