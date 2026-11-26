// STRS + CNST checks: writer pools (sort, dedup, remap), UTF-8 validator, string/constant caps ±1, corrupt fixtures.
module fw::tests::bundle_checks;
import fw::bundle;

fn void strings_checks()
{
	utf8_table();
	string_pool();
	const_pool();
	string_caps_at_limit();
	constant_cap_at_limit();
}

fn void utf8_table()
{
	check(bundle::utf8_valid("plain"), "utf8 ascii");
	check(bundle::utf8_valid("hé€\U00010348\U0010FFFF"), "utf8 2/3/4-byte + U+10FFFF");
	char[][*] bad = {
		{ 0xC0, 0x80 },             // overlong NUL
		{ 0xC1, 0xBF },             // overlong
		{ 0xE0, 0x80, 0x80 },       // overlong 3-byte
		{ 0xED, 0xA0, 0x80 },       // surrogate U+D800
		{ 0xF0, 0x80, 0x80, 0x80 }, // overlong 4-byte
		{ 0xF4, 0x90, 0x80, 0x80 }, // > U+10FFFF
		{ 0xF5, 0x80, 0x80, 0x80 }, // invalid lead
		{ 0xE2, 0x82 },             // truncated
		{ 0x80 },                   // stray continuation
		{ 0xC3, 0x28 },             // bad continuation
		{ 0xFF },
	};
	foreach (s : bad) check(!bundle::utf8_valid(s), "utf8 rejects invalid sequence");
	check(bundle::utf8_invalid_at({ 'a', 'b', 0xE2, 0x82 }) == 2, "utf8 invalid index");
}

fn void string_pool()
{
	StringPool sp;
	sp.init(mem);
	defer sp.free();
	uint b = sp.add("b")!!;
	uint a = sp.add("a")!!;
	uint b2 = sp.add("b")!!;
	uint e = sp.add("")!!;
	check(@catch(sp.add((String)(char[]){ 0xC0, 0x80 })) == bundle::INVALID_UTF8, "pool rejects invalid UTF-8");
	BuiltStrings bs = sp.build()!!;
	defer bs.free();
	check(bs.count == 3, "pool dedup: \"\", a, b");
	check(bs.remap[0] == 0 && bs.remap[e] == 0, "pool id 0 = \"\"");
	check(bs.remap[a] == 1 && bs.remap[b] == 2 && bs.remap[b2] == 2, "pool sorted remap");
	check(bs.bytes == "ab", "pool bytes concatenated in order");
}

fn void const_pool()
{
	ConstPool cp;
	cp.init(mem);
	defer cp.free();
	check(@catch(cp.add_f64(double::nan)) == bundle::NON_FINITE, "pool rejects NaN");
	check(@catch(cp.add_f64(double::inf)) == bundle::NON_FINITE, "pool rejects +inf");
	check(@catch(cp.add_f64(-double::inf)) == bundle::NON_FINITE, "pool rejects -inf");
	uint x = cp.add_i64(7)!!;
	uint y = cp.add_i64(-7)!!;
	uint z = cp.add_i64(7)!!;
	BuiltConsts bc = cp.build()!!;
	defer bc.free();
	check(bc.i64_count == 2 && bc.i64_remap[y] == 0 && bc.i64_remap[x] == 1 && bc.i64_remap[z] == 1, "const pool signed sort + dedup");
}

fn void string_caps_at_limit()
{
	// 262,144 strings (all "") accepted.
	uint[] offs = mem::new_array(uint, bundle::MAX_STRINGS + 1);
	defer mem::free(offs.ptr);
	char[] b = make_strs(offs, {});
	defer free_bytes(b);
	expect(b, OK, 0, "strings cap 262,144 accepted");
	// 16 MiB of string bytes, each string 1 MiB, accepted; one string of exactly 1 MiB.
	char[] bytes = mem::new_array(char, (usz)bundle::MAX_STRING_BYTES);
	defer mem::free(bytes.ptr);
	bytes[..] = 'a';
	uint[17] o16;
	for (uint i = 2; i <= 16; i++) o16[i] = (i - 1) * bundle::MAX_ONE_STRING;
	uint[18] o17;
	for (uint i = 0; i < 17; i++) o17[i] = o16[i];
	o17[17] = (uint)bundle::MAX_STRING_BYTES;
	char[] s16 = make_strs(o17[:18], bytes);
	defer free_bytes(s16);
	expect(s16, OK, 0, "string bytes cap 16 MiB accepted (1 MiB strings)");
}

fn void constant_cap_at_limit()
{
	char[] b = make_cnst(40_000, {}, bundle::MAX_CONSTANTS - 40_000);
	defer free_bytes(b);
	expect(b, OK, 0, "constants cap 65,536 accepted (I64 + F64)");
	char[] z = make_cnst(0, { bitcast(-0.0, ulong), bitcast(double::max, ulong), 1 });
	defer free_bytes(z);
	expect(z, OK, 0, "finite f64 edge values accepted (-0, max, subnormal)");
}

fn void strings_cases(CaseList* l)
{
	l.add("strings cap+1 262,145", &s_count_over, STRING_COUNT_CAP, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("string bytes cap+1", &s_bytes_over, STRING_BYTES_CAP, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("one string cap+1", &s_one_over, ONE_STRING_CAP, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("OFFS count 1", &s_shape, STRS_SHAPE, BUNDLE_INVALID, bundle::UI5120_STRINGS);
	l.add("id 0 not empty", &s_id0, STRS_OFFSETS, BUNDLE_INVALID, bundle::UI5120_STRINGS);
	l.add("OFFS not monotonic", &s_nonmono, STRS_OFFSETS, BUNDLE_INVALID, bundle::UI5120_STRINGS);
	l.add("last OFFS != BYTES count", &s_last, STRS_OFFSETS, BUNDLE_INVALID, bundle::UI5120_STRINGS);
	l.add("bad UTF-8 overlong", &s_utf8_overlong, UTF8, BUNDLE_INVALID, bundle::UI5121_UTF8);
	l.add("bad UTF-8 surrogate", &s_utf8_surrogate, UTF8, BUNDLE_INVALID, bundle::UI5121_UTF8);
	l.add("bad UTF-8 > U+10FFFF", &s_utf8_high, UTF8, BUNDLE_INVALID, bundle::UI5121_UTF8);
	l.add("bad UTF-8 truncated at string end", &s_utf8_split, UTF8, BUNDLE_INVALID, bundle::UI5121_UTF8);
	l.add("constants cap+1 65,537", &k_over, CONSTANT_CAP, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("f64 NaN", &k_nan, CONSTANT_FINITE, BUNDLE_INVALID, bundle::UI5122_CONSTANT);
	l.add("f64 +inf", &k_inf, CONSTANT_FINITE, BUNDLE_INVALID, bundle::UI5122_CONSTANT);
	l.add("f64 -inf", &k_ninf, CONSTANT_FINITE, BUNDLE_INVALID, bundle::UI5122_CONSTANT);
}

fn char[] s_count_over()
{
	uint[] offs = mem::new_array(uint, bundle::MAX_STRINGS + 2);
	defer mem::free(offs.ptr);
	return make_strs(offs, {});
}

fn char[] s_bytes_over()
{
	usz n = (usz)bundle::MAX_STRING_BYTES + 1;
	char[] bytes = mem::new_array(char, (sz)n);
	defer mem::free(bytes.ptr);
	bytes[..] = 'a';
	uint[19] o;
	for (uint i = 2; i <= 17; i++) o[i] = (i - 1) * bundle::MAX_ONE_STRING;
	o[18] = (uint)n;
	return make_strs(&o, bytes);
}

fn char[] s_one_over()
{
	usz n = (usz)bundle::MAX_ONE_STRING + 1;
	char[] bytes = mem::new_array(char, (sz)n);
	defer mem::free(bytes.ptr);
	bytes[..] = 'a';
	return make_strs({ 0, 0, (uint)n }, bytes);
}

fn char[] s_shape() => make_strs({ 0 }, {});
fn char[] s_id0() => make_strs({ 0, 1, 2 }, "ab");
fn char[] s_nonmono() => make_strs({ 0, 0, 3, 2, 4 }, "abcd");
fn char[] s_last() => make_strs({ 0, 0, 2 }, "abcd");
fn char[] s_utf8_overlong() => make_strs({ 0, 0, 3 }, { 'a', 0xC0, 0x80 });
fn char[] s_utf8_surrogate() => make_strs({ 0, 0, 3 }, { 0xED, 0xA0, 0x80 });
fn char[] s_utf8_high() => make_strs({ 0, 0, 4 }, { 0xF4, 0x90, 0x80, 0x80 });
<* Each string is checked alone: a 2-byte sequence split across two strings is invalid. *>
fn char[] s_utf8_split() => make_strs({ 0, 0, 1, 2 }, { 0xC3, 0xA9 });

fn char[] k_over() => make_cnst(40_000, {}, bundle::MAX_CONSTANTS - 40_000 + 1);
fn char[] k_nan() => make_cnst(1, { 0x7FF8_0000_0000_0000 });
fn char[] k_inf() => make_cnst(0, { 0, 0x7FF0_0000_0000_0000 });
fn char[] k_ninf() => make_cnst(0, { 0xFFF0_0000_0000_0000 });
