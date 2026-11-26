// Test support for fw::bundle container checks: counters, leak-checked reads, fixture builders, byte patching.
module fw::tests::bundle_checks;
import std::io, fw::bundle;

uint g_pass;
uint g_fail;

fn void check(bool ok, String name)
{
	if (ok)
	{
		g_pass++;
		return;
	}
	g_fail++;
	io::printfn("FAIL %s", name);
}

// ---- Corrupt-fixture cases (shared by normal + mutation mode) ------------

alias CaseFn = fn char[]();

struct Case
{
	String name;
	CaseFn build;
	CheckId check;          // the check that must catch it
	LoadStatus want;
	uint code;
}

struct CaseList
{
	uint count;
	Case[160] items;
}

fn void CaseList.add(&self, String name, CaseFn build, CheckId check, LoadStatus want, uint code)
{
	self.items[self.count++] = { name, build, check, want, code };
}

struct Outcome
{
	LoadStatus status;
	uint code;
	char[bundle::DIAG_TEXT_MAX] text;
	uint text_len;
	bool leaked;
}

fn bool Outcome.same(&self, Outcome* o) => self.status == o.status && self.code == o.code &&
	self.text[:self.text_len] == o.text[:o.text_len];

<* Read `bytes` with a tracking allocator; container freed; reports status, diag and leaks. *>
fn Outcome load(char[] bytes)
{
	TrackingAllocator tracker;
	tracker.init(mem);
	defer tracker.free();
	Container c;
	Diag d;
	LoadStatus st = bundle::read_container(bytes, &tracker, &c, &d);
	if (st == OK) c.free();
	Outcome o = { .status = st, .code = st == OK ? 0 : d.code, .text_len = d.text_len };
	o.text = d.text;
	o.leaked = tracker.allocation_count() != 0;
	return o;
}

fn void expect(char[] bytes, LoadStatus want, uint code, String name)
{
	Outcome o = load(bytes);
	bool ok = o.status == want && o.code == code && !o.leaked;
	if (!ok) io::printfn("  %s: got status %s code %d (%s) leaked=%s", name, o.status, o.code, (String)o.text[:o.text_len], o.leaked);
	check(ok, name);
}

fn void free_bytes(char[] b) => mem::free(b.ptr);

fn bool bytes_less(String x, String y)
{
	usz n = x.len < y.len ? x.len : y.len;
	for (usz i = 0; i < n; i++) if (x[i] != y[i]) return (char)x[i] < (char)y[i];
	return x.len < y.len;
}

fn char[] dup(char[] b)
{
	char[] out = mem::new_array(char, b.len);
	out[..] = b[..];
	return out;
}

// ---- Byte patching helpers -----------------------------------------------

fn usz sec_entry(char[] b, uint id)
{
	uint hs = bundle::rd32(b, bundle::OFF_HEADER_SIZE);
	uint n = bundle::rd32(b, bundle::OFF_SECTION_COUNT);
	for (uint i = 0; i < n; i++)
	{
		usz e = (usz)hs + (usz)i * 16;
		if (bundle::rd32(b, e) == id) return e;
	}
	unreachable("section %d not in fixture", id);
}

fn usz sec_off(char[] b, uint id) => bundle::rd32(b, sec_entry(b, id) + 8);

fn usz sub_entry(char[] b, uint id, ushort sub)
{
	usz p = sec_off(b, id);
	uint m = bundle::rd32(b, p);
	for (uint i = 0; i < m; i++)
	{
		usz e = p + 8 + (usz)i * 16;
		if (bundle::rd16(b, e) == sub) return e;
	}
	unreachable("subtable %d/%d not in fixture", id, sub);
}

fn void add32(char[] b, usz at, int delta) => bundle::wr32(b, at, (uint)((int)bundle::rd32(b, at) + delta));

// ---- Fixture builders ----------------------------------------------------

const uint RAW_ID = 40;               // unknown optional section, always last
const ushort META_KV = 1;
const ushort META_EXTRA = 7;          // unknown subtable inside META, last in META

String[*] g_strings = { "hello", "world", "héllo", "zz\U00010348", "hello", "" };
long[*] g_ints = { 5, -3, 5, long::min, long::max };
double[*] g_floats = { 1.5, -0.0, 0.0, 1.5, -1e300 };

<* Copy `data` (count records of `rec`) into records of `new_rec` with zero tails. *>
fn char[] restride(char[] data, usz rec, usz new_rec)
{
	usz count = data.len / rec;
	if (!count) return {};
	char[] out = mem::new_array(char, (sz)(count * new_rec));
	for (usz i = 0; i < count; i++) out[i * new_rec:rec] = data[i * rec:rec];
	return out;
}

struct BasicOpts
{
	ushort offs_rec;
	ushort kv_rec;
	char[] raw_payload;
	uint raw_flags;
	bool reverse_inputs;
}

fn char[] make_basic() => make_basic_with({ .offs_rec = 4, .kv_rec = 8 });

<*
 Basic bundle: STRS + CNST (from pools), TYPE (empty subtables), META (KV + unknown sub 7: 8 zero bytes then
 8 × 0xAB), unknown optional section 40 (8 zero bytes then 8 × 0xCD, last in the file).
*>
fn char[] make_basic_with(BasicOpts o)
{
	StringPool sp;
	sp.init(mem);
	defer sp.free();
	ConstPool cp;
	cp.init(mem);
	defer cp.free();
	uint[g_strings.len] sid;
	for (usz k = 0; k < g_strings.len; k++)
	{
		usz i = o.reverse_inputs ? g_strings.len - 1 - k : k;
		sid[i] = sp.add(g_strings[i])!!;
	}
	for (usz k = 0; k < g_ints.len; k++)
	{
		usz i = o.reverse_inputs ? g_ints.len - 1 - k : k;
		(void)cp.add_i64(g_ints[i])!!;
	}
	for (usz k = 0; k < g_floats.len; k++)
	{
		usz i = o.reverse_inputs ? g_floats.len - 1 - k : k;
		(void)cp.add_f64(g_floats[i])!!;
	}
	BuiltStrings bs = sp.build()!!;
	defer bs.free();
	BuiltConsts bc = cp.build()!!;
	defer bc.free();

	SectionSpec[5] secs;
	secs[0] = bs.section();
	char[] offs_restrided;
	if (o.offs_rec != 4)
	{
		offs_restrided = restride(bs.offs, 4, o.offs_rec);
		secs[0].subs[0].rec_size = o.offs_rec;
		secs[0].subs[0].data = offs_restrided;
	}
	defer if (offs_restrided.len) free_bytes(offs_restrided);
	secs[1] = bc.section();
	secs[2] = { .id = bundle::SECTION_TYPE, .flags = bundle::SECTION_REQUIRED, .sub_count = 2 };
	secs[2].subs[0] = { 1, 12, 0, {} };
	secs[2].subs[1] = { 2, 8, 0, {} };
	// META KV {key, value}: (hello → world), (héllo → zz𐍈) by final ids.
	char[16] kv;
	bundle::wr32(&kv, 0, bs.remap[sid[0]]);
	bundle::wr32(&kv, 4, bs.remap[sid[1]]);
	bundle::wr32(&kv, 8, bs.remap[sid[2]]);
	bundle::wr32(&kv, 12, bs.remap[sid[3]]);
	char[] kv_data = o.kv_rec == 8 ? dup(&kv) : restride(&kv, 8, o.kv_rec);
	defer free_bytes(kv_data);
	char[16] extra;
	extra[8..15] = 0xAB;
	secs[3] = { .id = bundle::SECTION_META, .flags = 0, .sub_count = 2 };
	secs[3].subs[0] = { META_KV, o.kv_rec, 2, kv_data };
	secs[3].subs[1] = { META_EXTRA, 1, 16, &extra };
	char[16] raw;
	raw[8..15] = 0xCD;
	secs[4] = { .id = RAW_ID, .flags = o.raw_flags, .raw = true, .payload = o.raw_payload.len ? o.raw_payload : &raw };
	if (o.reverse_inputs)
	{
		SectionSpec t = secs[0];
		secs[0] = secs[4];
		secs[4] = t;
	}
	ContainerSpec spec = { .sections = &secs };
	char[] out = bundle::write_container(&spec, mem)!!;
	return out;
}

<* Insert `delta` (multiple of 8) zero bytes after the 64-byte header: header_size += delta, offsets shift. *>
fn char[] with_header_size(char[] b, uint delta)
{
	char[] out = mem::new_array(char, b.len + delta);
	out[:64] = b[:64];
	out[64 + delta..] = b[64..];
	uint n = bundle::rd32(out, bundle::OFF_SECTION_COUNT);
	bundle::wr32(out, bundle::OFF_HEADER_SIZE, 64 + delta);
	bundle::wr64(out, bundle::OFF_TOTAL_LENGTH, out.len);
	for (uint i = 0; i < n; i++) add32(out, (usz)(64 + delta) + (usz)i * 16 + 8, (int)delta);
	bundle::restamp_crc(out);
	return out;
}

<* Bundle of `n` unknown optional raw sections (ids 100..), 8 zero bytes each. *>
fn char[] make_raw_sections(uint n)
{
	SectionSpec[40] secs;
	char[8] zero;
	for (uint i = 0; i < n; i++) secs[i] = { .id = 100 + i, .raw = true, .payload = &zero };
	ContainerSpec spec = { .sections = secs[:n] };
	return bundle::write_container(&spec, mem)!!;
}

<* Bundle with one META section holding KV (empty) + `extra` unknown empty subtables (ids 2..). *>
fn char[] make_meta_subs(uint extra)
{
	SectionSpec[1] secs;
	secs[0] = { .id = bundle::SECTION_META, .sub_count = 1 + extra };
	secs[0].subs[0] = { META_KV, 8, 0, {} };
	for (uint i = 0; i < extra; i++) secs[0].subs[1 + i] = { (ushort)(2 + i), 1, 0, {} };
	ContainerSpec spec = { .sections = &secs };
	return bundle::write_container(&spec, mem)!!;
}

<* Bundle with STRS from raw OFFS (u32 list) + BYTES, optional BYTES rec size. *>
fn char[] make_strs(uint[] offs, char[] bytes, ushort bytes_rec = 1)
{
	char[] o = mem::new_array(char, offs.len * 4);
	defer free_bytes(o);
	foreach (i, v : offs) bundle::wr32(o, (usz)i * 4, v);
	SectionSpec[1] secs;
	secs[0] = { .id = bundle::SECTION_STRS, .flags = bundle::SECTION_REQUIRED, .sub_count = 2 };
	secs[0].subs[0] = { bundle::SUB_STRS_OFFS, 4, (uint)offs.len, o };
	secs[0].subs[1] = { bundle::SUB_STRS_BYTES, bytes_rec, (uint)(bytes.len / bytes_rec), bytes };
	ContainerSpec spec = { .sections = &secs };
	return bundle::write_container(&spec, mem)!!;
}

<* Bundle with CNST holding `ni` zero i64 and the given f64 bit patterns plus `nf_zero` zero f64. *>
fn char[] make_cnst(uint ni, ulong[] f64_bits, uint nf_zero = 0)
{
	char[] i = mem::new_array(char, (usz)ni * 8);
	defer free_bytes(i);
	usz nf = f64_bits.len + nf_zero;
	char[] f = mem::new_array(char, (sz)(nf * 8));
	defer free_bytes(f);
	foreach (k, v : f64_bits) bundle::wr64(f, (usz)k * 8, v);
	SectionSpec[1] secs;
	secs[0] = { .id = bundle::SECTION_CNST, .flags = bundle::SECTION_REQUIRED, .sub_count = 2 };
	secs[0].subs[0] = { bundle::SUB_CNST_I64, 8, ni, i };
	secs[0].subs[1] = { bundle::SUB_CNST_F64, 8, (uint)nf, f };
	ContainerSpec spec = { .sections = &secs };
	return bundle::write_container(&spec, mem)!!;
}

<* Bundle of exactly `total` bytes (multiple of 8): one unknown optional raw section of zeros fills it. *>
fn char[] make_exact(usz total)
{
	usz overhead = 64 + 16;
	char[] payload = mem::new_array(char, (sz)(total - overhead));
	defer free_bytes(payload);
	SectionSpec[1] secs;
	secs[0] = { .id = RAW_ID, .raw = true, .payload = payload };
	ContainerSpec spec = { .sections = &secs };
	char[] out = bundle::write_container(&spec, mem)!!;
	assert(out.len == total);
	return out;
}

<* Append `extra` zero bytes after a valid bundle (zero tail gap), fix total_length + CRC. *>
fn char[] grow_zero(char[] b, usz extra)
{
	char[] out = mem::new_array(char, (sz)((usz)b.len + extra));
	out[:b.len] = b[..];
	bundle::wr64(out, bundle::OFF_TOTAL_LENGTH, out.len);
	bundle::restamp_crc(out);
	return out;
}
