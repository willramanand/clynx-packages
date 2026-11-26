// Ptah framework bundle container: header, section table, subtable directories; writer + staged reader.
// Load stages 1-4 of docs/architecture/framework-bundle.md §Load validation (TRUST BOUNDARY).
// Every check is explicit code (never an assert/contract) and each has a CheckId for the mutation build.
// Framework layer (R1): std only.
module fw::bundle;

// ---- Writer specs ---------------------------------------------------------

<* One subtable to write: `data.len` must equal count × rec_size. *>
struct SubtableSpec
{
	ushort sub_id;
	ushort rec_size;
	uint count;
	char[] data;
}

<* One section to write. `raw` = write `payload` verbatim (unknown / future sections, fixtures). *>
struct SectionSpec
{
	uint id;
	uint flags;
	bool raw;
	char[] payload;
	uint sub_count;
	SubtableSpec[MAX_SUBTABLES] subs;
}

struct ContainerSpec
{
	ushort format_minor;
	ushort isa_minor;
	ulong required_features;
	ulong optional_features;
	uint kind;              // 0 → KIND_APP
	SectionSpec[] sections;
}

<*
 Deterministic writer: sections sorted by id, subtables by sub_id, each 8-aligned with zero padding; file padded to 8;
 CRC stamped last. Same spec → same bytes. Rejects duplicate ids and data/count mismatches. Does not enforce caps
 (the reader does; FW-C runs the reader over its own output). Free the result with alloc::free(allocator, bytes.ptr).
*>
fn char[]? write_container(ContainerSpec* spec, Allocator allocator)
{
	usz n = spec.sections.len;
	if (n == 0) return WRITE_INVALID_SPEC~;  // section_count must be >= 1
	if (n > uint::max / SECTION_ENTRY_SIZE) return WRITE_TOO_LARGE~;
	uint[] order = alloc_u32(allocator, n)!;
	defer free_slice(allocator, order);
	for (uint i = 0; i < n; i++) order[i] = i;
	// Insertion sort by id (n is small); duplicates rejected.
	for (usz i = 1; i < n; i++)
	{
		uint v = order[i];
		usz j = i;
		while (j > 0 && spec.sections[order[j - 1]].id > spec.sections[v].id)
		{
			order[j] = order[j - 1];
			j--;
		}
		order[j] = v;
	}
	for (usz i = 1; i < n; i++)
	{
		if (spec.sections[order[i]].id == spec.sections[order[i - 1]].id) return WRITE_INVALID_SPEC~;
	}

	ByteBuf out;
	out.init(allocator);
	defer catch out.free();
	out.zeros(HEADER_SIZE);
	usz table_at = out.len;
	out.zeros(n * SECTION_ENTRY_SIZE);
	for (usz i = 0; i < n; i++)
	{
		SectionSpec* s = &spec.sections[order[i]];
		out.align(ALIGN);
		usz start = out.len;
		if (s.raw)
		{
			out.put(s.payload);
		}
		else
		{
			write_payload(&out, s)!;
		}
		if (out.oom) return WRITE_OUT_OF_MEMORY~;
		usz length = out.len - start;
		if (start > uint::max || length > uint::max) return WRITE_TOO_LARGE~;
		char[] v = out.view();
		usz e = table_at + i * SECTION_ENTRY_SIZE;
		wr32(v, e, s.id);
		wr32(v, e + 4, s.flags);
		wr32(v, e + 8, (uint)start);
		wr32(v, e + 12, (uint)length);
	}
	out.align(ALIGN);
	if (out.oom) return WRITE_OUT_OF_MEMORY~;
	char[] v = out.view();
	v[0:8] = MAGIC[..];
	wr16(v, OFF_FORMAT_MAJOR, FORMAT_MAJOR);
	wr16(v, OFF_FORMAT_MINOR, spec.format_minor);
	wr16(v, OFF_ISA_MAJOR, ISA_MAJOR);
	wr16(v, OFF_ISA_MINOR, spec.isa_minor);
	wr32(v, OFF_HEADER_SIZE, (uint)HEADER_SIZE);
	wr32(v, OFF_SECTION_COUNT, (uint)n);
	wr64(v, OFF_TOTAL_LENGTH, (ulong)v.len);
	wr64(v, OFF_REQUIRED_FEATURES, spec.required_features);
	wr64(v, OFF_OPTIONAL_FEATURES, spec.optional_features);
	wr32(v, OFF_KIND, spec.kind ? spec.kind : KIND_APP);
	restamp_crc(v);
	return out.take();
}

fn void? write_payload(ByteBuf* out, SectionSpec* s) @private
{
	uint m = s.sub_count;
	if (m > MAX_SUBTABLES) return WRITE_INVALID_SPEC~;
	ushort[MAX_SUBTABLES] order_ids;
	usz[MAX_SUBTABLES] order;
	for (usz i = 0; i < m; i++)
	{
		SubtableSpec* t = &s.subs[i];
		ulong span;
		if (!mul_u64(t.count, t.rec_size, &span) || span != t.data.len) return WRITE_INVALID_SPEC~;
		usz j = i;
		while (j > 0 && order_ids[j - 1] > t.sub_id)
		{
			order[j] = order[j - 1];
			order_ids[j] = order_ids[j - 1];
			j--;
		}
		order[j] = i;
		order_ids[j] = t.sub_id;
	}
	for (usz i = 1; i < m; i++) if (order_ids[i] == order_ids[i - 1]) return WRITE_INVALID_SPEC~;
	usz base = out.len;
	out.u32(m);
	out.u32(0);
	usz dir = out.len;
	out.zeros((usz)m * SUBTABLE_ENTRY_SIZE);
	for (usz i = 0; i < m; i++)
	{
		SubtableSpec* t = &s.subs[order[i]];
		out.align(ALIGN);
		usz rel = out.len - base;
		out.put(t.data);
		if (out.oom) return WRITE_OUT_OF_MEMORY~;
		if (rel > uint::max) return WRITE_TOO_LARGE~;
		char[] v = out.view();
		usz e = dir + i * SUBTABLE_ENTRY_SIZE;
		wr16(v, e, t.sub_id);
		wr16(v, e + 2, t.rec_size);
		wr32(v, e + 4, t.count);
		wr32(v, e + 8, (uint)rel);
	}
}

// ---- Reader views ---------------------------------------------------------

<* Validated subtable: `data` = count × rec_size bytes inside the bundle copy. Empty view when absent. *>
struct SubtableView
{
	ushort sub_id;
	ushort rec_size;
	ushort known_size;      // 0 = subtable unknown to this reader (skipped)
	uint count;
	uint offset;            // section-relative
	char[] data;
}

<* Record i (rec_size bytes; read only the reader's known_size prefix, the tail is proven zero). *>
fn char[] SubtableView.record(&self, uint i) => self.data[(usz)i * self.rec_size:self.rec_size];

struct SectionView
{
	uint id;
	uint flags;
	uint offset;
	uint length;
	bool parsed;            // false: unknown optional section, payload never read
	uint sub_count;
	SubtableView[MAX_SUBTABLES] subs;
}

<* Subtable by id; an empty view (count 0) when absent. *>
fn SubtableView SectionView.sub(&self, ushort sub_id)
{
	for (uint i = 0; i < self.sub_count; i++)
	{
		if (self.subs[i].sub_id == sub_id) return self.subs[i];
	}
	return { .sub_id = sub_id };
}

struct Header
{
	ushort format_major;
	ushort format_minor;
	ushort isa_major;
	ushort isa_minor;
	uint header_size;
	uint section_count;
	ulong total_length;
	ulong required_features;
	ulong optional_features;
	uint kind;
	uint crc32;
	ulong reserved;
}

<* A loaded container. Owns `bytes` (the copy); all views point into it. Release with free(). *>
struct Container
{
	Allocator alloc;
	char[] bytes;
	Header header;
	uint section_count;
	SectionView[MAX_SECTIONS] sections;
	StringTable strings;
	ConstTable consts;
}

fn void Container.free(&self)
{
	if (self.bytes.len) alloc::free(self.alloc, self.bytes.ptr);
	*self = {};
}

<* Section by id, or null when absent / not parsed. *>
fn SectionView* Container.section(&self, uint id)
{
	for (uint i = 0; i < self.section_count; i++)
	{
		if (self.sections[i].id == id) return self.sections[i].parsed ? &self.sections[i] : null;
	}
	return null;
}

// ---- Reader ---------------------------------------------------------------

<*
 Load stages 1-4: size cap before any allocation, copy, then validate the copy (header + CRC + versions + features,
 section table, subtable directories, STRS, CNST). All-or-nothing: on failure nothing is kept and `out` is empty.
 `diag` receives the first failure (UI51xx + coordinates).
*>
fn LoadStatus read_container(char[] src, Allocator allocator, Container* out, Diag* diag)
{
	*out = {};
	diag.clear();
	// Stage 1: size before alloc.
	if (active(SIZE_CAP) && (ulong)src.len > MAX_BUNDLE_BYTES)
	{
		return diag.fail(BUNDLE_INVALID, UI5100_SIZE, NONE, NONE, NONE, NONE, "bundle over 64 MiB");
	}
	if (src.len < HEADER_SIZE)
	{
		return diag.fail(BUNDLE_INVALID, UI5100_SIZE, NONE, NONE, NONE, NONE, "bundle shorter than header");
	}
	char*? copy = alloc::malloc_try(allocator, src.len);
	if (catch copy)
	{
		return diag.fail(OUT_OF_MEMORY, UI5199_OUT_OF_MEMORY, NONE, NONE, NONE, NONE, "out of memory copying bundle");
	}
	char[] bytes = copy[:src.len];
	bytes[..] = src[..];
	out.alloc = allocator;
	out.bytes = bytes;
	LoadStatus st = validate(out, diag);
	if (st != OK)
	{
		out.free();
		return st;
	}
	return OK;
}

fn LoadStatus validate(Container* c, Diag* d) @private
{
	LoadStatus st = validate_header(c, d);
	if (st != OK) return st;
	st = validate_table(c, d);
	if (st != OK) return st;
	st = decode_strings(c.section(SECTION_STRS), &c.strings, d);
	if (st != OK) return st;
	return decode_constants(c.section(SECTION_CNST), &c.consts, d);
}

// Stage 2: header, CRC, versions, features.
fn LoadStatus validate_header(Container* c, Diag* d) @private
{
	char[] b = c.bytes;
	Header* h = &c.header;
	if (active(MAGIC) && b[0:8] != MAGIC[..])
	{
		return d.fail(BUNDLE_INVALID, UI5101_MAGIC, NONE, NONE, NONE, 0, "bad magic");
	}
	h.format_major = rd16(b, OFF_FORMAT_MAJOR);
	h.format_minor = rd16(b, OFF_FORMAT_MINOR);
	h.isa_major = rd16(b, OFF_ISA_MAJOR);
	h.isa_minor = rd16(b, OFF_ISA_MINOR);
	h.header_size = rd32(b, OFF_HEADER_SIZE);
	h.section_count = rd32(b, OFF_SECTION_COUNT);
	h.total_length = rd64(b, OFF_TOTAL_LENGTH);
	h.required_features = rd64(b, OFF_REQUIRED_FEATURES);
	h.optional_features = rd64(b, OFF_OPTIONAL_FEATURES);
	h.kind = rd32(b, OFF_KIND);
	h.crc32 = rd32(b, OFF_CRC32);
	h.reserved = rd64(b, OFF_RESERVED);
	// Major first: a different major may lay out everything else differently.
	if (active(FORMAT_MAJOR) && h.format_major != FORMAT_MAJOR)
	{
		return d.fail(UNSUPPORTED, UI5102_FORMAT_VERSION, NONE, NONE, NONE, OFF_FORMAT_MAJOR, "unsupported format major");
	}
	if (active(TOTAL_LENGTH) && h.total_length != (ulong)b.len)
	{
		return d.fail(BUNDLE_INVALID, UI5105_TOTAL_LENGTH, NONE, NONE, NONE, OFF_TOTAL_LENGTH, "total_length != byte count");
	}
	if (active(CRC) && bundle_crc(b) != h.crc32)
	{
		return d.fail(BUNDLE_INVALID, UI5108_CRC, NONE, NONE, NONE, OFF_CRC32, "crc32 mismatch");
	}
	if (active(FORMAT_MINOR) && h.format_minor > FORMAT_MINOR)
	{
		return d.fail(UNSUPPORTED, UI5102_FORMAT_VERSION, NONE, NONE, NONE, OFF_FORMAT_MINOR, "format minor newer than reader");
	}
	if (active(ISA_VERSION) && (h.isa_major != ISA_MAJOR || h.isa_minor > ISA_MINOR))
	{
		return d.fail(UNSUPPORTED, UI5103_ISA_VERSION, NONE, NONE, NONE, h.isa_major != ISA_MAJOR ? OFF_ISA_MAJOR : OFF_ISA_MINOR,
			"unsupported isa version");
	}
	if (active(REQUIRED_FEATURES) && (h.required_features & ~KNOWN_REQUIRED_FEATURES))
	{
		return d.fail(UNSUPPORTED, UI5106_FEATURES, NONE, NONE, NONE, OFF_REQUIRED_FEATURES, "unknown required feature");
	}
	if (active(KIND) && h.kind != KIND_APP)
	{
		return d.fail(UNSUPPORTED, UI5107_KIND, NONE, NONE, NONE, OFF_KIND, "unsupported bundle kind");
	}
	if (active(RESERVED) && h.reserved)
	{
		return d.fail(UNSUPPORTED, UI5104_HEADER, NONE, NONE, NONE, OFF_RESERVED, "reserved header field nonzero");
	}
	if (active(HEADER_SIZE) && (h.header_size < HEADER_SIZE || h.header_size > MAX_HEADER_SIZE ||
		!is_aligned(h.header_size, ALIGN) || (ulong)h.header_size > (ulong)b.len))
	{
		return d.fail(BUNDLE_INVALID, UI5104_HEADER, NONE, NONE, NONE, OFF_HEADER_SIZE, "bad header_size");
	}
	if (active(HEADER_TAIL) && h.header_size > HEADER_SIZE && (ulong)h.header_size <= (ulong)b.len &&
		!all_zero(b[HEADER_SIZE..(usz)h.header_size - 1]))
	{
		return d.fail(UNSUPPORTED, UI5104_HEADER, NONE, NONE, NONE, (uint)HEADER_SIZE, "unknown header bytes nonzero");
	}
	if (active(SECTION_COUNT) && (h.section_count == 0 || h.section_count > MAX_SECTIONS))
	{
		return d.fail(BUNDLE_INVALID, UI5110_SECTION_TABLE, NONE, NONE, NONE, OFF_SECTION_COUNT, "section_count out of 1..32");
	}
	return OK;
}

// Stage 3: section table + subtable directories.
fn LoadStatus validate_table(Container* c, Diag* d) @private
{
	char[] b = c.bytes;
	ulong total = b.len;
	uint n = c.header.section_count;
	ulong table_end;
	if (!add_u64(c.header.header_size, (ulong)n * SECTION_ENTRY_SIZE, &table_end) || table_end > total)
	{
		return d.fail(BUNDLE_INVALID, UI5110_SECTION_TABLE, NONE, NONE, NONE, NONE, "section table past end");
	}
	ulong cursor = table_end;
	uint prev_id = 0;
	for (uint i = 0; i < n; i++)
	{
		usz e = (usz)c.header.header_size + (usz)i * SECTION_ENTRY_SIZE;
		uint id = rd32(b, e);
		uint flags = rd32(b, e + 4);
		uint off = rd32(b, e + 8);
		uint len = rd32(b, e + 12);
		if (active(SECTION_ORDER) && (id == 0 || id <= prev_id))
		{
			return d.fail(BUNDLE_INVALID, UI5110_SECTION_TABLE, id, NONE, i, 0, "section ids not sorted, unique, nonzero");
		}
		prev_id = id;
		if (active(SECTION_FLAGS) && (flags & ~KNOWN_SECTION_FLAGS))
		{
			return d.fail(UNSUPPORTED, UI5110_SECTION_TABLE, id, NONE, i, 4, "unknown section flag");
		}
		if (active(SECTION_ALIGN) && !is_aligned(off, ALIGN))
		{
			return d.fail(BUNDLE_INVALID, UI5111_SECTION_RANGE, id, NONE, i, 8, "section offset not 8-aligned");
		}
		if (active(SECTION_OVERLAP) && (ulong)off < cursor)
		{
			return d.fail(BUNDLE_INVALID, UI5111_SECTION_RANGE, id, NONE, i, 8, "section overlaps table or previous section");
		}
		ulong end;
		if (active(SECTION_RANGE) && (!add_u64(off, len, &end) || end > total))
		{
			return d.fail(BUNDLE_INVALID, UI5111_SECTION_RANGE, id, NONE, i, 12, "section past end");
		}
		end = (ulong)off + len;
		if (active(SECTION_GAP) && off > cursor && off <= total && !all_zero(b[(usz)cursor..(usz)off - 1]))
		{
			return d.fail(BUNDLE_INVALID, UI5112_GAP, id, NONE, i, NONE, "nonzero gap before section");
		}
		bool known = is_known_section(id);
		if (active(UNKNOWN_REQUIRED) && !known && (flags & SECTION_REQUIRED))
		{
			return d.fail(UNSUPPORTED, UI5113_UNKNOWN_REQUIRED, id, NONE, i, 4, "unknown required section");
		}
		if (active(KNOWN_REQUIRED_FLAG) && known && section_required_by_default(id) && !(flags & SECTION_REQUIRED))
		{
			return d.fail(BUNDLE_INVALID, UI5110_SECTION_TABLE, id, NONE, i, 4, "required section without REQUIRED flag");
		}
		if (c.section_count == MAX_SECTIONS) continue;  // only with SECTION_COUNT disabled (mutation build)
		SectionView* s = &c.sections[c.section_count++];
		*s = { .id = id, .flags = flags, .offset = off, .length = len };
		if (known && end <= total)
		{
			LoadStatus st = validate_payload(b[(usz)off:(usz)len], s, d);
			if (st != OK) return st;
			s.parsed = true;
		}
		if (end > cursor) cursor = end;
	}
	if (active(SECTION_GAP) && cursor < total && !all_zero(b[(usz)cursor..]))
	{
		return d.fail(BUNDLE_INVALID, UI5112_GAP, NONE, NONE, NONE, NONE, "nonzero bytes after last section");
	}
	return OK;
}

fn LoadStatus validate_payload(char[] p, SectionView* s, Diag* d) @private
{
	uint id = s.id;
	if (active(PAYLOAD_HEAD) && p.len < SECTION_PAYLOAD_HEAD)
	{
		return d.fail(BUNDLE_INVALID, UI5114_SUBTABLE_DIR, id, NONE, NONE, NONE, "section shorter than payload head");
	}
	if (p.len < SECTION_PAYLOAD_HEAD) return OK;
	uint m = rd32(p, 0);
	if (active(SUB_COUNT) && m > MAX_SUBTABLES)
	{
		return d.fail(BUNDLE_INVALID, UI5130_CAP, id, NONE, NONE, 0, "subtable count over 16");
	}
	if (m > MAX_SUBTABLES) return OK;
	if (active(SUB_RESERVED) && rd32(p, 4))
	{
		return d.fail(UNSUPPORTED, UI5114_SUBTABLE_DIR, id, NONE, NONE, 4, "reserved payload field nonzero");
	}
	ulong cursor = SECTION_PAYLOAD_HEAD + (ulong)m * SUBTABLE_ENTRY_SIZE;
	if (active(SUB_RANGE) && cursor > p.len)
	{
		return d.fail(BUNDLE_INVALID, UI5114_SUBTABLE_DIR, id, NONE, NONE, 0, "subtable directory past section end");
	}
	if (cursor > p.len) return OK;
	uint prev = 0;
	for (uint i = 0; i < m; i++)
	{
		usz e = SECTION_PAYLOAD_HEAD + (usz)i * SUBTABLE_ENTRY_SIZE;
		ushort sub = rd16(p, e);
		ushort rec = rd16(p, e + 2);
		uint count = rd32(p, e + 4);
		uint off = rd32(p, e + 8);
		if (active(SUB_RESERVED) && rd32(p, e + 12))
		{
			return d.fail(UNSUPPORTED, UI5114_SUBTABLE_DIR, id, sub, i, 12, "reserved subtable field nonzero");
		}
		if (active(SUB_ORDER) && (sub == 0 || sub <= prev))
		{
			return d.fail(BUNDLE_INVALID, UI5114_SUBTABLE_DIR, id, sub, i, 0, "subtable ids not sorted, unique, nonzero");
		}
		prev = sub;
		if (active(SUB_REC_ZERO) && rec == 0)
		{
			return d.fail(BUNDLE_INVALID, UI5117_RECORD_SIZE, id, sub, i, 2, "subtable record size zero");
		}
		if (active(SUB_ALIGN) && !is_aligned(off, ALIGN))
		{
			return d.fail(BUNDLE_INVALID, UI5115_SUBTABLE_RANGE, id, sub, i, 8, "subtable offset not 8-aligned");
		}
		if (active(SUB_OVERLAP) && (ulong)off < cursor)
		{
			return d.fail(BUNDLE_INVALID, UI5115_SUBTABLE_RANGE, id, sub, i, 8, "subtable overlaps directory or previous subtable");
		}
		ulong span;
		ulong end;
		if (active(SUB_RANGE) && (!mul_u64(count, rec, &span) || !add_u64(off, span, &end) || end > p.len))
		{
			return d.fail(BUNDLE_INVALID, UI5115_SUBTABLE_RANGE, id, sub, i, 4, "subtable count x rec_size past section end");
		}
		span = (ulong)count * rec;
		end = (ulong)off + span;
		if (active(SUB_GAP) && off > cursor && off <= p.len && !all_zero(p[(usz)cursor..(usz)off - 1]))
		{
			return d.fail(BUNDLE_INVALID, UI5112_GAP, id, sub, i, NONE, "nonzero gap before subtable");
		}
		bool blob;
		ushort known = known_record_size(id, sub, &blob);
		SubtableView* v = &s.subs[s.sub_count++];
		*v = { .sub_id = sub, .rec_size = rec, .known_size = known, .count = count, .offset = off };
		if (end <= p.len) v.data = p[(usz)off:(usz)span];
		if (known)
		{
			if (active(RECORD_SIZE) && (rec < known || (blob && rec != 1)))
			{
				return d.fail(BUNDLE_INVALID, UI5117_RECORD_SIZE, id, sub, NONE, 2, "record size below known size");
			}
			if (rec > known && v.data.len)
			{
				for (uint r = 0; r < count; r++)
				{
					char[] tail = v.record(r)[known..];
					if (active(RECORD_TAIL) && !all_zero(tail))
					{
						return d.fail(UNSUPPORTED, UI5116_RECORD_TAIL, id, sub, r, known, "unknown record tail nonzero");
					}
				}
			}
		}
		if (end > cursor) cursor = end;
	}
	if (active(SUB_GAP) && cursor < p.len && !all_zero(p[(usz)cursor..]))
	{
		return d.fail(BUNDLE_INVALID, UI5112_GAP, id, NONE, NONE, NONE, "nonzero bytes after last subtable");
	}
	return OK;
}
