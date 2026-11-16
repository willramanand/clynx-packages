// H.2a: pure D3D12 backend helpers that real adapters cannot drive red (Windows only, as the backend).
module rhift_d3d12_backend_test @feat(WIN32);
import rhift, rhift::backend::d3d12, std::core::test;

// OC6 (R132): an adapter reporting 0 dedicated + 0 shared memory refused every buffer ("larger than the adapter's
// memory"); 0 = unknown, so only that bound is skipped. The other bounds still hold.
fn void buffer_fits_memory_zero() @test
{
	ulong va = 1ul << 40;
	test::eq(d3d12::buffer_fit_why(64, rhift::MEMORY_DEVICE, 0, va).len, 0);
	test::eq(d3d12::buffer_fit_why(1ul << 36, rhift::MEMORY_DEVICE, 0, va).len, 0);
	test::@check(d3d12::buffer_fit_why(1ul << 33, rhift::MEMORY_UPLOAD, 0, va).len > 0, "CPU-visible bound kept");
	test::@check(d3d12::buffer_fit_why(va, rhift::MEMORY_DEVICE, 0, va).len > 0, "VA bound kept");
	// A reported size still bounds.
	test::eq(d3d12::buffer_fit_why(64, rhift::MEMORY_DEVICE, 1ul << 30, va).len, 0);
	test::@check(d3d12::buffer_fit_why((1ul << 30) + 1, rhift::MEMORY_DEVICE, 1ul << 30, va).len > 0, "memory bound");
}
