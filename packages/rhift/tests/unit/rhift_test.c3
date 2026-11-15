// Unit tests: c3c `test` runner WITH the stdlib, compiling the same no-stdlib src/** (mixing works in c3c 0.8.5:
// Rhift's own `String` / panic hook coexist with std's). Runtime no-stdlib behaviour is proven by tests/nostd/.
module rhift_test @test;
import rhift, rhift::pal, rhift::core::text, std::core::test;

fn void get_api_stub_unsupported()
{
	void* table = (void*)(uptr)1;
	test::eq(rhift::get_api(1, &table), rhift::STATUS_UNSUPPORTED);
	test::eq(table, null);
}

fn void get_api_null_out_invalid()
{
	test::eq(rhift::get_api(1, null), rhift::STATUS_INVALID_ARG);
}

fn void pal_usable_from_stdlib_build()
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

fn void text_buf_formats()
{
	TextBuf b;
	b.put_int(-7);
	b.put_char(' ');
	b.put_hex(255);
	test::eq((String)b.view(), "-7 0xff");
}
