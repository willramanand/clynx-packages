// Corrupt container fixtures: each patches fresh writer output (fixtures never go stale) and names the check that
// must catch it. Normal mode: expected status + UI51xx code. Mutation mode: with that check disabled the outcome
// must change (fixture shown red).
module fw::tests::bundle_checks;
import fw::bundle;

fn void container_cases(CaseList* l)
{
	l.add("magic", &c_magic, MAGIC, BUNDLE_INVALID, bundle::UI5101_MAGIC);
	l.add("format major 2", &c_major, FORMAT_MAJOR, UNSUPPORTED, bundle::UI5102_FORMAT_VERSION);
	l.add("total_length", &c_total, TOTAL_LENGTH, BUNDLE_INVALID, bundle::UI5105_TOTAL_LENGTH);
	l.add("crc", &c_crc, CRC, BUNDLE_INVALID, bundle::UI5108_CRC);
	l.add("format minor 1", &c_minor, FORMAT_MINOR, UNSUPPORTED, bundle::UI5102_FORMAT_VERSION);
	l.add("isa major 2", &c_isa_major, ISA_VERSION, UNSUPPORTED, bundle::UI5103_ISA_VERSION);
	l.add("isa minor 1", &c_isa_minor, ISA_VERSION, UNSUPPORTED, bundle::UI5103_ISA_VERSION);
	l.add("unknown required feature", &c_feature, REQUIRED_FEATURES, UNSUPPORTED, bundle::UI5106_FEATURES);
	l.add("kind 2", &c_kind, KIND, UNSUPPORTED, bundle::UI5107_KIND);
	l.add("reserved nonzero", &c_reserved, RESERVED, UNSUPPORTED, bundle::UI5104_HEADER);
	l.add("header_size 60", &c_header_small, HEADER_SIZE, BUNDLE_INVALID, bundle::UI5104_HEADER);
	l.add("header_size cap+1 4104", &c_header_cap, HEADER_SIZE, BUNDLE_INVALID, bundle::UI5104_HEADER);
	l.add("header_size past end 4096", &c_header_past_end, HEADER_SIZE, BUNDLE_INVALID, bundle::UI5104_HEADER);
	l.add("header_size 68 misaligned", &c_header_misaligned, HEADER_SIZE, BUNDLE_INVALID, bundle::UI5104_HEADER);
	l.add("header tail nonzero", &c_header_tail, HEADER_TAIL, UNSUPPORTED, bundle::UI5104_HEADER);
	l.add("section_count 0", &c_count0, SECTION_COUNT, BUNDLE_INVALID, bundle::UI5110_SECTION_TABLE);
	l.add("sections cap+1 33", &c_count33, SECTION_COUNT, BUNDLE_INVALID, bundle::UI5110_SECTION_TABLE);
	l.add("section id 0", &c_section_id0, SECTION_ORDER, BUNDLE_INVALID, bundle::UI5110_SECTION_TABLE);
	l.add("duplicate section id", &c_dup_section, SECTION_ORDER, BUNDLE_INVALID, bundle::UI5110_SECTION_TABLE);
	l.add("unknown section flag", &c_section_flag, SECTION_FLAGS, UNSUPPORTED, bundle::UI5110_SECTION_TABLE);
	l.add("section misaligned", &c_misalign, SECTION_ALIGN, BUNDLE_INVALID, bundle::UI5111_SECTION_RANGE);
	l.add("section overlap", &c_overlap, SECTION_OVERLAP, BUNDLE_INVALID, bundle::UI5111_SECTION_RANGE);
	l.add("offset_plus_len_wrap (len)", &c_len_wrap, SECTION_RANGE, BUNDLE_INVALID, bundle::UI5111_SECTION_RANGE);
	l.add("offset_plus_len_wrap (u32 wrap)", &c_u32_wrap, SECTION_RANGE, BUNDLE_INVALID, bundle::UI5111_SECTION_RANGE);
	l.add("section end = total + 8", &c_section_overrun, SECTION_RANGE, BUNDLE_INVALID, bundle::UI5111_SECTION_RANGE);
	l.add("nonzero gap before section", &c_gap, SECTION_GAP, BUNDLE_INVALID, bundle::UI5112_GAP);
	l.add("nonzero bytes after last section", &c_tail_gap, SECTION_GAP, BUNDLE_INVALID, bundle::UI5112_GAP);
	l.add("unknown REQUIRED section", &c_unknown_required, UNKNOWN_REQUIRED, UNSUPPORTED, bundle::UI5113_UNKNOWN_REQUIRED);
	l.add("known required section without REQUIRED flag", &c_known_unflagged, KNOWN_REQUIRED_FLAG, BUNDLE_INVALID, bundle::UI5110_SECTION_TABLE);
	l.add("known section shorter than payload head", &c_short_payload, PAYLOAD_HEAD, BUNDLE_INVALID, bundle::UI5114_SUBTABLE_DIR);
	l.add("zero-length known section", &c_known_empty, PAYLOAD_HEAD, BUNDLE_INVALID, bundle::UI5114_SUBTABLE_DIR);
	l.add("subtables cap+1 17", &c_subs17, SUB_COUNT, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("payload reserved nonzero", &c_payload_reserved, SUB_RESERVED, UNSUPPORTED, bundle::UI5114_SUBTABLE_DIR);
	l.add("subtable reserved nonzero", &c_sub_reserved, SUB_RESERVED, UNSUPPORTED, bundle::UI5114_SUBTABLE_DIR);
	l.add("subtable id 0", &c_sub_id0, SUB_ORDER, BUNDLE_INVALID, bundle::UI5114_SUBTABLE_DIR);
	l.add("subtable rec_size 0", &c_rec_zero, SUB_REC_ZERO, BUNDLE_INVALID, bundle::UI5117_RECORD_SIZE);
	l.add("duplicate subtable id", &c_dup_sub, SUB_ORDER, BUNDLE_INVALID, bundle::UI5114_SUBTABLE_DIR);
	l.add("subtable misaligned", &c_sub_misalign, SUB_ALIGN, BUNDLE_INVALID, bundle::UI5115_SUBTABLE_RANGE);
	l.add("subtable overlap", &c_sub_overlap, SUB_OVERLAP, BUNDLE_INVALID, bundle::UI5115_SUBTABLE_RANGE);
	l.add("count_times_size_overflow", &c_count_size, SUB_RANGE, BUNDLE_INVALID, bundle::UI5115_SUBTABLE_RANGE);
	l.add("nonzero gap before subtable", &c_sub_gap, SUB_GAP, BUNDLE_INVALID, bundle::UI5112_GAP);
	l.add("nonzero bytes after last subtable", &c_sub_tail_gap, SUB_GAP, BUNDLE_INVALID, bundle::UI5112_GAP);
	l.add("rec_size below known", &c_rec_small, RECORD_SIZE, BUNDLE_INVALID, bundle::UI5117_RECORD_SIZE);
	l.add("blob rec_size != 1", &c_blob_rec, RECORD_SIZE, BUNDLE_INVALID, bundle::UI5117_RECORD_SIZE);
	l.add("nonzero record tail", &c_record_tail, RECORD_TAIL, UNSUPPORTED, bundle::UI5116_RECORD_TAIL);
	l.add("bundle cap+1 (64 MiB + 1)", &c_oversize, SIZE_CAP, BUNDLE_INVALID, bundle::UI5100_SIZE);
}

alias Patcher = fn void(char[] b);

fn char[] patched(Patcher p)
{
	char[] b = make_basic();
	p(b);
	bundle::restamp_crc(b);
	return b;
}

fn char[] c_magic() => patched(fn (char[] b) { b[1] = 'X'; });
fn char[] c_major() => patched(fn (char[] b) { bundle::wr16(b, bundle::OFF_FORMAT_MAJOR, 2); });
fn char[] c_total() => patched(fn (char[] b) { bundle::wr64(b, bundle::OFF_TOTAL_LENGTH, b.len + 8); });
fn char[] c_minor() => patched(fn (char[] b) { bundle::wr16(b, bundle::OFF_FORMAT_MINOR, 1); });
fn char[] c_isa_major() => patched(fn (char[] b) { bundle::wr16(b, bundle::OFF_ISA_MAJOR, 2); });
fn char[] c_isa_minor() => patched(fn (char[] b) { bundle::wr16(b, bundle::OFF_ISA_MINOR, 1); });
fn char[] c_feature() => patched(fn (char[] b) { bundle::wr64(b, bundle::OFF_REQUIRED_FEATURES, 1); });
fn char[] c_kind() => patched(fn (char[] b) { bundle::wr32(b, bundle::OFF_KIND, 2); });
fn char[] c_reserved() => patched(fn (char[] b) { bundle::wr64(b, bundle::OFF_RESERVED, 1); });
fn char[] c_header_small() => patched(fn (char[] b) { bundle::wr32(b, bundle::OFF_HEADER_SIZE, 60); });
<* header_size within the 4096 cap and aligned, but past the end of the (smaller) bundle. *>
fn char[] c_header_past_end() => patched(fn (char[] b) { assert(b.len < 4096); bundle::wr32(b, bundle::OFF_HEADER_SIZE, 4096); });
fn char[] c_header_misaligned() => patched(fn (char[] b) { bundle::wr32(b, bundle::OFF_HEADER_SIZE, 68); });
fn char[] c_section_id0() => patched(fn (char[] b) { bundle::wr32(b, sec_entry(b, bundle::SECTION_STRS), 0); });
<* Non-wrapping overrun: last section (raw 40) ends 8 bytes past total_length. *>
fn char[] c_section_overrun() => patched(fn (char[] b) { add32(b, sec_entry(b, RAW_ID) + 12, 8); });
<* TYPE length 0 (its bytes become a nonzero gap, but the payload head check fires first). *>
fn char[] c_known_empty() => patched(fn (char[] b) { bundle::wr32(b, sec_entry(b, bundle::SECTION_TYPE) + 12, 0); });
fn char[] c_sub_id0() => patched(fn (char[] b) { bundle::wr16(b, sub_entry(b, bundle::SECTION_META, META_KV), 0); });
fn char[] c_rec_zero() => patched(fn (char[] b) { bundle::wr16(b, sub_entry(b, bundle::SECTION_META, META_KV) + 2, 0); });
fn char[] c_count0() => patched(fn (char[] b) { bundle::wr32(b, bundle::OFF_SECTION_COUNT, 0); });
fn char[] c_dup_section() => patched(fn (char[] b) { bundle::wr32(b, 64 + 16, bundle::rd32(b, 64)); });
fn char[] c_section_flag() => patched(fn (char[] b) { bundle::wr32(b, sec_entry(b, RAW_ID) + 4, 2); });
fn char[] c_unknown_required() => patched(fn (char[] b) { bundle::wr32(b, sec_entry(b, RAW_ID) + 4, bundle::SECTION_REQUIRED); });
fn char[] c_known_unflagged() => patched(fn (char[] b) { bundle::wr32(b, sec_entry(b, bundle::SECTION_STRS) + 4, 0); });

<* CRC: one string byte changed, CRC not restamped ("hello" → "hellp" stays valid UTF-8). *>
fn char[] c_crc()
{
	char[] b = make_basic();
	usz at = sec_off(b, bundle::SECTION_STRS);
	usz bytes_at = at + bundle::rd32(b, sub_entry(b, bundle::SECTION_STRS, bundle::SUB_STRS_BYTES) + 8);
	foreach (i, c : b[bytes_at..])
	{
		if (c == 'o')
		{
			b[bytes_at + (usz)i] = 'p';
			break;
		}
	}
	return b;
}

// Raw section 40 = 8 zero bytes then 8 × 0xCD, last in the file. Its edits keep everything else valid,
// so with the target check disabled the bundle loads (outcome changes → red).
fn char[] c_misalign() => patched(fn (char[] b) { usz e = sec_entry(b, RAW_ID); add32(b, e + 8, 4); add32(b, e + 12, -4); });
fn char[] c_overlap() => patched(fn (char[] b) { usz e = sec_entry(b, RAW_ID); add32(b, e + 8, -8); add32(b, e + 12, 8); });
fn char[] c_len_wrap() => patched(fn (char[] b) { bundle::wr32(b, sec_entry(b, RAW_ID) + 12, 0xFFFF_FFFF); });
fn char[] c_u32_wrap() => patched(fn (char[] b) { usz e = sec_entry(b, RAW_ID); bundle::wr32(b, e + 8, 0xFFFF_FFF8); bundle::wr32(b, e + 12, 0x10); });
fn char[] c_gap() => patched(fn (char[] b) { usz e = sec_entry(b, RAW_ID); add32(b, e + 8, 16); add32(b, e + 12, -16); });
fn char[] c_tail_gap() => patched(fn (char[] b) { add32(b, sec_entry(b, RAW_ID) + 12, -8); });

fn char[] c_short_payload()
{
	SectionSpec[1] secs;
	char[4] four;
	secs[0] = { .id = bundle::SECTION_META, .raw = true, .payload = &four };
	ContainerSpec spec = { .sections = &secs };
	return bundle::write_container(&spec, mem)!!;
}

fn char[] c_header_cap()
{
	char[] b = make_basic();
	defer free_bytes(b);
	return with_header_size(b, bundle::MAX_HEADER_SIZE - 64 + 8);
}

fn char[] c_header_tail()
{
	char[] b = make_basic();
	defer free_bytes(b);
	char[] h = with_header_size(b, 8);
	h[64] = 1;
	bundle::restamp_crc(h);
	return h;
}

fn char[] c_count33() => make_raw_sections(33);
<* 17 subtables cannot be expressed through SectionSpec (16 inline): raw META payload with 17 empty entries. *>
fn char[] c_subs17()
{
	char[8 + 17 * 16] p;
	bundle::wr32(&p, 0, 17);
	for (uint i = 0; i < 17; i++)
	{
		usz e = 8 + (usz)i * 16;
		bundle::wr16(&p, e, (ushort)(i + 1));
		bundle::wr16(&p, e + 2, i == 0 ? 8 : 1);
		bundle::wr32(&p, e + 8, (uint)p.len);
	}
	SectionSpec[1] secs;
	secs[0] = { .id = bundle::SECTION_META, .raw = true, .payload = &p };
	ContainerSpec spec = { .sections = &secs };
	return bundle::write_container(&spec, mem)!!;
}

// META: KV (sub 1, 2 records) then unknown sub 7 (16 bytes: 8 zero then 8 × 0xAB), last in META.
fn char[] c_payload_reserved() => patched(fn (char[] b) { bundle::wr32(b, sec_off(b, bundle::SECTION_META) + 4, 1); });
fn char[] c_sub_reserved() => patched(fn (char[] b) { bundle::wr32(b, sub_entry(b, bundle::SECTION_META, META_EXTRA) + 12, 1); });
fn char[] c_dup_sub() => patched(fn (char[] b) { bundle::wr16(b, sub_entry(b, bundle::SECTION_META, META_EXTRA), META_KV); });
fn char[] c_sub_misalign() => patched(fn (char[] b) { usz e = sub_entry(b, bundle::SECTION_META, META_EXTRA); add32(b, e + 8, 4); add32(b, e + 4, -4); });
fn char[] c_sub_overlap() => patched(fn (char[] b) { usz e = sub_entry(b, bundle::SECTION_META, META_EXTRA); add32(b, e + 8, -8); add32(b, e + 4, 8); });
fn char[] c_sub_gap() => patched(fn (char[] b) { usz e = sub_entry(b, bundle::SECTION_META, META_EXTRA); add32(b, e + 8, 16); add32(b, e + 4, -16); });
fn char[] c_sub_tail_gap() => patched(fn (char[] b) { add32(b, sub_entry(b, bundle::SECTION_META, META_EXTRA) + 4, -8); });
<* u32 count × rec_size wraps (0x2000_0001 × 8 = 8 mod 2^32); u64 math sees it past the section. *>
fn char[] c_count_size() => patched(fn (char[] b) { bundle::wr32(b, sub_entry(b, bundle::SECTION_META, META_EXTRA) + 4, 0x2000_0001); bundle::wr16(b, sub_entry(b, bundle::SECTION_META, META_EXTRA) + 2, 8); });
fn char[] c_rec_small() => patched(fn (char[] b) { usz e = sub_entry(b, bundle::SECTION_META, META_KV); bundle::wr16(b, e + 2, 4); bundle::wr32(b, e + 4, 4); });

fn char[] c_blob_rec()
{
	return make_strs({ 0, 0, 2, 4 }, "abcd", 2);
}

fn char[] c_record_tail()
{
	char[] b = make_basic_with({ .offs_rec = 4, .kv_rec = 16 });
	usz e = sub_entry(b, bundle::SECTION_META, META_KV);
	usz rec0 = sec_off(b, bundle::SECTION_META) + bundle::rd32(b, e + 8);
	b[rec0 + 16 + 12] = 1;   // record 1, byte 12 (unknown tail)
	bundle::restamp_crc(b);
	return b;
}

fn char[] c_oversize()
{
	char[] at_cap = make_exact((usz)bundle::MAX_BUNDLE_BYTES);
	defer free_bytes(at_cap);
	return grow_zero(at_cap, 1);
}
