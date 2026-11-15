module rhift_test @test;
import rhift, stdx::hash, std::core::test;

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

fn void version_tag_uses_stdx()
{
	test::eq(rhift::version_tag(), hash::mix32(rhift::VERSION_PACKED));
	test::ne(rhift::version_tag(), rhift::VERSION_PACKED);
}
