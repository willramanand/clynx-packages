// Unit tests: c3c `test` runner WITH the stdlib, compiling the same no-stdlib src/** (mixing works in c3c 0.8.5:
// Rhift's own `String` / panic hook coexist with std's). Runtime no-stdlib behaviour is proven by tests/nostd/.
// The gate runs these in safe and --safe=no -O3: every ABI status path below must hold with checks compiled out.
module rhift_test;
import rhift, rhift::pal, rhift::core::text, rhift::core::handle, std::core::test, std::thread;

fn ApiV1* api()
{
	ApiV1* t;
	test::eq(rhift::get_api(rhift::API_VERSION_1, &t), rhift::STATUS_OK);
	return t;
}

fn Instance* new_instance(uint max_objects = 0)
{
	InstanceDesc d = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .max_objects = max_objects };
	Instance* inst;
	test::eq(api().instance_create(&d, &inst), rhift::STATUS_OK);
	return inst;
}

fn Device new_device(Instance* inst)
{
	DeviceDesc d = { .size = DeviceDesc::size };
	Device dev;
	test::eq(api().device_create(inst, &d, &dev), rhift::STATUS_OK);
	return dev;
}

fn void get_api_versions() @test
{
	ApiV1* t = (ApiV1*)(uptr)1;
	foreach (v : (uint[]){ 0, 2, 0xFFFF_FFFF })
	{
		t = (ApiV1*)(uptr)1;
		test::eq(rhift::get_api(v, &t), rhift::STATUS_UNSUPPORTED);
		test::eq(t, null);
	}
	test::eq(rhift::get_api(1, null), rhift::STATUS_INVALID_ARG);
	t = api();
	test::eq(t.size, (uint)ApiV1::size);
	test::eq(t.version == 1, true);
	char* name;
	test::eq(t.status_name(rhift::STATUS_WRONG_THREAD, &name), rhift::STATUS_OK);
	test::eq((String)name[:12], "WRONG_THREAD");
	test::eq(t.status_name(rhift::STATUS_COUNT, &name), rhift::STATUS_INVALID_ARG);
}

// Synthetic desc where min < known: the "older host sends a smaller struct" path v1 structs cannot reach yet.
struct GrownDesc
{
	uint size;
	uint a;
	ulong b;  // added "later": min size = 8, known = 16
}

fn void read_desc_sizes() @test
{
	GrownDesc dst;
	GrownDesc old = { .size = 8, .a = 7, .b = 99 };  // b lies past size: must not be read
	test::eq(rhift::read_desc(&old, 8, GrownDesc::size, &dst), rhift::STATUS_OK);
	test::eq(dst.a == 7, true);
	test::eq(dst.b == 0, true);
	GrownDesc cur = { .size = GrownDesc::size, .a = 1, .b = 2 };
	test::eq(rhift::read_desc(&cur, 8, GrownDesc::size, &dst), rhift::STATUS_OK);
	test::eq(dst.b == 2, true);
	GrownDesc tiny = { .size = 4 };
	test::eq(rhift::read_desc(&tiny, 8, GrownDesc::size, &dst), rhift::STATUS_INVALID_ARG);
	char[64] newer;
	*(uint*)&newer = 64;
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_OK);
	newer[63] = 1;
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_UNSUPPORTED);
	newer[63] = 0;
	newer[GrownDesc::size] = 1;  // first unknown byte
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_UNSUPPORTED);
	*(uint*)&newer = rhift::MAX_DESC_SIZE + 1;
	test::eq(rhift::read_desc(&newer, 8, GrownDesc::size, &dst), rhift::STATUS_INVALID_ARG);
	test::eq(rhift::read_desc(null, 8, GrownDesc::size, &dst), rhift::STATUS_INVALID_ARG);
}

fn void table_generation_retires() @test
{
	pal::Allocator a = pal::os_allocator();
	Table t;
	test::eq(t.init(&a, 0), false);
	test::eq(t.init(&a, handle::MAX_CAPACITY + 1), false);
	test::eq(t.init(&a, 1), true);
	ulong h = t.alloc(7, handle::NO_SLOT);
	test::eq(h >> 48 == 7, true);
	test::eq((h >> 24) & 0xFF_FFFF == 1, true);
	test::eq(t.alloc(7, handle::NO_SLOT) == 0, true);  // full
	Slot* s;
	test::eq(t.lookup(h, 7, &s), handle::Check.OK);
	test::eq(t.lookup(h, 8, &s), handle::Check.WRONG_TYPE);
	test::eq(s, null);
	test::eq(t.lookup(0, 7, &s), handle::Check.NULL_HANDLE);
	t.slots[0].generation = handle::GEN_MAX;  // pretend 2^24-2 reuses happened
	h = handle::make(7, handle::GEN_MAX, 0);
	test::eq(t.lookup(h, 7, &s), handle::Check.OK);
	t.release(0);
	test::eq(t.lookup(h, 7, &s), handle::Check.STALE);
	test::eq(t.alloc(7, handle::NO_SLOT) == 0, true);  // retired: never reissued (no wrap to an old generation)
	t.free(&a);
}

fn void handle_checks() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	Device a = new_device(inst);
	Device b = new_device(inst);
	BufferDesc bd = { .size = BufferDesc::size, .usage = 1, .byte_size = 64 };
	Buffer buf;
	Buffer buf_b;
	test::eq(t.buffer_create(inst, a, &bd, &buf), rhift::STATUS_OK);
	test::eq(t.buffer_create(inst, b, &bd, &buf_b), rhift::STATUS_OK);
	ulong size;
	test::eq(t.buffer_byte_size(inst, a, buf, &size), rhift::STATUS_OK);
	test::eq(size == 64, true);
	test::eq(t.buffer_byte_size(inst, a, {}, &size), rhift::STATUS_INVALID_ARG);            // zero
	test::eq(t.buffer_byte_size(inst, a, { a.v }, &size), rhift::STATUS_INVALID_ARG);       // wrong type
	test::eq(t.buffer_byte_size(inst, { buf.v }, buf, &size), rhift::STATUS_INVALID_ARG);   // wrong type (device)
	test::eq(t.buffer_byte_size(inst, a, { buf.v | 0xFF_FFFF }, &size), rhift::STATUS_STALE_HANDLE);  // forged index
	test::eq(t.buffer_byte_size(inst, a, buf_b, &size), rhift::STATUS_WRONG_DEVICE);       // foreign device
	test::eq(t.buffer_byte_size(null, a, buf, &size), rhift::STATUS_INVALID_ARG);
	test::eq(t.buffer_destroy(inst, a, buf), rhift::STATUS_OK);
	test::eq(t.buffer_destroy(inst, a, buf), rhift::STATUS_STALE_HANDLE);                  // stale
	test::eq(t.device_destroy(inst, a), rhift::STATUS_OK);
	test::eq(t.buffer_create(inst, a, &bd, &buf), rhift::STATUS_STALE_HANDLE);             // stale device
	bd.size = 8;
	test::eq(t.buffer_create(inst, b, &bd, &buf), rhift::STATUS_INVALID_ARG);              // bad size
	bd.size = BufferDesc::size;
	bd.usage = 0x100;
	test::eq(t.buffer_create(inst, b, &bd, &buf), rhift::STATUS_UNSUPPORTED);              // reserved bit
	DeviceDesc dd = { .size = DeviceDesc::size, .flags = 0x8000_0000 };
	Device d;
	test::eq(t.device_create(inst, &dd, &d), rhift::STATUS_UNSUPPORTED);                   // reserved bit
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

struct EndArgs
{
	Instance* inst;
	CommandList list;
	int status;
}

fn void wrong_thread() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance();
	Device dev = new_device(inst);
	CommandListDesc cd = { .size = CommandListDesc::size };
	CommandList list;
	test::eq(t.command_list_begin(inst, dev, &cd, &list), rhift::STATUS_OK);
	EndArgs args = { .inst = inst, .list = list, .status = -1 };
	Thread th;
	th.create(fn int(void* p) {
		EndArgs* e = p;
		ApiV1* t2;
		rhift::get_api(1, &t2);
		e.status = t2.command_list_end(e.inst, e.list);
		return 0;
	}, &args)!!;
	th.join()!!;
	test::eq(args.status, rhift::STATUS_WRONG_THREAD);
	test::eq(t.command_list_end(inst, list), rhift::STATUS_OK);
	test::eq(t.command_list_end(inst, list), rhift::STATUS_INVALID_ARG);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
}

fn void exhaustion_and_allocator() @test
{
	ApiV1* t = api();
	Instance* inst = new_instance(1);
	Device dev = new_device(inst);
	Device d2;
	DeviceDesc dd = { .size = DeviceDesc::size };
	test::eq(t.device_create(inst, &dd, &d2), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(d2.v == 0, true);
	test::eq(t.instance_destroy(inst), rhift::STATUS_OK);
	InstanceDesc id = { .size = InstanceDesc::size, .backend = rhift::BACKEND_NONE, .alloc_fn = fn void*(void* u, usz s, usz al) => null, .free_fn = fn void(void* u, void* p) {} };
	test::eq(t.instance_create(&id, &inst), rhift::STATUS_OUT_OF_MEMORY);
	test::eq(inst, null);
}

fn void pal_usable_from_stdlib_build() @test
{
	pal::Mutex m;
	m.init();
	m.lock();
	test::eq(m.try_lock(), false);
	m.unlock();
	m.destroy();
	pal::Allocator a = pal::os_allocator();
	void* p = pal::mem_alloc(&a, 32, 256)!!;
	test::eq((uptr)p & 255, (uptr)0);
	pal::mem_free(&a, p);
}

fn void text_buf_formats() @test
{
	TextBuf b;
	b.put_int(-7);
	b.put_char(' ');
	b.put_hex(255);
	test::eq((String)b.view(), "-7 0xff");
}
