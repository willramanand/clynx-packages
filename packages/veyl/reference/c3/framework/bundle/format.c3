// Ptah framework bundle (.uib) format: constants, caps, statuses, diagnostics.
// Layout and rules: docs/architecture/framework-bundle.md §Container, §Load validation, §Caps.
// Framework layer (R1): imports std only, never an engine module.
module fw::bundle;

// ---- Container constants -------------------------------------------------

const char[8] MAGIC = { 0x89, 'P', 'T', 'B', 0x0D, 0x0A, 0x1A, 0x0A };
const usz HEADER_SIZE = 64;           // fixed 1.0 header bytes; header_size may be larger (zero tail)
const usz SECTION_ENTRY_SIZE = 16;    // {u32 id, u32 flags, u32 offset, u32 length}
const usz SECTION_PAYLOAD_HEAD = 8;   // {u32 sub_count, u32 0}
const usz SUBTABLE_ENTRY_SIZE = 16;   // {u16 sub_id, u16 rec_size, u32 count, u32 offset, u32 0}
const usz ALIGN = 8;
const uint NONE = 0xFFFF_FFFF;

// Header field offsets.
const usz OFF_FORMAT_MAJOR = 8;
const usz OFF_FORMAT_MINOR = 10;
const usz OFF_ISA_MAJOR = 12;
const usz OFF_ISA_MINOR = 14;
const usz OFF_HEADER_SIZE = 16;
const usz OFF_SECTION_COUNT = 20;
const usz OFF_TOTAL_LENGTH = 24;
const usz OFF_REQUIRED_FEATURES = 32;
const usz OFF_OPTIONAL_FEATURES = 40;
const usz OFF_KIND = 48;
const usz OFF_CRC32 = 52;
const usz OFF_RESERVED = 56;

// Versions this reader/writer speaks. A reader supports exactly one major.
const ushort FORMAT_MAJOR = 1;
const ushort FORMAT_MINOR = 0;
const ushort ISA_MAJOR = 1;
const ushort ISA_MINOR = 0;

const uint KIND_APP = 1;

// Section flags.
const uint SECTION_REQUIRED = 1;
const uint KNOWN_SECTION_FLAGS = SECTION_REQUIRED;

// Feature-bit registry (§Versioning): bits are never reused. None defined in 1.0.
const ulong KNOWN_REQUIRED_FEATURES = 0;
const ulong KNOWN_OPTIONAL_FEATURES = 0;

// ---- Section ids (§Sections) --------------------------------------------

const uint SECTION_STRS = 1;
const uint SECTION_CNST = 2;
const uint SECTION_TYPE = 3;
const uint SECTION_COMP = 4;
const uint SECTION_SLOT = 5;
const uint SECTION_EVNT = 6;
const uint SECTION_CSLT = 7;
const uint SECTION_IMPT = 8;
const uint SECTION_TMPL = 9;
const uint SECTION_BIND = 10;
const uint SECTION_CODE = 11;
const uint SECTION_ONEV = 12;
const uint SECTION_STYL = 13;
const uint SECTION_TOKN = 14;
const uint SECTION_THEM = 15;
const uint SECTION_ASST = 16;
const uint SECTION_A11Y = 17;
const uint SECTION_SMAP = 18;
const uint SECTION_META = 19;
const uint SECTION_LAST_KNOWN = SECTION_META;

// Subtable ids: 1-based, in the order §Sections lists them.
const ushort SUB_STRS_OFFS = 1;
const ushort SUB_STRS_BYTES = 2;
const ushort SUB_CNST_I64 = 1;
const ushort SUB_CNST_F64 = 2;

<* Known subtable: record size the 1.0 reader understands. `blob` = byte array (rec_size must be exactly 1). *>
struct KnownSubtable
{
	uint section;
	ushort sub;
	ushort size;
	bool blob;
}

const KnownSubtable[*] KNOWN_SUBTABLES = {
	{ SECTION_STRS, 1, 4, false }, { SECTION_STRS, 2, 1, true },
	{ SECTION_CNST, 1, 8, false }, { SECTION_CNST, 2, 8, false },
	{ SECTION_TYPE, 1, 12, false }, { SECTION_TYPE, 2, 8, false },
	{ SECTION_COMP, 1, 64, false },
	{ SECTION_SLOT, 1, 24, false },
	{ SECTION_EVNT, 1, 12, false }, { SECTION_EVNT, 2, 8, false },
	{ SECTION_CSLT, 1, 8, false },
	{ SECTION_IMPT, 1, 16, false },
	{ SECTION_TMPL, 1, 40, false }, { SECTION_TMPL, 2, 12, false },
	{ SECTION_BIND, 1, 16, false },
	{ SECTION_CODE, 1, 24, false }, { SECTION_CODE, 2, 1, true },
	{ SECTION_ONEV, 1, 12, false },
	{ SECTION_STYL, 1, 24, false }, { SECTION_STYL, 2, 12, false }, { SECTION_STYL, 3, 12, false },
	{ SECTION_STYL, 4, 8, false }, { SECTION_STYL, 5, 32, false }, { SECTION_STYL, 6, 4, false },
	{ SECTION_TOKN, 1, 12, false },
	{ SECTION_THEM, 1, 12, false }, { SECTION_THEM, 2, 16, false }, { SECTION_THEM, 3, 4, false },
	{ SECTION_ASST, 1, 16, false },
	{ SECTION_A11Y, 1, 24, false },
	{ SECTION_SMAP, 1, 16, false }, { SECTION_SMAP, 2, 20, false }, { SECTION_SMAP, 3, 12, false },
	{ SECTION_META, 1, 8, false },
};

fn bool is_known_section(uint id) => id >= SECTION_STRS && id <= SECTION_LAST_KNOWN;

<* REQUIRED flag the 1.0 writer sets: sections 1-6 and 9-15 (§Sections). *>
fn bool section_required_by_default(uint id) => (id >= 1 && id <= 6) || (id >= 9 && id <= 15);

<* Known record size for (section, sub), or 0 when the reader does not know the subtable. *>
fn ushort known_record_size(uint section, ushort sub, bool* blob)
{
	foreach (k : KNOWN_SUBTABLES)
	{
		if (k.section == section && k.sub == sub)
		{
			*blob = k.blob;
			return k.size;
		}
	}
	*blob = false;
	return 0;
}

// ---- Caps (§Caps; container + STRS/CNST owned by step 1) -----------------

const ulong MAX_BUNDLE_BYTES = 64 * 1024 * 1024;
const uint MAX_HEADER_SIZE = 4096;    // step 1 cap: header growth room for later minors
const uint MAX_SECTIONS = 32;
const uint MAX_SUBTABLES = 16;
const uint MAX_STRINGS = 262_144;
const ulong MAX_STRING_BYTES = 16 * 1024 * 1024;
const uint MAX_ONE_STRING = 1024 * 1024;
const uint MAX_CONSTANTS = 65_536;    // I64 + F64 together (u16 operand)
const uint MAX_COMPONENTS = 4096;
const uint MAX_SLOTS_PER_COMPONENT = 16_384;
const uint MAX_SLOTS = 262_144;
const uint MAX_EVENTS_PER_COMPONENT = 1024;
const uint MAX_ARGS_PER_EVENT = 16;
const uint MAX_RECORDS = 4096;
const uint MAX_FIELDS_PER_RECORD = 256;
const uint MAX_CONTENT_SLOTS_PER_COMPONENT = 64;
const uint MAX_IMPORTS = 256;
const uint MAX_SITES_PER_COMPONENT = 65_536;
const uint MAX_TEMPLATE_DEPTH = 64;
const uint MAX_EACH_NESTING = 8;
const uint MAX_ATTRS_PER_SITE = 256;
const uint MAX_BINDINGS = 1_048_576;
const uint MAX_CODE_DESCS = 1_048_576;
const ulong MAX_CODE_BYTES = 16 * 1024 * 1024;
const uint MAX_CODE_INSTRS = 4096;
const uint MAX_CODE_ONE_BYTES = 32 * 1024;
const uint MAX_CODE_STACK = 64;
const uint MAX_HANDLER_EFFECTS = 32;
const uint MAX_STATIC_MOUNT_NODES = 100_000;
const uint MAX_REFINEMENT_OPS = 128;
const uint MAX_STYLE_ENTRIES = 32;
const uint MAX_STYLE_CONDS = 32;
const uint MAX_TRANSITIONS = 8;
const uint MAX_SHADOWS = 4;
const uint MAX_GRADIENT_STOPS = 16;
const uint MAX_BACKGROUND_LAYERS = 8;
const uint MAX_GRID_TRACKS = 16;
const uint MAX_TOKENS = 8192;
const uint MAX_THEMES = 64;
const uint MAX_THEME_VALUES = 1_048_576;
const uint MAX_ASSETS = 16_384;
const uint MAX_ASSET_NAME_BYTES = 256;
const uint MAX_SMAP_FILES = 4096;
const uint MAX_SMAP_RANGES = 4_194_304;
const uint MAX_RUNTIME_STRING = 1024 * 1024;
const uint MAX_UPDATE_UNITS = 4_000_000;
const ulong MAX_ARENA_BYTES = 32 * 1024 * 1024;

// ---- Statuses ------------------------------------------------------------

<* Framework-local load status. FW-D maps these to the C ABI (-22 / -9 / -24). *>
enum LoadStatus : char
{
	OK,
	BUNDLE_INVALID,
	UNSUPPORTED,
	OUT_OF_MEMORY,
}

// ---- Diagnostics (UI51xx) ------------------------------------------------

const uint UI5100_SIZE = 5100;
const uint UI5101_MAGIC = 5101;
const uint UI5102_FORMAT_VERSION = 5102;
const uint UI5103_ISA_VERSION = 5103;
const uint UI5104_HEADER = 5104;
const uint UI5105_TOTAL_LENGTH = 5105;
const uint UI5106_FEATURES = 5106;
const uint UI5107_KIND = 5107;
const uint UI5108_CRC = 5108;
const uint UI5110_SECTION_TABLE = 5110;
const uint UI5111_SECTION_RANGE = 5111;
const uint UI5112_GAP = 5112;
const uint UI5113_UNKNOWN_REQUIRED = 5113;
const uint UI5114_SUBTABLE_DIR = 5114;
const uint UI5115_SUBTABLE_RANGE = 5115;
const uint UI5116_RECORD_TAIL = 5116;
const uint UI5117_RECORD_SIZE = 5117;
const uint UI5120_STRINGS = 5120;
const uint UI5121_UTF8 = 5121;
const uint UI5122_CONSTANT = 5122;
const uint UI5130_CAP = 5130;
// CODE verifier (step 3; framework-bundle.md §Clarifications 2026-11-13).
const uint UI5140_CODE_DESC = 5140;
const uint UI5141_OPCODE = 5141;
const uint UI5142_OPERAND = 5142;
const uint UI5143_JUMP = 5143;
const uint UI5144_STACK_TYPE = 5144;
const uint UI5145_STACK_CAP = 5145;
const uint UI5146_JOIN = 5146;
const uint UI5147_OP_KIND = 5147;
const uint UI5148_ROW_SCOPE = 5148;
const uint UI5149_RESULT = 5149;
const uint UI5150_CODE_SIZE = 5150;
const uint UI5151_FLOW = 5151;
const uint UI5152_FMT_SPEC = 5152;
const uint UI5153_TYPE_WORD = 5153;
const uint UI5154_EFFECTS = 5154;
const uint UI5199_OUT_OF_MEMORY = 5199;

const usz DIAG_TEXT_MAX = 160;

<*
 One load diagnostic. Coordinates are NONE when not applicable: `section` = section id, `sub` = subtable id,
 `record` = record index (or section-table entry index), `field` = byte offset inside the record or header.
 Text is ASCII only: control chars, non-ASCII bytes and backslash are escaped; never holds addresses.
*>
struct Diag
{
	LoadStatus status;
	uint code;
	uint section;
	uint sub;
	uint record;
	uint field;
	uint text_len;
	char[DIAG_TEXT_MAX] text;
}

fn String Diag.message(&self) => (String)self.text[:self.text_len];

fn void Diag.clear(&self)
{
	*self = {};
	self.section = NONE;
	self.sub = NONE;
	self.record = NONE;
	self.field = NONE;
}

<* Append raw ASCII the reader wrote itself (still sanitized: same path as untrusted bytes). *>
fn void Diag.put(&self, String s) => self.put_sanitized((char[])s);

<* Append untrusted bytes: printable ASCII stays, `\` → `\\`, everything else → `\xNN`. Bounded by DIAG_TEXT_MAX. *>
fn void Diag.put_sanitized(&self, char[] bytes)
{
	const char[16] HEX = "0123456789abcdef";
	foreach (c : bytes)
	{
		if (c == '\\')
		{
			if (!self.room(2)) return;
			self.text[self.text_len++] = '\\';
			self.text[self.text_len++] = '\\';
		}
		else if (c >= 0x20 && c < 0x7F)
		{
			if (!self.room(1)) return;
			self.text[self.text_len++] = c;
		}
		else
		{
			if (!self.room(4)) return;
			self.text[self.text_len++] = '\\';
			self.text[self.text_len++] = 'x';
			self.text[self.text_len++] = HEX[c >> 4];
			self.text[self.text_len++] = HEX[c & 15];
		}
	}
}

fn void Diag.put_u64(&self, ulong v)
{
	char[20] digits;
	usz n = 0;
	do
	{
		digits[n++] = (char)('0' + v % 10);
		v /= 10;
	} while (v);
	if (!self.room(n)) return;
	while (n) self.text[self.text_len++] = digits[--n];
}

fn bool Diag.room(&self, usz n) => (usz)self.text_len + n <= DIAG_TEXT_MAX;

<* Record a failure: sets status, code, coordinates and text `UI51xx <message>`. Returns the status. *>
fn LoadStatus Diag.fail(&self, LoadStatus status, uint code, uint section, uint sub, uint record, uint field, String message)
{
	self.clear();
	self.status = status;
	self.code = code;
	self.section = section;
	self.sub = sub;
	self.record = record;
	self.field = field;
	self.put("UI");
	self.put_u64(code);
	self.put(" ");
	self.put(message);
	return status;
}

// ---- Check ids + mutation hook ------------------------------------------

<*
 Every load check has an id. Build with `-D FW_BUNDLE_MUTATION` to disable one check at a time
 (tests/framework/bundle/main.c3 mutation mode): proves each corrupt fixture is caught by its own check.
 Without the feature, `active` folds to `true`.
*>
enum CheckId : char
{
	ALL_ON,
	SIZE_CAP,
	MAGIC,
	FORMAT_MAJOR,
	TOTAL_LENGTH,
	CRC,
	FORMAT_MINOR,
	ISA_VERSION,
	REQUIRED_FEATURES,
	KIND,
	RESERVED,
	HEADER_SIZE,
	HEADER_TAIL,
	SECTION_COUNT,
	SECTION_ORDER,
	SECTION_FLAGS,
	SECTION_ALIGN,
	SECTION_OVERLAP,
	SECTION_RANGE,
	SECTION_GAP,
	UNKNOWN_REQUIRED,
	KNOWN_REQUIRED_FLAG,
	PAYLOAD_HEAD,
	SUB_COUNT,
	SUB_ORDER,
	SUB_REC_ZERO,
	SUB_ALIGN,
	SUB_OVERLAP,
	SUB_RANGE,
	SUB_GAP,
	SUB_RESERVED,
	RECORD_SIZE,
	RECORD_TAIL,
	STRS_SHAPE,
	STRS_OFFSETS,
	STRING_COUNT_CAP,
	STRING_BYTES_CAP,
	ONE_STRING_CAP,
	UTF8,
	CONSTANT_CAP,
	CONSTANT_FINITE,
	// CODE verifier (step 3): one id per rule, so each fixture is shown red with its own rule off.
	CODE_DESC_CAP,
	CODE_DESC_RANGE,
	CODE_DESC_USER,
	CODE_DESC_KIND,
	CODE_DESC_FLAGS,
	CODE_DESC_COMP,
	CODE_DESC_WANT_KIND,
	CODE_DESC_WANT_RESULT,
	CODE_DESC_WANT_SCHEMA,
	CODE_DESC_SLICE,
	CODE_DESC_BYTES_CAP,
	CODE_DESC_INSTRS_CAP,
	CODE_DESC_STACK_CAP,
	CODE_DESC_SCOPE_CAP,
	CODE_DESC_SCOPE_ENV,
	CODE_DESC_HANDLER_RESULT,
	CODE_ARG_SCHEMA_EXPR,
	CODE_ARG_SCHEMA_VOCAB,
	CODE_ARG_SCHEMA_EVENT,
	CODE_INSTR_COUNT,
	CODE_OPCODE_UNKNOWN,
	CODE_OPCODE_ZERO,
	CODE_OPCODE_SINCE,
	CODE_OPERAND_TRUNC,
	CODE_OPERAND_BOOL,
	CODE_OPERAND_CONST,
	CODE_OPERAND_STRING,
	CODE_OPERAND_SLOT,
	CODE_OPERAND_FIELD,
	CODE_OPERAND_ARG,
	CODE_OPERAND_EVENT,
	CODE_EMIT_ARITY,
	CODE_OPERAND_BUILTIN,
	CODE_STORE_TARGET,
	CODE_JUMP_TARGET,
	CODE_STACK_UNDERFLOW,
	CODE_STACK_TYPE,
	CODE_LIST_USE,
	CODE_WRAP_OPTIONAL,
	CODE_EQ_HANDLE,
	CODE_EQ_RECORD,
	CODE_STACK_CAP,
	CODE_JOIN,
	CODE_OP_KIND,
	CODE_ROW_SCOPE,
	CODE_RESULT,
	CODE_END_EMPTY,
	CODE_UNREACHABLE,
	CODE_FALL_OFF,
	CODE_FMT_LEN,
	CODE_FMT_PARSE,
	CODE_FMT_KIND,
	CODE_TYPE_BASE,
	CODE_TYPE_REF,
	CODE_TYPE_OPTIONAL_LIST,
	CODE_TYPE_NOT_OPTIONAL,
	CODE_EFFECTS,
}

CheckId mutation_off @feat(FW_BUNDLE_MUTATION);
fn void mutation_disable(CheckId id) @feat(FW_BUNDLE_MUTATION) => mutation_off = id;

macro bool active(CheckId id)
{
	$if $feat(FW_BUNDLE_MUTATION):
		return mutation_off != id;
	$else
		return true;
	$endif
}
