// Verifier checks (FW-BI step 3): test env, fmt spec, encoder, disassembler goldens, scratch bound, S-a / S-b caps.
// framework-bundle.md §Expression ISA v1, §Clarifications 2026-11-13, §Security review S4, §Steps 3.
module fw::tests::bundle_checks;
import std::io, fw::bundle, fw::bundle::vocab;

// ---- Test environment (one component, bundle-wide records + events) ------

const uint TEST_COMP = 3;

const uint S_EMPTY = 0;
const uint S_COUNT = 1;
const uint S_ALL_OFF = 2;
const uint S_ON = 3;
const uint S_OPEN = 4;
const uint S_SETTINGS = 5;
const uint S_ICON = 6;
const uint S_FMT_D = 7;
const uint S_FMT_2F = 8;
const uint S_FMT_X = 9;
const uint S_FMT_LONG = 10;
const uint S_FMT_BAD = 11;
const uint S_ASSET = 12;
const uint S_FMT_PCT = 13;
const uint S_FMT_PAD = 14;
const uint S_FMT_GROUP = 15;
String[16] test_strings = { "", "Count: ", "All off", " on", "Open ", " settings", "icon", "d", ".2f", "x", "abcdef",
	"q", "asset", ".1%", "04d", ",d" };

const uint REC_TILE = 0;     // {id S, label S, detail S?, icon H(icon), on B}
const uint REC_ITEM = 1;     // {id I, name S}

const ushort SL_COUNT = 0;        // I    @state
const ushort SL_LABEL = 1;        // S    derived
const ushort SL_TITLE = 2;        // S    @prop
const ushort SL_ON = 3;           // B    @state
const ushort SL_RATIO = 4;        // F    @state
const ushort SL_TILES = 5;        // L(tile) @prop
const ushort SL_MAYBE_S = 6;      // S?   @state
const ushort SL_ICON = 7;         // H(icon)  @prop
const ushort SL_ASSET = 8;        // H(asset) @prop
const ushort SL_MAYBE_TILE = 9;   // R(tile)? @prop
const ushort SL_TILE = 10;        // R(tile)  @prop
const ushort SL_ITEMS = 11;       // M(item)  @prop
const ushort SL_DND = 12;         // B    @prop (not storable)
const ushort SL_MAYBE_I = 13;     // I?   @state
const ushort SL_MAYBE_B = 14;     // B?   @state
const ushort SL_MAYBE_F = 15;     // F?   @state
const uint SLOT_COUNT = 16;

const ushort EV_TOGGLED = 0;   // (S)
const ushort EV_DETAILS = 1;   // (S)
const ushort EV_CHANGED = 2;   // (I, B?)
const ushort EV_CLICKED = 3;   // ()
const uint OWN_EVENTS = 4;     // EVNT 4 belongs to another component

char[256] g_str_bytes;
char[(16 + 1) * 4] g_str_offs;
uint g_str_total;
uint[SLOT_COUNT] g_slot_types;
SlotKind[SLOT_COUNT] g_slot_kinds;
FieldRange[2] g_records;
uint[7] g_field_types;
FieldRange[5] g_events;
uint[5] g_event_args;
bool g_env_ready;

fn void init_test_env()
{
	if (g_env_ready) return;
	g_env_ready = true;
	uint at = 0;
	foreach (i, s : test_strings)
	{
		bundle::wr32(g_str_offs[..], (usz)i * 4, at);
		g_str_bytes[at:s.len] = ((char[])s)[..];
		at += (uint)s.len;
	}
	bundle::wr32(g_str_offs[..], test_strings.len * 4, at);
	g_str_total = at;
	uint tile = bundle::type_word(bundle::TYPE_R, REC_TILE);
	uint[SLOT_COUNT] st = {
		bundle::TYPE_I, bundle::TYPE_S, bundle::TYPE_S, bundle::TYPE_B, bundle::TYPE_F, bundle::type_word(bundle::TYPE_L, REC_TILE), bundle::type_opt(bundle::TYPE_S),
		bundle::type_word(bundle::TYPE_H, S_ICON), bundle::type_word(bundle::TYPE_H, S_ASSET), bundle::type_opt(tile), tile,
		bundle::type_word(bundle::TYPE_M, REC_ITEM), bundle::TYPE_B, bundle::type_opt(bundle::TYPE_I), bundle::type_opt(bundle::TYPE_B),
		bundle::type_opt(bundle::TYPE_F) };
	g_slot_types = st;
	SlotKind[SLOT_COUNT] sk = { STATE, DERIVED, PROP, STATE, STATE, PROP, STATE, PROP, PROP, PROP, PROP, PROP, PROP,
		STATE, STATE, STATE };
	g_slot_kinds = sk;
	g_records = { { 0, 5 }, { 5, 2 } };
	uint[7] ft = { bundle::TYPE_S, bundle::TYPE_S, bundle::type_opt(bundle::TYPE_S), bundle::type_word(bundle::TYPE_H, S_ICON), bundle::TYPE_B,
		bundle::TYPE_I, bundle::TYPE_S };
	g_field_types = ft;
	g_events = { { 0, 1 }, { 1, 1 }, { 2, 2 }, { 4, 0 }, { 4, 1 } };
	uint[5] ea = { bundle::TYPE_S, bundle::TYPE_S, bundle::TYPE_I, bundle::type_opt(bundle::TYPE_B), bundle::TYPE_I };
	g_event_args = ea;
}

fn CodeEnv test_env()
{
	init_test_env();
	uint n = test_strings.len;
	CodeEnv e = {
		.comp = TEST_COMP,
		.i64_count = 4,
		.f64_count = 2,
		.slot_types = g_slot_types[..],
		.slot_kinds = g_slot_kinds[..],
		.records = g_records[..],
		.field_types = g_field_types[..],
		.events = g_events[..],
		.event_args = g_event_args[..],
		.own_event_first = 0,
		.own_event_count = OWN_EVENTS,
		.row_depth = 2,
	};
	e.strings.count = n;
	e.strings.offs = { .rec_size = 4, .count = n + 1, .data = g_str_offs[:(n + 1) * 4] };
	e.strings.bytes = { .rec_size = 1, .count = g_str_total, .data = g_str_bytes[:g_str_total] };
	e.row_records[0] = REC_TILE;
	e.row_records[1] = REC_ITEM;
	return e;
}

// ---- Code + desc helpers ---------------------------------------------------

CodeBuilder g_cb;
bool g_cb_ready;

<* The shared fixture encoder, reset for a new code. *>
fn CodeBuilder* fresh()
{
	if (!g_cb_ready)
	{
		g_cb.init(mem);
		g_cb_ready = true;
	}
	g_cb.reset();
	return &g_cb;
}

fn void verify_cleanup()
{
	if (g_cb_ready) g_cb.free();
	g_cb_ready = false;
}

fn CodeOut built(CodeBuilder* b)
{
	CodeOut? o = b.finish();
	if (catch o) unreachable("fixture code does not encode");
	return o;
}

fn CodeDesc expr_desc(CodeOut o, uint result, char scope = 0) => {
	.bytes = (ushort)o.bytes.len, .instrs = o.instrs, .kind = bundle::CODE_KIND_EXPR, .max_stack = o.max_stack,
	.scope_depth = scope, .result_type = result, .comp = TEST_COMP, .arg_schema = bundle::ARG_SCHEMA_NONE };

fn CodeDesc handler_desc(CodeOut o, uint schema = bundle::ARG_SCHEMA_NONE, char scope = 0) => {
	.bytes = (ushort)o.bytes.len, .instrs = o.instrs, .kind = bundle::CODE_KIND_HANDLER, .max_stack = o.max_stack,
	.scope_depth = scope, .comp = TEST_COMP, .arg_schema = schema };

<* Verify one code (blob = the code) against the test env with a tracking allocator; scratch freed. *>
fn Outcome verify_one(char[] blob, CodeDesc desc)
{
	CodeEnv env = test_env();
	want_desc(&env, &desc);
	return verify_in(blob, desc, &env);
}

<* The env's user expects exactly what the DESC says (kind, result, arg_schema). *>
fn void want_desc(CodeEnv* e, CodeDesc* d)
{
	e.want_kind = d.kind;
	e.want_result = d.result_type;
	e.want_arg_schema = d.arg_schema;
}

fn Outcome verify_in(char[] blob, CodeDesc desc, CodeEnv* env)
{
	TrackingAllocator tracker;
	tracker.init(mem);
	defer tracker.free();
	VerifyScratch s;
	Diag d;
	LoadStatus st = s.init(&tracker, &d);
	if (st == OK)
	{
		st = bundle::verify_code(blob, 0, &desc, env, &s, &d);
		s.free();
	}
	return outcome_of(st, &d, tracker.allocation_count() != 0);
}

fn Outcome outcome_of(LoadStatus st, Diag* d, bool leaked)
{
	Outcome o = { .status = st, .code = st == OK ? 0 : d.code, .text_len = st == OK ? 0 : d.text_len, .leaked = leaked };
	if (st != OK) o.text = d.text;
	return o;
}

fn void expect_ok(Outcome o, String name)
{
	bool ok = o.status == OK && !o.leaked;
	if (!ok) io::printfn("  %s: got status %s code %d (%s) leaked=%s", name, o.status, o.code, (String)o.text[:o.text_len], o.leaked);
	check(ok, name);
}

fn void expect_fail(Outcome o, LoadStatus want, uint code, String name)
{
	bool ok = o.status == want && o.code == code && !o.leaked;
	if (!ok) io::printfn("  %s: got status %s code %d (%s) leaked=%s", name, o.status, o.code, (String)o.text[:o.text_len], o.leaked);
	check(ok, name);
}

<* Compare `actual` with the LF golden file; on mismatch write the actual text under build/ and fail. *>
fn void golden(String name, char[] actual)
{
	String path = string::format(mem, "tests/framework/bundle/verify/golden/%s.txt", name);
	defer path.free(mem);
	bool ok = false;
	char[]? want = file::load(mem, path);
	if (try want)
	{
		ok = want == actual;
		mem::free(want.ptr);
	}
	if (!ok)
	{
		String out = string::format(mem, "build/fw-bundle-golden-%s.txt", name);
		defer out.free(mem);
		(void)file::save(out, actual);
		io::printfn("  golden %s differs from %s; actual written to %s", name, path, out);
	}
	check(ok, string::tformat("golden disasm %s", name));
}

// ---- Direct checks -----------------------------------------------------------

fn void verify_checks()
{
	isa_table();
	fmt_spec_grammar();
	builder_rules();
	disasm_edges();
	desc_codec();
	desc_ranges();
	desc_claims();
	opcode_since_rule();
	scratch_bound();
	handler_vocab_args();
}

fn void isa_table()
{
	check(bundle::OP_COUNT == 54 && bundle::OPS[bundle::OP_END].name == "END" && bundle::OPS[bundle::OP_PUSH_B].name == "PUSH_B", "isa: 54 rows, dense");
	bool all_since_0 = true;
	bool kinds_set = true;
	for (uint op = 1; op < bundle::OP_COUNT; op++)
	{
		if (bundle::OPS[op].since) all_since_0 = false;
		if (!bundle::OPS[op].kinds) kinds_set = false;
	}
	check(all_since_0 && kinds_set, "isa: 1.0 rows since 0, every op allowed somewhere");
	check(bundle::instr_bytes(bundle::OP_EMIT) == 4 && bundle::instr_bytes(bundle::OP_PUSH_S) == 5 && bundle::instr_bytes(bundle::OP_JF) == 3 &&
		bundle::instr_bytes(bundle::OP_RET) == 1, "isa: instr sizes");
}

fn void fmt_spec_grammar()
{
	String[*] good = { "d", ",d", "x", "X", "01d", "064d", ".0f", ".2f", ".64f", ".0%", ".1%", ".64%" };
	foreach (s : good) check(@ok(bundle::parse_fmt_spec(s)), string::tformat("fmt spec ok: %s", s));
	String[*] bad = { "", "D", "dd", "00d", "065d", "0d", ".f", ".65f", ".01f", ".2g", "0x", ",x", "abcdef", ".100f", "%", "0" };
	foreach (s : bad) check(!@ok(bundle::parse_fmt_spec(s)), string::tformat("fmt spec bad: '%s'", s));
	FmtSpec f = bundle::parse_fmt_spec("012d")!!;
	check(f.kind == PAD && f.n == 12 && f.for_i64() && !f.for_f64(), "fmt spec: 012d = PAD 12");
	f = bundle::parse_fmt_spec(".3%")!!;
	check(f.kind == PERCENT && f.n == 3 && f.for_f64(), "fmt spec: .3% = PERCENT 3");
}

fn void builder_rules()
{
	CodeBuilder* b = fresh();
	// cond ? "a" : "b": c, JF, x, JMP, y, RET = 6; depth 1.
	uint l_else = b.label();
	uint l_end = b.label();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.jump(bundle::OP_JF, l_else);
	b.emit(bundle::OP_PUSH_S, S_ON);
	b.jump(bundle::OP_JMP, l_end);
	b.bind(l_else);
	b.emit(bundle::OP_PUSH_S, S_OPEN);
	b.bind(l_end);
	b.emit(bundle::OP_RET);
	CodeOut o = built(b);
	check(o.instrs == 6 && o.max_stack == 1 && o.bytes.len == 3 + 3 + 5 + 3 + 5 + 1, "builder: ternary 6 instrs depth 1");
	check(bundle::rd16(o.bytes, 4) == 8 && bundle::rd16(o.bytes, 12) == 5, "builder: forward offsets from the next instr");
	expect_ok(verify_one(o.bytes, expr_desc(o, bundle::TYPE_S)), "builder: ternary verifies");

	b = fresh();
	b.emit(bundle::OP_ADD_I);
	check(!@ok(b.finish()), "builder: underflow is misuse");
	b = fresh();
	uint l = b.label();
	b.emit(bundle::OP_PUSH_B, 1);
	b.jump(bundle::OP_JF, l);
	b.emit(bundle::OP_END);
	check(!@ok(b.finish()), "builder: unbound label is misuse");
	b = fresh();
	b.emit(bundle::OP_JMP);
	check(!@ok(b.finish()), "builder: jump via emit is misuse");
	b = fresh();
	l = b.label();
	b.emit(bundle::OP_PUSH_B, 1);
	b.jump(bundle::OP_AND, l);
	b.emit(bundle::OP_PUSH_I, 0);
	b.emit(bundle::OP_PUSH_I, 0);
	b.bind(l);
	check(!@ok(b.finish()), "builder: label depth disagreement is misuse");
	b = fresh();
	for (uint i = 0; i < bundle::MAX_CODE_INSTRS + 1; i++) b.emit(bundle::OP_PUSH_B, 0);
	check(!@ok(b.finish()), "builder: > 4096 instrs refused");
	b = fresh();
	b.emit(bundle::OP_ARG, 256);
	check(!@ok(b.finish()), "builder: u8 operand overflow is misuse");
	b = fresh();
	b.emit(bundle::OP_SLOT, 0x1_0000);
	check(!@ok(b.finish()), "builder: u16 operand overflow is misuse");
	b = fresh();
	b.emit(bundle::OP_PUSH_S, S_EMPTY);
	b.emit(bundle::OP_EMIT, EV_TOGGLED, 256);
	check(!@ok(b.finish()), "builder: EMIT arg count overflow is misuse");
	b = fresh();
	b.emit(bundle::OP_PUSH_B, 0);
	b.emit(bundle::OP_NOT, 1);
	check(!@ok(b.finish()), "builder: operand on a no-operand op is misuse");
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_TILES);
	b.emit(bundle::OP_CALL, vocab::BUILTIN_COUNT);
	check(!@ok(b.finish()), "builder: CALL past the builtin table is misuse");
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_TILES);
	b.emit(bundle::OP_CALL, vocab::BUILTIN_LEN_L);
	b.emit(bundle::OP_RET);
	check(@ok(b.finish()), "builder: CALL of a known builtin encodes");
	b = fresh();
	b.emit(bundle::OP_PUSH_B, 1);
	b.emit(bundle::OP_RET);
	check(@ok(b.finish()), "builder: reset clears misuse");
}

fn void disasm_edges()
{
	ByteBuf out;
	out.init(mem);
	defer out.free();
	bundle::disasm({ bundle::OP_PUSH_I, 1, 0, 0x99, bundle::OP_CALL, 11, bundle::OP_EQ_O, 0x83, 0, 0, 0, bundle::OP_JMP, 2, 0, 0, bundle::OP_PUSH_S, 1 }, &out);
	String want = "0000  PUSH_I 1\n0003  .byte 0x99\n0004  CALL 11 len_s\n0006  EQ_O 0x00000083\n"
		"0011  JMP +2 -> 0016\n0014  .byte 0x00\n0015  PUSH_S .trunc\n";
	bool ok = (String)out.view() == want;
	if (!ok) io::printfn("  disasm edges got:\n%s", (String)out.view());
	check(ok, "disasm: unknown opcode, CALL name, type word hex, jump target, truncated operand");
}

fn void desc_codec()
{
	CodeDesc d = { 0x01020304, 0x0506, 0x0708, 1, 9, 2, 0, 0x183, 7, bundle::ARG_SCHEMA_VOCAB | 3 };
	char[bundle::CODE_DESC_SIZE] rec;
	bundle::encode_desc(rec[..], &d);
	CodeDesc back;
	bundle::decode_desc(rec[..], &back);
	char[bundle::CODE_DESC_SIZE] again;
	bundle::encode_desc(again[..], &back);
	check(again == rec && back.arg_schema == d.arg_schema && back.result_type == 0x183 && rec[0] == 4 && rec[4] == 6 && rec[23] == 0x80, "desc: 24 B LE round trip");
}

fn void desc_ranges()
{
	char[bundle::CODE_DESC_SIZE * 3] recs;
	CodeDesc d = { .off = 0, .bytes = 5 };
	bundle::encode_desc(recs[0:24], &d);
	d = { .off = 5, .bytes = 0 };
	bundle::encode_desc(recs[24:24], &d);
	d = { .off = 5, .bytes = 7 };
	bundle::encode_desc(recs[48:24], &d);
	SubtableView v = { .sub_id = bundle::SUB_CODE_DESC, .rec_size = 24, .count = 3, .data = recs[..] };
	Diag dg;
	check(bundle::check_desc_ranges(v, 12, &dg) == OK, "S-a: contiguous ranges covering the blob");
	v.count = 0;
	check(bundle::check_desc_ranges(v, 0, &dg) == OK, "S-a: no descs, empty blob");
	check(bundle::check_desc_ranges(v, 1, &dg) == BUNDLE_INVALID && dg.code == bundle::UI5140_CODE_DESC, "S-a: no descs, bytes left over");
}

fn void desc_claims()
{
	DescClaims c;
	Diag d;
	check(c.init(mem, 9, &d) == OK, "S-b: claims init");
	defer c.free();
	bool ok = true;
	for (uint i = 0; i < 9; i++) ok = ok && c.claim(i, 6, i, &d) == OK;
	check(ok, "S-b: one claim per desc");
	check(c.claim(9, 6, 1, &d) == BUNDLE_INVALID && d.code == bundle::UI5140_CODE_DESC, "S-b: claim out of range");
	DescClaims z;
	check(z.init(mem, 0, &d) == OK && z.claim(0, 6, 0, &d) == BUNDLE_INVALID, "S-b: zero descs, any claim out of range");
	z.free();
}

fn void opcode_since_rule()
{
	check(bundle::op_status_for(bundle::OP_END, bundle::OP_COUNT, 0, 0) == OK, "opcode rule: known, since 0");
	check(bundle::op_status_for(bundle::OP_COUNT, bundle::OP_COUNT, 0, 0) == UNSUPPORTED, "opcode rule: past table");
	check(bundle::op_status_for(bundle::OP_PUSH_B, bundle::OP_COUNT, 2, 1) == BUNDLE_INVALID, "opcode rule: since past stamped minor");
	check(bundle::op_status_for(bundle::OP_PUSH_B, bundle::OP_COUNT, 1, 1) == OK, "opcode rule: since == minor");
}

<* S-c: one scratch allocation per load, ≈ 1 MiB, nothing allocated per verified code. *>
fn void scratch_bound()
{
	check(bundle::VERIFY_SCRATCH_BYTES <= 1024 * 1024 + 16 * 1024, "S-c: scratch ≤ 1 MiB + 16 KiB");
	TrackingAllocator tracker;
	tracker.init(mem);
	defer tracker.free();
	VerifyScratch s;
	Diag d;
	check(s.init(&tracker, &d) == OK, "S-c: scratch init");
	CodeEnv env = test_env();
	uint ok_count;
	for (uint i = 0; i < example_count(); i++)
	{
		ExampleCode* x = example_code(i);
		want_desc(&env, &x.desc);
		if (bundle::verify_code(x.bytes, i, &x.desc, &env, &s, &d) == OK) ok_count++;
	}
	check(ok_count == example_count() && tracker.total_allocation_count() == 1, "S-c: verifying every example code allocates nothing");
	s.free();
	check(tracker.allocation_count() == 0, "S-c: scratch freed");
	FailAlloc fa = { .fail_at = 0 };
	check(s.init(&fa, &d) == OUT_OF_MEMORY && d.code == bundle::UI5199_OUT_OF_MEMORY && fa.live == 0, "S-c: scratch OOM → OUT_OF_MEMORY");
	DescClaims dc;
	fa = { .fail_at = 0 };
	check(dc.init(&fa, 9, &d) == OUT_OF_MEMORY && fa.live == 0, "S-b: claims OOM → OUT_OF_MEMORY");
	VerifyScratch none;
	CodeDesc cd = { .comp = TEST_COMP, .arg_schema = bundle::ARG_SCHEMA_NONE };
	check(bundle::verify_code({}, 0, &cd, &env, &none, &d) == OUT_OF_MEMORY, "S-c: uninitialised scratch refused");
}

fn void handler_vocab_args()
{
	// on:click handlers bind the vocab click event (0 args); arg_schema NONE = no args either.
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.emit(bundle::OP_NOT);
	b.emit(bundle::OP_STORE, SL_ON);
	b.emit(bundle::OP_END);
	CodeOut o = built(b);
	expect_ok(verify_one(o.bytes, handler_desc(o, bundle::ARG_SCHEMA_VOCAB | vocab::EVENT_CLICK)), "handler: vocab click schema");
	expect_ok(verify_one(o.bytes, handler_desc(o, EV_CLICKED)), "handler: EVNT schema, no args");
	b = fresh();
	b.emit(bundle::OP_ARG, 0);
	b.emit(bundle::OP_ARG, 1);
	b.emit(bundle::OP_EMIT, EV_CHANGED, 2);
	b.emit(bundle::OP_END);
	o = built(b);
	expect_ok(verify_one(o.bytes, handler_desc(o, EV_CHANGED)), "handler: EVNT schema args re-emitted");
}
