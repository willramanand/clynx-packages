// H.2a: pure D3D12 backend helpers that real adapters cannot drive red (Windows only, as the backend).
module rhift_d3d12_backend_test @feat(WIN32);
import rhift, rhift::pal, rhift::core::handle, rhift::backend::d3d12, std::core::test, std::thread;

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

struct HolderArgs
{
	d3d12::NativeQueue* q;
	uint locked;   // atomic: q.lock is held
	uint release;  // atomic: main is done waiting
}

// A "presenter": holds the queue lock the way swapchain_present does across IDXGISwapChain::Present (up to 3 s).
fn int lock_holder(void* p)
{
	HolderArgs* a = p;
	a.q.lock.lock();
	pal::atomic_store(&a.locked, 1, pal::Ordering.SEQ_CST);
	pal::Event nap;
	(void)nap.init(false);
	ulong t0 = pal::time_now_ns();
	while (!pal::atomic_load(&a.release, pal::Ordering.SEQ_CST) && pal::time_now_ns() - t0 < 3_000_000_000)
	{
		(void)nap.wait(1_000_000);
	}
	nap.destroy();
	a.q.lock.unlock();
	return 0;
}

<*
 H.2a (H.1 B5 coverage): queue_wait(50 ms) on a held serial while another thread holds the queue lock (a present in
 flight) returns TIMEOUT on time: the wait-event pool has its own lock, so the waiter never queues behind the
 present. WARP; skipped (passes) when no software adapter is listed.
*>
fn void b5_wait_not_behind_present() @test
{
	ApiV1* t;
	test::eq(rhift::get_api(rhift::API_VERSION_1, &t), rhift::STATUS_OK);
	InstanceDesc id = { .size = InstanceDesc::size, .backend = rhift::BACKEND_D3D12, .flags = rhift::INSTANCE_FLAG_TEST_HOOKS };
	Instance* inst;
	if (t.instance_create(&id, &inst) != rhift::STATUS_OK) return;  // no D3D12 runtime
	uint n;
	test::eq(t.adapter_count(inst, &n), rhift::STATUS_OK);
	uint warp = uint::max;
	for (uint i = 0; i < n; i++)
	{
		AdapterInfo info = { .size = AdapterInfo::size };
		if (t.adapter_info(inst, i, &info) == rhift::STATUS_OK && info.type == rhift::ADAPTER_TYPE_SOFTWARE) warp = i;
	}
	if (warp == uint::max)
	{
		test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
		return;
	}
	DeviceDesc dd = { .size = DeviceDesc::size, .adapter_index = warp };
	Device dev;
	test::eq(t.device_create(inst, &dd, &dev), rhift::STATUS_OK);
	Queue q;
	test::eq(t.device_queue(inst, dev, rhift::QUEUE_GRAPHICS, 0, &q), rhift::STATUS_OK);
	SubmitDesc hold = { .size = SubmitDesc::size, .flags = rhift::SUBMIT_FLAG_TEST_HOLD };
	ulong held;
	test::eq(t.queue_submit(inst, q, &hold, &held), rhift::STATUS_OK);
	HolderArgs args = { .q = (d3d12::NativeQueue*)(uptr)inst.table.slots[handle::index_of(q.v)].data };
	Thread th;
	th.create(&lock_holder, &args)!!;
	while (!pal::atomic_load(&args.locked, pal::Ordering.SEQ_CST)) {}
	ulong t0 = pal::time_now_ns();
	int status = t.queue_wait(inst, dev, q, held, 50_000_000);
	ulong ms = (pal::time_now_ns() - t0) / 1_000_000;
	pal::atomic_store(&args.release, 1, pal::Ordering.SEQ_CST);
	th.join()!!;
	test::eq(status, rhift::STATUS_TIMEOUT);
	test::@check(ms >= 40 && ms < 1000, "queue_wait(50 ms) took %d ms behind a held queue lock", ms);
	test::eq(t.device_destroy(inst, dev), rhift::STATUS_OK);  // releases the hold
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}
