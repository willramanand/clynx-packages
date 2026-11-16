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
