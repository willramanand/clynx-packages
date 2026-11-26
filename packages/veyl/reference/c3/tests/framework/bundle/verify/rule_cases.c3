// Verifier rule fixtures (UI5140-5154): one or more per CheckId. Normal build: each fixture → expected status + code.
// Mutation build: each re-run with its own check disabled → outcome must change (red), and nothing traps.
module fw::tests::bundle_checks;
import std::io, fw::bundle, fw::bundle::vocab;

alias VCaseFn = fn Outcome();

struct VCase
{
	String name;
	VCaseFn run;
	CheckId check;
	LoadStatus want;
	uint code;
}

struct VCaseList
{
	uint count;
	VCase[96] items;
}

fn void VCaseList.add(&self, String name, VCaseFn run, CheckId check, LoadStatus want, uint code)
{
	self.items[self.count++] = { name, run, check, want, code };
}

fn void verify_cases(VCaseList* l)
{
	// DESC + section caps (S-a, S-b)
	l.add("desc count over cap", &c_desc_cap_count, CODE_DESC_CAP, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("code bytes over cap", &c_desc_cap_bytes, CODE_DESC_CAP, BUNDLE_INVALID, bundle::UI5130_CAP);
	l.add("desc range gap", &c_desc_range_gap, CODE_DESC_RANGE, BUNDLE_INVALID, bundle::UI5140_CODE_DESC);
	l.add("desc ranges short of blob", &c_desc_range_cover, CODE_DESC_RANGE, BUNDLE_INVALID, bundle::UI5140_CODE_DESC);
	l.add("desc second user", &c_desc_user, CODE_DESC_USER, BUNDLE_INVALID, bundle::UI5140_CODE_DESC);
	l.add("desc kind unknown", &c_desc_kind, CODE_DESC_KIND, UNSUPPORTED, bundle::UI5140_CODE_DESC);
	l.add("desc flags nonzero", &c_desc_flags, CODE_DESC_FLAGS, UNSUPPORTED, bundle::UI5140_CODE_DESC);
	l.add("desc comp mismatch", &c_desc_comp, CODE_DESC_COMP, BUNDLE_INVALID, bundle::UI5140_CODE_DESC);
	l.add("desc slice past blob", &c_desc_slice, CODE_DESC_SLICE, BUNDLE_INVALID, bundle::UI5140_CODE_DESC);
	l.add("code bytes 32 KiB + 1", &c_desc_bytes_cap, CODE_DESC_BYTES_CAP, BUNDLE_INVALID, bundle::UI5150_CODE_SIZE);
	l.add("code instrs 4097", &c_desc_instrs_cap, CODE_DESC_INSTRS_CAP, BUNDLE_INVALID, bundle::UI5150_CODE_SIZE);
	l.add("desc max_stack 65", &c_desc_stack_cap, CODE_DESC_STACK_CAP, BUNDLE_INVALID, bundle::UI5145_STACK_CAP);
	l.add("desc scope_depth 9", &c_desc_scope_cap, CODE_DESC_SCOPE_CAP, BUNDLE_INVALID, bundle::UI5148_ROW_SCOPE);
	l.add("desc scope deeper than user", &c_desc_scope_env, CODE_DESC_SCOPE_ENV, BUNDLE_INVALID, bundle::UI5148_ROW_SCOPE);
	l.add("handler result_type nonzero", &c_handler_result, CODE_DESC_HANDLER_RESULT, BUNDLE_INVALID, bundle::UI5149_RESULT);
	l.add("expr arg_schema set", &c_arg_schema_expr, CODE_ARG_SCHEMA_EXPR, BUNDLE_INVALID, bundle::UI5154_EFFECTS);
	l.add("arg_schema vocab event unknown", &c_arg_schema_vocab, CODE_ARG_SCHEMA_VOCAB, UNSUPPORTED, bundle::UI5154_EFFECTS);
	l.add("arg_schema EVNT out of range", &c_arg_schema_event, CODE_ARG_SCHEMA_EVENT, BUNDLE_INVALID, bundle::UI5154_EFFECTS);
	l.add("desc kind differs from user", &c_want_kind, CODE_DESC_WANT_KIND, BUNDLE_INVALID, bundle::UI5140_CODE_DESC);
	l.add("desc result differs from user", &c_want_result, CODE_DESC_WANT_RESULT, BUNDLE_INVALID, bundle::UI5149_RESULT);
	l.add("arg_schema 7-arg vocab, user 0 args", &c_want_schema, CODE_DESC_WANT_SCHEMA, BUNDLE_INVALID, bundle::UI5154_EFFECTS);
	// Decode
	l.add("instrs differs from actual", &c_instr_count, CODE_INSTR_COUNT, BUNDLE_INVALID, bundle::UI5150_CODE_SIZE);
	l.add("opcode past table", &c_opcode_unknown, CODE_OPCODE_UNKNOWN, UNSUPPORTED, bundle::UI5141_OPCODE);
	l.add("opcode 0", &c_opcode_zero, CODE_OPCODE_ZERO, BUNDLE_INVALID, bundle::UI5141_OPCODE);
	l.add("opcode since past ISA minor", &c_opcode_since, CODE_OPCODE_SINCE, BUNDLE_INVALID, bundle::UI5141_OPCODE);
	l.add("operand truncated", &c_operand_trunc, CODE_OPERAND_TRUNC, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	// Operands
	l.add("PUSH_B 2", &c_operand_bool, CODE_OPERAND_BOOL, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("PUSH_I past consts", &c_operand_const_i, CODE_OPERAND_CONST, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("PUSH_F past consts", &c_operand_const_f, CODE_OPERAND_CONST, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("PUSH_S past strings", &c_operand_string, CODE_OPERAND_STRING, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("FMT_I spec past strings", &c_operand_string_fmt, CODE_OPERAND_STRING, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("SLOT past slots", &c_operand_slot, CODE_OPERAND_SLOT, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("STORE past slots", &c_operand_slot_store, CODE_OPERAND_SLOT, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("FIELD past record", &c_operand_field, CODE_OPERAND_FIELD, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("ARG past event args", &c_operand_arg, CODE_OPERAND_ARG, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("EMIT other component's event", &c_operand_event, CODE_OPERAND_EVENT, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("EMIT wrong arity", &c_emit_arity, CODE_EMIT_ARITY, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("CALL unknown builtin", &c_operand_builtin, CODE_OPERAND_BUILTIN, UNSUPPORTED, bundle::UI5142_OPERAND);
	l.add("STORE to a prop", &c_store_target, CODE_STORE_TARGET, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	l.add("STORE to a derived", &c_store_target_derived, CODE_STORE_TARGET, BUNDLE_INVALID, bundle::UI5142_OPERAND);
	// Flow + stack
	l.add("jump into an operand", &c_jump_mid, CODE_JUMP_TARGET, BUNDLE_INVALID, bundle::UI5143_JUMP);
	l.add("jump to the code end", &c_jump_end, CODE_JUMP_TARGET, BUNDLE_INVALID, bundle::UI5143_JUMP);
	l.add("jump past the code end", &c_jump_past, CODE_JUMP_TARGET, BUNDLE_INVALID, bundle::UI5143_JUMP);
	l.add("stack underflow", &c_stack_underflow, CODE_STACK_UNDERFLOW, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("operand type mismatch", &c_stack_type, CODE_STACK_TYPE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("COAL on a non-optional", &c_stack_type_coal, CODE_STACK_TYPE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("FIELD on an optional record", &c_stack_type_field, CODE_STACK_TYPE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("list returned", &c_list_use, CODE_LIST_USE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("list wrapped", &c_list_use_wrap, CODE_LIST_USE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("list emitted", &c_list_use_emit, CODE_LIST_USE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("WRAP of an optional", &c_wrap_optional, CODE_WRAP_OPTIONAL, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("EQ_H across handle kinds", &c_eq_handle, CODE_EQ_HANDLE, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("EQ_O on a record", &c_eq_record, CODE_EQ_RECORD, BUNDLE_INVALID, bundle::UI5144_STACK_TYPE);
	l.add("stack over DESC max_stack", &c_stack_cap, CODE_STACK_CAP, BUNDLE_INVALID, bundle::UI5145_STACK_CAP);
	l.add("stack 65 with max_stack 64", &c_stack_65, CODE_STACK_CAP, BUNDLE_INVALID, bundle::UI5145_STACK_CAP);
	l.add("join type mismatch", &c_join, CODE_JOIN, BUNDLE_INVALID, bundle::UI5146_JOIN);
	l.add("join depth mismatch", &c_join_depth, CODE_JOIN, BUNDLE_INVALID, bundle::UI5146_JOIN);
	l.add("STORE in an expression", &c_op_kind, CODE_OP_KIND, BUNDLE_INVALID, bundle::UI5147_OP_KIND);
	l.add("RET in a handler", &c_op_kind_ret, CODE_OP_KIND, BUNDLE_INVALID, bundle::UI5147_OP_KIND);
	l.add("ROW outside scope", &c_row_scope, CODE_ROW_SCOPE, BUNDLE_INVALID, bundle::UI5148_ROW_SCOPE);
	l.add("RET type differs", &c_result_type, CODE_RESULT, BUNDLE_INVALID, bundle::UI5149_RESULT);
	l.add("RET with 2 values", &c_result_depth, CODE_RESULT, BUNDLE_INVALID, bundle::UI5149_RESULT);
	l.add("END with a value", &c_end_empty, CODE_END_EMPTY, BUNDLE_INVALID, bundle::UI5149_RESULT);
	l.add("unreachable instr", &c_unreachable, CODE_UNREACHABLE, BUNDLE_INVALID, bundle::UI5151_FLOW);
	l.add("falls off the end", &c_fall_off, CODE_FALL_OFF, BUNDLE_INVALID, bundle::UI5151_FLOW);
	// fmt, type words, effects
	l.add("fmt spec 6 bytes", &c_fmt_len, CODE_FMT_LEN, BUNDLE_INVALID, bundle::UI5152_FMT_SPEC);
	l.add("fmt spec does not parse", &c_fmt_parse, CODE_FMT_PARSE, BUNDLE_INVALID, bundle::UI5152_FMT_SPEC);
	l.add("fmt spec f64 on i64", &c_fmt_kind, CODE_FMT_KIND, BUNDLE_INVALID, bundle::UI5152_FMT_SPEC);
	l.add("fmt spec i64 on f64", &c_fmt_kind_f, CODE_FMT_KIND, BUNDLE_INVALID, bundle::UI5152_FMT_SPEC);
	l.add("type word base 8", &c_type_base, CODE_TYPE_BASE, UNSUPPORTED, bundle::UI5153_TYPE_WORD);
	l.add("type word reserved bit", &c_type_reserved, CODE_TYPE_BASE, UNSUPPORTED, bundle::UI5153_TYPE_WORD);
	l.add("desc result_type reserved bit", &c_type_desc_result, CODE_TYPE_BASE, UNSUPPORTED, bundle::UI5153_TYPE_WORD);
	l.add("scalar type with ref", &c_type_ref, CODE_TYPE_REF, BUNDLE_INVALID, bundle::UI5153_TYPE_WORD);
	l.add("handle ref 0", &c_type_ref_handle, CODE_TYPE_REF, BUNDLE_INVALID, bundle::UI5153_TYPE_WORD);
	l.add("record ref past records", &c_type_ref_record, CODE_TYPE_REF, BUNDLE_INVALID, bundle::UI5153_TYPE_WORD);
	l.add("optional list", &c_type_opt_list, CODE_TYPE_OPTIONAL_LIST, BUNDLE_INVALID, bundle::UI5153_TYPE_WORD);
	l.add("PUSH_NONE of a non-optional", &c_type_not_optional, CODE_TYPE_NOT_OPTIONAL, BUNDLE_INVALID, bundle::UI5153_TYPE_WORD);
	l.add("EQ_O of a non-optional", &c_type_not_optional_eq, CODE_TYPE_NOT_OPTIONAL, BUNDLE_INVALID, bundle::UI5153_TYPE_WORD);
	l.add("handler 33 effects", &c_effects, CODE_EFFECTS, BUNDLE_INVALID, bundle::UI5154_EFFECTS);
}

// ---- Fixture helpers ---------------------------------------------------------

fn Outcome ex(CodeBuilder* b, uint result, char scope = 0) => verify_built(b, bundle::CODE_KIND_EXPR, result, scope);
fn Outcome hx(CodeBuilder* b, uint schema = bundle::ARG_SCHEMA_NONE, char scope = 0) => verify_built(b, bundle::CODE_KIND_HANDLER, schema, scope);

fn Outcome verify_built(CodeBuilder* b, char kind, uint x, char scope)
{
	CodeOut o = built(b);
	return verify_one(o.bytes, kind == bundle::CODE_KIND_EXPR ? expr_desc(o, x, scope) : handler_desc(o, x, scope));
}

<* Raw code (malformed on purpose): desc fields given explicitly. *>
fn Outcome rx(char[] code, ushort instrs, char max_stack, uint result)
{
	CodeDesc d = { .bytes = (ushort)code.len, .instrs = instrs, .kind = bundle::CODE_KIND_EXPR, .max_stack = max_stack,
		.result_type = result, .comp = TEST_COMP, .arg_schema = bundle::ARG_SCHEMA_NONE };
	return verify_one(code, d);
}

<* DESC ↔ user match: the DESC is self-consistent, but its single user expects something else. *>
fn Outcome c_want_kind()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_END);
	CodeOut o = built(b);
	CodeDesc d = handler_desc(o);
	CodeEnv env = test_env();
	want_desc(&env, &d);
	env.want_kind = bundle::CODE_KIND_EXPR;
	return verify_in(o.bytes, d, &env);
}

fn Outcome c_want_result()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	CodeEnv env = test_env();
	want_desc(&env, &d);
	env.want_result = bundle::TYPE_S;
	return verify_in(o.bytes, d, &env);
}

<* The ONEV event takes 0 args, the DESC names pointer_down (7 args) and the code reads arg 6 (meta). *>
fn Outcome c_want_schema()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_ARG, 6);
	b.emit(bundle::OP_STORE, SL_ON);
	b.emit(bundle::OP_END);
	CodeOut o = built(b);
	CodeDesc d = handler_desc(o, bundle::ARG_SCHEMA_VOCAB | vocab::EVENT_POINTER_DOWN);
	CodeEnv env = test_env();
	want_desc(&env, &d);
	env.want_arg_schema = EV_CLICKED;
	return verify_in(o.bytes, d, &env);
}

<* A valid expression `on` → RET, for DESC-field fixtures. *>
fn CodeOut simple_bool()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.emit(bundle::OP_RET);
	return built(b);
}

fn Outcome ranges(SubtableView v, ulong len)
{
	Diag d;
	LoadStatus st = bundle::check_desc_ranges(v, len, &d);
	return outcome_of(st, &d, false);
}

fn SubtableView desc_view(char[] recs) => { .sub_id = bundle::SUB_CODE_DESC, .rec_size = 24, .count = (uint)(recs.len / 24), .data = recs };

// ---- DESC fixtures -----------------------------------------------------------

fn Outcome c_desc_cap_count()
{
	usz n = (usz)bundle::MAX_CODE_DESCS + 1;
	char[] recs = mem::new_array(char, (sz)(n * 24));   // zero ranges: contiguous, so only the cap catches it
	defer free_bytes(recs);
	return ranges(desc_view(recs), 0);
}

fn Outcome c_desc_cap_bytes() => ranges(desc_view({}), bundle::MAX_CODE_BYTES + 1);

fn Outcome c_desc_range_gap()
{
	char[48] recs;
	CodeDesc d = { .off = 0, .bytes = 4 };
	bundle::encode_desc(recs[0:24], &d);
	d = { .off = 5, .bytes = 1 };
	bundle::encode_desc(recs[24:24], &d);
	return ranges(desc_view(recs[..]), 6);
}

fn Outcome c_desc_range_cover()
{
	char[24] recs;
	CodeDesc d = { .off = 0, .bytes = 4 };
	bundle::encode_desc(recs[..], &d);
	return ranges(desc_view(recs[..]), 6);
}

fn Outcome c_desc_user()
{
	DescClaims c;
	Diag d;
	if (c.init(mem, 2, &d) != OK) unreachable();
	defer c.free();
	LoadStatus st = c.claim(1, 6, 0, &d);
	if (st == OK) st = c.claim(0, 6, 1, &d);
	if (st == OK) st = c.claim(1, 7, 2, &d);
	return outcome_of(st, &d, false);
}

fn Outcome c_desc_kind()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.kind = 2;
	return verify_one(o.bytes, d);
}

fn Outcome c_desc_flags()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.flags = 1;
	return verify_one(o.bytes, d);
}

fn Outcome c_desc_comp()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.comp = TEST_COMP + 1;
	return verify_one(o.bytes, d);
}

fn Outcome c_desc_slice()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.bytes++;
	return verify_one(o.bytes, d);
}

fn Outcome c_desc_bytes_cap()
{
	usz n = bundle::MAX_CODE_ONE_BYTES + 1;
	char[] code = mem::new_array(char, (sz)(n));
	defer free_bytes(code);
	code[..] = bundle::OP_NOT;
	code[^1] = bundle::OP_RET;
	CodeDesc d = { .bytes = (ushort)n, .instrs = (ushort)n, .kind = bundle::CODE_KIND_EXPR, .max_stack = 1, .result_type = bundle::TYPE_B,
		.comp = TEST_COMP, .arg_schema = bundle::ARG_SCHEMA_NONE };
	return verify_one(code, d);
}

fn Outcome c_desc_instrs_cap()
{
	usz n = bundle::MAX_CODE_INSTRS + 1;
	char[] code = mem::new_array(char, (sz)(n + 1));
	defer free_bytes(code);
	code[0] = bundle::OP_PUSH_B;
	code[1] = 1;
	code[2..] = bundle::OP_NOT;
	code[^1] = bundle::OP_RET;
	return rx(code, (ushort)n, 1, bundle::TYPE_B);
}

fn Outcome c_desc_stack_cap()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.max_stack = bundle::MAX_CODE_STACK + 1;
	return verify_one(o.bytes, d);
}

fn Outcome c_desc_scope_cap()
{
	CodeOut o = simple_bool();
	return verify_one(o.bytes, expr_desc(o, bundle::TYPE_B, bundle::MAX_EACH_NESTING + 1));
}

fn Outcome c_desc_scope_env()
{
	CodeOut o = simple_bool();
	return verify_one(o.bytes, expr_desc(o, bundle::TYPE_B, 3));
}

fn Outcome c_handler_result()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_END);
	CodeOut o = built(b);
	CodeDesc d = handler_desc(o);
	d.result_type = bundle::TYPE_I;
	return verify_one(o.bytes, d);
}

fn Outcome c_arg_schema_expr()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.arg_schema = 0;
	return verify_one(o.bytes, d);
}

fn Outcome c_arg_schema_vocab()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_END);
	return hx(b, bundle::ARG_SCHEMA_VOCAB | 99);
}

fn Outcome c_arg_schema_event()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_END);
	return hx(b, 50);
}

// ---- Decode fixtures ---------------------------------------------------------

fn Outcome c_instr_count()
{
	CodeOut o = simple_bool();
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.instrs++;
	return verify_one(o.bytes, d);
}

fn Outcome c_opcode_unknown() => rx({ (char)bundle::OP_COUNT, bundle::OP_PUSH_B, 1, bundle::OP_RET }, 3, 1, bundle::TYPE_B);
fn Outcome c_opcode_zero() => rx({ bundle::OP_INVALID, bundle::OP_PUSH_B, 1, bundle::OP_RET }, 3, 1, bundle::TYPE_B);

fn Outcome c_opcode_since()
{
	// No 1.0 op has since > 0: the decode rule (op_status_for) is exercised with a since-1 row against minor 0.
	LoadStatus st = bundle::op_status_for(bundle::OP_PUSH_B, bundle::OP_COUNT, 1, 0);
	Outcome o = { .status = st, .code = st == OK ? 0 : bundle::UI5141_OPCODE };
	return o;
}

fn Outcome c_operand_trunc() => rx({ bundle::OP_PUSH_B, 1, bundle::OP_PUSH_I, 0 }, 2, 2, bundle::TYPE_I);

// ---- Operand fixtures --------------------------------------------------------

fn Outcome c_operand_bool() => rx({ bundle::OP_PUSH_B, 2, bundle::OP_RET }, 2, 1, bundle::TYPE_B);
fn Outcome c_operand_const_i() => rx({ bundle::OP_PUSH_I, 4, 0, bundle::OP_RET }, 2, 1, bundle::TYPE_I);
fn Outcome c_operand_const_f() => rx({ bundle::OP_PUSH_F, 2, 0, bundle::OP_RET }, 2, 1, bundle::TYPE_F);
fn Outcome c_operand_string() => rx({ bundle::OP_PUSH_S, 99, 0, 0, 0, bundle::OP_RET }, 2, 1, bundle::TYPE_S);
fn Outcome c_operand_string_fmt() => rx({ bundle::OP_PUSH_I, 0, 0, bundle::OP_FMT_I, 0, 1, 0, 0, bundle::OP_RET }, 3, 1, bundle::TYPE_S);
fn Outcome c_operand_slot() => rx({ bundle::OP_SLOT, 99, 0, bundle::OP_RET }, 2, 1, bundle::TYPE_I);

fn Outcome c_operand_slot_store()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_I, 0);
	b.emit(bundle::OP_STORE, 99);
	b.emit(bundle::OP_END);
	return hx(b);
}

fn Outcome c_operand_field()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 9);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_S, 1);
}

fn Outcome c_operand_arg()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_ARG, 5);
	b.emit(bundle::OP_STORE, SL_COUNT);
	b.emit(bundle::OP_END);
	return hx(b, EV_CHANGED);
}

fn Outcome c_operand_event()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_EMIT, OWN_EVENTS, 0);
	b.emit(bundle::OP_END);
	return hx(b);
}

fn Outcome c_emit_arity()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_EMIT, EV_TOGGLED, 0);
	b.emit(bundle::OP_END);
	return hx(b);
}

fn Outcome c_operand_builtin() => rx({ bundle::OP_PUSH_I, 0, 0, bundle::OP_CALL, (char)vocab::BUILTIN_COUNT, bundle::OP_RET }, 3, 1, bundle::TYPE_I);

fn Outcome c_store_target()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_DND);
	b.emit(bundle::OP_NOT);
	b.emit(bundle::OP_STORE, SL_DND);
	b.emit(bundle::OP_END);
	return hx(b);
}

fn Outcome c_store_target_derived()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_S, S_ON);
	b.emit(bundle::OP_STORE, SL_LABEL);
	b.emit(bundle::OP_END);
	return hx(b);
}

// ---- Flow + stack fixtures ---------------------------------------------------

fn Outcome c_jump_mid() => rx({ bundle::OP_PUSH_B, 1, bundle::OP_JMP, 1, 0, bundle::OP_PUSH_B, 1, bundle::OP_RET }, 4, 1, bundle::TYPE_B);
fn Outcome c_jump_past() => rx({ bundle::OP_PUSH_B, 1, bundle::OP_JMP, 40, 0, bundle::OP_RET }, 3, 1, bundle::TYPE_B);

fn Outcome c_jump_end()
{
	CodeBuilder* b = fresh();
	uint l = b.label();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.jump(bundle::OP_JF, l);
	b.emit(bundle::OP_PUSH_B, 1);
	b.emit(bundle::OP_RET);
	b.bind(l);
	return ex(b, bundle::TYPE_B);
}

fn Outcome c_stack_underflow() => rx({ bundle::OP_PUSH_I, 0, 0, bundle::OP_ADD_I, bundle::OP_RET }, 3, 1, bundle::TYPE_I);

fn Outcome c_stack_type()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_B, 1);
	b.emit(bundle::OP_NEG_I);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_I);
}

fn Outcome c_stack_type_coal()
{
	CodeBuilder* b = fresh();
	uint l = b.label();
	b.emit(bundle::OP_SLOT, SL_TITLE);
	b.jump(bundle::OP_COAL, l);
	b.emit(bundle::OP_PUSH_S, S_EMPTY);
	b.bind(l);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_S);
}

fn Outcome c_stack_type_field()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_MAYBE_TILE);
	b.emit(bundle::OP_FIELD, 1);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_S);
}

fn Outcome c_list_use()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_TILES);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::type_word(bundle::TYPE_L, REC_TILE));
}

<* An own event whose arg is a list: EMIT of a list value is refused like any other list use. *>
fn Outcome c_list_use_emit()
{
	init_test_env();
	FieldRange[4] events = { { 0, 1 }, { 1, 1 }, { 2, 2 }, { 4, 1 } };
	uint[5] args = { bundle::TYPE_S, bundle::TYPE_S, bundle::TYPE_I, bundle::type_opt(bundle::TYPE_B),
		bundle::type_word(bundle::TYPE_L, REC_TILE) };
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_TILES);
	b.emit(bundle::OP_EMIT, EV_CLICKED, 1);
	b.emit(bundle::OP_END);
	CodeOut o = built(b);
	CodeDesc d = handler_desc(o);
	CodeEnv env = test_env();
	env.events = events[..];
	env.event_args = args[..];
	want_desc(&env, &d);
	return verify_in(o.bytes, d, &env);
}

fn Outcome c_list_use_wrap()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_ITEMS);
	b.emit(bundle::OP_WRAP);
	b.emit(bundle::OP_HAS);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_B);
}

fn Outcome c_wrap_optional()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_MAYBE_S);
	b.emit(bundle::OP_WRAP);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::type_opt(bundle::TYPE_S));
}

fn Outcome c_eq_handle()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_ICON);
	b.emit(bundle::OP_SLOT, SL_ASSET);
	b.emit(bundle::OP_EQ_H);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_B);
}

fn Outcome c_eq_record()
{
	uint t = bundle::type_opt(bundle::type_word(bundle::TYPE_R, REC_TILE));
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_MAYBE_TILE);
	b.emit(bundle::OP_SLOT, SL_MAYBE_TILE);
	b.emit(bundle::OP_EQ_O, t);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_B);
}

fn Outcome c_stack_65()
{
	CodeBuilder* b = fresh();
	for (uint i = 0; i < bundle::MAX_CODE_STACK + 1; i++) b.emit(bundle::OP_PUSH_B, 1);
	for (uint i = 0; i < bundle::MAX_CODE_STACK; i++) b.emit(bundle::OP_EQ_B);
	b.emit(bundle::OP_RET);
	CodeOut o = built(b);
	CodeDesc d = expr_desc(o, bundle::TYPE_B);
	d.max_stack = (char)bundle::MAX_CODE_STACK;
	return verify_one(o.bytes, d);
}

fn Outcome c_stack_cap()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_I, 0);
	b.emit(bundle::OP_PUSH_I, 1);
	b.emit(bundle::OP_ADD_I);
	b.emit(bundle::OP_RET);
	CodeOut o = built(b);
	CodeDesc d = expr_desc(o, bundle::TYPE_I);
	d.max_stack = 1;
	return verify_one(o.bytes, d);
}

fn Outcome c_join()
{
	CodeBuilder* b = fresh();
	uint l_else = b.label();
	uint l_end = b.label();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.jump(bundle::OP_JF, l_else);
	b.emit(bundle::OP_PUSH_I, 0);
	b.jump(bundle::OP_JMP, l_end);
	b.bind(l_else);
	b.emit(bundle::OP_PUSH_S, S_ON);
	b.bind(l_end);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_I);
}

fn Outcome c_join_depth()
{
	// on ? 1 : <nothing>: JMP carries depth 1, the fall-through into the join has depth 0 (raw; the encoder refuses).
	return rx({ bundle::OP_SLOT, SL_ON, 0, bundle::OP_JF, 6, 0, bundle::OP_PUSH_I, 0, 0, bundle::OP_JMP, 0, 0, bundle::OP_RET }, 5, 1, bundle::TYPE_I);
}

fn Outcome c_op_kind()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_STORE, SL_COUNT);
	b.emit(bundle::OP_PUSH_B, 1);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_B);
}

fn Outcome c_op_kind_ret()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_B, 1);
	b.emit(bundle::OP_RET);
	return hx(b);
}

fn Outcome c_row_scope()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_ROW, 1);
	b.emit(bundle::OP_FIELD, 1);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_S, 1);
}

fn Outcome c_result_type()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_I, 0);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_S);
}

fn Outcome c_result_depth() => rx({ bundle::OP_PUSH_I, 0, 0, bundle::OP_PUSH_I, 1, 0, bundle::OP_RET }, 3, 2, bundle::TYPE_I);

fn Outcome c_end_empty()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_I, 0);
	b.emit(bundle::OP_END);
	return hx(b);
}

fn Outcome c_unreachable() => rx({ bundle::OP_PUSH_B, 1, bundle::OP_RET, bundle::OP_PUSH_B, 0, bundle::OP_RET }, 4, 1, bundle::TYPE_B);
fn Outcome c_fall_off() => rx({ bundle::OP_PUSH_B, 1 }, 1, 1, bundle::TYPE_B);

// ---- fmt / type word / effects fixtures ----------------------------------------

fn Outcome fmt_case(char op, ushort slot, uint spec)
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, slot);
	b.emit(op, spec);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_S);
}

fn Outcome c_fmt_len() => fmt_case(bundle::OP_FMT_I, SL_COUNT, S_FMT_LONG);
fn Outcome c_fmt_parse() => fmt_case(bundle::OP_FMT_I, SL_COUNT, S_FMT_BAD);
fn Outcome c_fmt_kind() => fmt_case(bundle::OP_FMT_I, SL_COUNT, S_FMT_2F);
fn Outcome c_fmt_kind_f() => fmt_case(bundle::OP_FMT_F, SL_RATIO, S_FMT_X);

fn Outcome none_case(uint t, uint result)
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_NONE, t);
	b.emit(bundle::OP_RET);
	return ex(b, result);
}

fn Outcome c_type_base() => none_case(0x88, bundle::type_opt(bundle::TYPE_S));
fn Outcome c_type_reserved() => none_case(bundle::type_opt(bundle::TYPE_S) | 0x10, bundle::type_opt(bundle::TYPE_S));

fn Outcome c_type_desc_result()
{
	CodeOut o = simple_bool();
	return verify_one(o.bytes, expr_desc(o, bundle::TYPE_B | 0x40));
}

fn Outcome c_type_ref() => none_case(bundle::type_word(bundle::TYPE_S, 1, true), bundle::type_opt(bundle::TYPE_S));
fn Outcome c_type_ref_handle() => none_case(bundle::type_word(bundle::TYPE_H, 0, true), bundle::type_opt(bundle::TYPE_S));
fn Outcome c_type_ref_record() => none_case(bundle::type_word(bundle::TYPE_R, 2, true), bundle::type_opt(bundle::TYPE_S));
fn Outcome c_type_opt_list() => none_case(bundle::type_word(bundle::TYPE_L, REC_TILE, true), bundle::type_opt(bundle::TYPE_S));
fn Outcome c_type_not_optional() => none_case(bundle::TYPE_I, bundle::TYPE_I);

fn Outcome c_type_not_optional_eq()
{
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_EQ_O, bundle::TYPE_I);
	b.emit(bundle::OP_RET);
	return ex(b, bundle::TYPE_B);
}

fn Outcome c_effects()
{
	CodeBuilder* b = fresh();
	for (uint i = 0; i < bundle::MAX_HANDLER_EFFECTS + 1; i++)
	{
		b.emit(bundle::OP_PUSH_B, 1);
		b.emit(bundle::OP_STORE, SL_ON);
	}
	b.emit(bundle::OP_END);
	return hx(b);
}

// ---- Runners -------------------------------------------------------------------

fn void verify_case_checks(VCaseList* l)
{
	for (uint i = 0; i < l.count; i++)
	{
		VCase* c = &l.items[i];
		expect_fail(c.run(), c.want, c.code, string::tformat("verify fixture: %s", c.name));
	}
	// Every verifier CheckId has at least one fixture.
	bool[256] seen;
	for (uint i = 0; i < l.count; i++) seen[l.items[i].check.ordinal] = true;
	uint missing;
	for (uint id = CheckId.CODE_DESC_CAP.ordinal; id < CheckId::values.len; id++)
	{
		if (!seen[id])
		{
			missing++;
			io::printfn("  no fixture for check %s", CheckId::from_ordinal(id));
		}
	}
	check(missing == 0, "verify fixtures cover every CODE_* check");
}
