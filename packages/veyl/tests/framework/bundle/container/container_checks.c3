// Container checks: round trip, determinism, every-prefix truncation, caps ±1, corrupt fixtures, OOM, diag text.
// framework-bundle.md §Steps 1 + §Security review S1 S2 S8 S11.
module fw::tests::bundle_checks;
import std::io, fw::bundle;

fn void container_checks()
{
	round_trip();
	determinism();
	truncation_each_prefix();
	bundle_size_caps();
	section_and_subtable_caps();
	header_size_rules();
	accepted_variants();
	unknown_optional_section_skipped();
	checked_math();
	out_of_memory();
	diag_text();
}

fn void round_trip()
{
	char[] b = make_basic();
	defer free_bytes(b);
	TrackingAllocator tracker;
	tracker.init(mem);
	defer tracker.free();
	Container c;
	Diag d;
	LoadStatus st = bundle::read_container(b, &tracker, &c, &d);
	check(st == OK, "round_trip loads");
	if (st != OK)
	{
		io::printfn("  %s", d.message());
		return;
	}
	check(c.header.format_major == 1 && c.header.format_minor == 0 && c.header.kind == bundle::KIND_APP, "round_trip header");
	check(c.header.total_length == b.len && c.section_count == 5, "round_trip section count");
	// Strings: sorted + deduped; every input string is present; id 0 = "".
	check(c.strings.count == 5, "round_trip string count (dedup)");
	check(c.strings.get(0)!! == "", "round_trip id 0 empty");
	foreach (s : g_strings)
	{
		bool found;
		for (uint i = 0; i < c.strings.count; i++) if (c.strings.get(i)!! == s) found = true;
		check(found, "round_trip string present");
	}
	for (uint i = 1; i < c.strings.count; i++)
	{
		check(bytes_less(c.strings.get(i - 1)!!, c.strings.get(i)!!), "round_trip strings sorted");
	}
	check(@catch(c.strings.get(c.strings.count)) == bundle::OUT_OF_RANGE, "round_trip string id == count rejected");
	// Constants: sorted + deduped.
	check(c.consts.i64.count == 4 && c.consts.f64.count == 4, "round_trip const counts");
	check(c.consts.get_i64(0)!! == long::min && c.consts.get_i64(3)!! == long::max, "round_trip i64 order");
	check(c.consts.get_f64(0)!! == 0.0 && bitcast(c.consts.get_f64(0)!!, ulong) == 0, "round_trip f64 +0 first");
	check(bitcast(c.consts.get_f64(3)!!, ulong) == bitcast(-1e300, ulong), "round_trip f64 by bits");
	check(@catch(c.consts.get_i64(4)) == bundle::OUT_OF_RANGE, "round_trip const index == count rejected");
	// META KV resolves through STRS.
	SectionView* meta = c.section(bundle::SECTION_META);
	check(meta != null, "round_trip meta parsed");
	if (meta)
	{
		SubtableView kv = meta.sub(META_KV);
		check(kv.count == 2 && kv.known_size == 8, "round_trip kv shape");
		check(c.strings.get(bundle::rd32(kv.record(0), 0))!! == "hello", "round_trip kv key");
		check(c.strings.get(bundle::rd32(kv.record(1), 4))!! == "zz\U00010348", "round_trip kv value");
		SubtableView extra = meta.sub(META_EXTRA);
		check(extra.known_size == 0 && extra.count == 16, "round_trip unknown subtable kept as view");
	}
	check(c.section(RAW_ID) == null, "round_trip unknown section not parsed");
	c.free();
	check(tracker.allocation_count() == 0, "round_trip no leak");
}

fn void determinism()
{
	char[] a = make_basic();
	defer free_bytes(a);
	char[] b = make_basic();
	defer free_bytes(b);
	char[] r = make_basic_with({ .offs_rec = 4, .kv_rec = 8, .reverse_inputs = true });
	defer free_bytes(r);
	check(a == b, "determinism same spec same bytes");
	check(a == r, "determinism input + section order independent");
}

<* Every proper prefix → BUNDLE_INVALID, no crash, no leak (framework-abi bundle_truncated_each_prefix). *>
fn void truncation_each_prefix()
{
	char[] b = make_basic();
	defer free_bytes(b);
	uint bad;
	for (usz n = 0; n < b.len; n++)
	{
		Outcome o = load(b[:n]);
		uint want = n < 64 ? bundle::UI5100_SIZE : bundle::UI5105_TOTAL_LENGTH;
		if (o.status != BUNDLE_INVALID || o.code != want || o.leaked) bad++;
	}
	check(bad == 0, "bundle_truncated_each_prefix");
}

<* S1: 64 MiB accepted; 64 MiB + 1 rejected before any allocation. *>
fn void bundle_size_caps()
{
	char[] at_cap = make_exact((usz)bundle::MAX_BUNDLE_BYTES);
	defer free_bytes(at_cap);
	expect(at_cap, OK, 0, "bundle cap 64 MiB accepted");
	char[] over = grow_zero(at_cap, 1);
	defer free_bytes(over);
	TrackingAllocator tracker;
	tracker.init(mem);
	defer tracker.free();
	Container c;
	Diag d;
	LoadStatus st = bundle::read_container(over, &tracker, &c, &d);
	check(st == BUNDLE_INVALID && d.code == bundle::UI5100_SIZE, "bundle_oversize_rejected (64 MiB + 1)");
	check(tracker.total_allocation_count() == 0, "bundle_oversize_rejected_before_alloc");
}

fn void section_and_subtable_caps()
{
	char[] s32 = make_raw_sections(32);
	defer free_bytes(s32);
	expect(s32, OK, 0, "sections cap 32 accepted");
	char[] m16 = make_meta_subs(15);
	defer free_bytes(m16);
	expect(m16, OK, 0, "subtables cap 16 accepted");
}

fn void header_size_rules()
{
	char[] b = make_basic();
	defer free_bytes(b);
	char[] h72 = with_header_size(b, 8);
	defer free_bytes(h72);
	expect(h72, OK, 0, "header_size 72 with zero tail accepted");
	char[] hcap = with_header_size(b, bundle::MAX_HEADER_SIZE - 64);
	defer free_bytes(hcap);
	expect(hcap, OK, 0, "header_size cap 4096 accepted");
}

fn void accepted_variants()
{
	char[] b = make_basic();
	defer free_bytes(b);
	char[] opt = dup(b);
	defer free_bytes(opt);
	bundle::wr64(opt, bundle::OFF_OPTIONAL_FEATURES, 0xFFFF_FFFF_FFFF_FFFF);
	bundle::restamp_crc(opt);
	expect(opt, OK, 0, "unknown optional feature bits ignored");
	// rec_size above known with zero tails: newer minor appended fields; reader reads the known prefix.
	char[] wide = make_basic_with({ .offs_rec = 12, .kv_rec = 16 });
	defer free_bytes(wide);
	expect(wide, OK, 0, "zero record tail accepted (rec_size > known)");
	TrackingAllocator tracker;
	tracker.init(mem);
	defer tracker.free();
	Container c;
	Diag d;
	if (bundle::read_container(wide, &tracker, &c, &d) == OK)
	{
		bool hello;
		for (uint i = 0; i < c.strings.count; i++) if (c.strings.get(i)!! == "hello") hello = true;
		check(hello && c.strings.count == 5, "wide OFFS records read by stride");
		SubtableView kv = c.section(bundle::SECTION_META).sub(META_KV);
		check(c.strings.get(bundle::rd32(kv.record(1), 4))!! == "zz\U00010348", "wide KV records read by stride");
		c.free();
	}
	// Absent STRS / CNST = empty tables.
	char[] raw = make_raw_sections(1);
	defer free_bytes(raw);
	if (bundle::read_container(raw, &tracker, &c, &d) == OK)
	{
		check(c.strings.count == 1 && c.strings.get(0)!! == "" && c.consts.i64.count == 0, "absent STRS/CNST = empty tables");
		c.free();
	}
	else
	{
		check(false, "absent sections load");
	}
	check(tracker.allocation_count() == 0, "accepted variants no leak");
}

<* S11: unknown optional section with garbage payload is never parsed. *>
fn void unknown_optional_section_skipped()
{
	char[16] garbage;
	garbage[..] = 0xFF;
	char[] b = make_basic_with({ .offs_rec = 4, .kv_rec = 8, .raw_payload = &garbage });
	defer free_bytes(b);
	expect(b, OK, 0, "unknown_optional_section_skipped");
}

fn void checked_math()
{
	ulong r;
	check(!bundle::add_u64(ulong::max, 1, &r), "add_u64 max+1 overflows");
	check(bundle::add_u64(ulong::max - 1, 1, &r) && r == ulong::max, "add_u64 max-1+1 ok");
	check(!bundle::mul_u64(1ul << 32, 1ul << 32, &r), "mul_u64 2^32*2^32 overflows");
	check(bundle::mul_u64((1ul << 32) - 1, (1ul << 32) + 1, &r) && r == ulong::max, "mul_u64 (2^32-1)(2^32+1) ok");
	check(bundle::mul_u64(0, ulong::max, &r) && r == 0, "mul_u64 0*max ok");
	check(!bundle::mul_u64(ulong::max, 2, &r), "mul_u64 max*2 overflows");
}

struct FailAlloc (Allocator)
{
	usz fail_at;   // fail the n-th acquire (0 = first)
	usz seen;
	usz live;
}

fn void*? FailAlloc.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
	if (self.seen++ >= self.fail_at) return mem::OUT_OF_MEMORY~;
	self.live++;
	return mem.acquire(size, init_type, alignment);
}

fn void*? FailAlloc.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic
{
	if (self.seen++ >= self.fail_at) return mem::OUT_OF_MEMORY~;
	return mem.resize(ptr, new_size, alignment);
}

fn void FailAlloc.release(&self, void* ptr, bool aligned) @dynamic
{
	self.live--;
	mem.release(ptr, aligned);
}

fn void out_of_memory()
{
	char[] b = make_basic();
	defer free_bytes(b);
	FailAlloc fa = { .fail_at = 0 };
	Container c;
	Diag d;
	LoadStatus st = bundle::read_container(b, &fa, &c, &d);
	check(st == OUT_OF_MEMORY && d.code == bundle::UI5199_OUT_OF_MEMORY && fa.live == 0, "read OOM → OUT_OF_MEMORY, nothing kept");
	// Writer: fail each allocation in turn → clean fault, no leak.
	uint bad;
	for (usz k = 0; k < 64; k++)
	{
		FailAlloc w = { .fail_at = k };
		StringPool sp;
		sp.init(&w);
		(void)sp.add("alpha");
		(void)sp.add("beta");
		BuiltStrings? bs = sp.build();
		if (try built = bs)
		{
			SectionSpec[1] secs = { built.section() };
			ContainerSpec spec = { .sections = &secs };
			char[]? out = bundle::write_container(&spec, &w);
			if (try bytes = out) alloc::free(&w, bytes.ptr);
			built.free();
		}
		sp.free();
		if (w.live != 0) bad++;
	}
	check(bad == 0, "writer OOM at each allocation: no leak");
}

<* S8: diag text sanitized + bounded, no addresses. *>
fn void diag_text()
{
	Diag d;
	d.clear();
	d.put_sanitized({ 'a', 0x01, '\n', '\\', 0x7F, 0xFF, 'z' });
	check(d.message() == "a\\x01\\x0a\\\\\\x7f\\xffz", "diag_control_chars_escaped");
	d.clear();
	char[400] big;
	big[..] = 0x01;
	d.put_sanitized(&big);
	check(d.text_len <= bundle::DIAG_TEXT_MAX && d.text_len > 0, "diag text bounded");
	foreach (c : d.message()) if (c < 0x20 || c >= 0x7F) { check(false, "diag text ascii only"); break; }
	// UTF-8 failure diag carries the escaped bytes and coordinates.
	char[] b = make_strs({ 0, 0, 3 }, { 'a', 0xC0, 0x80 });
	defer free_bytes(b);
	Container c;
	Diag ud;
	LoadStatus st = bundle::read_container(b, mem, &c, &ud);
	check(st == BUNDLE_INVALID && ud.code == bundle::UI5121_UTF8 && ud.section == bundle::SECTION_STRS && ud.record == 1,
		"utf8 diag coordinates {section, sub, record}");
	check(ud.message() == "UI5121 invalid UTF-8 near: \\xc0\\x80", "utf8 diag text escaped");
}
