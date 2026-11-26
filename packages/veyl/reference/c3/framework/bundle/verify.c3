// CODE verifier (load stage 8): DESC checks + abstract interpretation of one code unit over type words.
// Spec: docs/architecture/framework-bundle.md §Expression ISA v1, §Load validation 8, §Clarifications 2026-11-13
// (rules + UI5140-5154), §Security review S4 (caps S-a..S-e).
// Trust boundary: `code` bytes and DESC fields are untrusted; CodeEnv comes from earlier validated stages (step 5) and
// is still bounds-guarded on every lookup. No recursion; every loop advances; scratch allocated once (S-c).
// Framework layer (R1): imports std + fw::bundle only.
module fw::bundle;
import fw::bundle::vocab;

// ---- Environment (filled by step 5 from the code's single user, S-b) -----

enum SlotKind : char
{
	PROP,
	STATE,
	DERIVED,
}

<* `{first, count}` range: TYPE REC field range, EVNT EVT arg range. *>
struct FieldRange
{
	uint first;
	uint count;
}

<*
 What a code may reference. Slots are component-local (SLOT / STORE operand = index into the component's slot range);
 records (TYPE REC) and events (EVNT EVT, for `arg_schema`) are bundle-wide; EMIT's u16 is component-local
 (`own_event_first + ev`). Row record per depth and the stamped minors come from the user (BIND / ONEV / derived SLOT).
*>
struct CodeEnv
{
	ushort format_minor;
	ushort isa_minor;
	uint comp;
	uint i64_count;
	uint f64_count;
	StringTable strings;
	uint[] slot_types;
	SlotKind[] slot_kinds;
	FieldRange[] records;
	uint[] field_types;
	FieldRange[] events;
	uint[] event_args;
	uint own_event_first;
	uint own_event_count;
	uint row_depth;
	uint[MAX_EACH_NESTING] row_records;
	// What the code's single user expects (step 5 fills these from the real user, never from the DESC):
	// kind (EXPR for a binding / derived slot, HANDLER for ONEV), result type word (EXPR), arg_schema (HANDLER:
	// the ONEV event's schema). A DESC that disagrees would let the VM read past the real args or results.
	char want_kind;
	uint want_result;
	uint want_arg_schema;
}

// ---- Scratch (S-c): one block per load, reused for every code -------------

const char NO_SNAP = 0xFF;
const usz SNAP_WORDS = (usz)MAX_CODE_INSTRS * MAX_CODE_STACK;
const usz VERIFY_SCRATCH_BYTES = SNAP_WORDS * 4 + ((usz)MAX_CODE_INSTRS + 1) * 2 + MAX_CODE_INSTRS;

<* Join snapshots ≤ instrs × 64 × 4 B (1 MiB) + instr starts + snapshot depths ≈ 1.01 MiB, one allocation. *>
struct VerifyScratch
{
	Allocator alloc;
	char* block;
	uint[] snap;         // [instr][MAX_CODE_STACK] type words of the pending jump state
	ushort[] offs;       // instr start pcs, offs[n] = end
	char[] snap_depth;   // per instr: depth of the pending jump state, NO_SNAP = none
}

fn LoadStatus VerifyScratch.init(&self, Allocator allocator, Diag* d)
{
	*self = {};
	char*? p = alloc::malloc_try(allocator, (sz)VERIFY_SCRATCH_BYTES);
	if (catch p) return d.fail(OUT_OF_MEMORY, UI5199_OUT_OF_MEMORY, SECTION_CODE, NONE, NONE, NONE, "out of memory (verifier scratch)");
	self.alloc = allocator;
	self.block = p;
	self.snap = ((uint*)p)[:SNAP_WORDS];
	self.offs = ((ushort*)(p + SNAP_WORDS * 4))[:MAX_CODE_INSTRS + 1];
	self.snap_depth = (p + SNAP_WORDS * 4 + ((usz)MAX_CODE_INSTRS + 1) * 2)[:MAX_CODE_INSTRS];
	return OK;
}

fn void VerifyScratch.free(&self)
{
	if (self.block) alloc::free(self.alloc, self.block);
	*self = {};
}

// ---- Section-level caps (S-a, S-b) ---------------------------------------

<*
 S-a: DESC ranges ascend, never overlap and cover CODE BYTES exactly (each desc starts where the previous ended; the
 last ends at the blob end), so total verify work ≤ CODE BYTES ≤ 16 MiB. u64 math. Also the DESC / byte caps.
*>
fn LoadStatus check_desc_ranges(SubtableView descs, ulong code_len, Diag* d)
{
	if (descs.count > MAX_CODE_DESCS && active(CODE_DESC_CAP))
	{
		return d.fail(BUNDLE_INVALID, UI5130_CAP, SECTION_CODE, SUB_CODE_DESC, NONE, NONE, "cap: code descs over 1,048,576");
	}
	if (code_len > MAX_CODE_BYTES && active(CODE_DESC_CAP))
	{
		return d.fail(BUNDLE_INVALID, UI5130_CAP, SECTION_CODE, SUB_CODE_BYTES, NONE, NONE, "cap: code bytes over 16 MiB");
	}
	ulong end = 0;
	for (uint i = 0; i < descs.count; i++)
	{
		char[] rec = descs.record(i);
		ulong off = rd32(rec, 0);
		ulong next;
		if (off != end && active(CODE_DESC_RANGE))
		{
			return d.fail(BUNDLE_INVALID, UI5140_CODE_DESC, SECTION_CODE, SUB_CODE_DESC, i, 0, "DESC range does not start where the previous ended (S-a)");
		}
		if (!add_u64(off, rd16(rec, 4), &next)) next = ulong::max;
		end = next;
	}
	if (end != code_len && active(CODE_DESC_RANGE))
	{
		return d.fail(BUNDLE_INVALID, UI5140_CODE_DESC, SECTION_CODE, SUB_CODE_DESC, NONE, NONE, "DESC ranges do not cover CODE BYTES exactly (S-a)");
	}
	return OK;
}

<* S-b: each DESC has exactly one user (BIND, ONEV or derived SLOT; step 5 claims while decoding them). *>
struct DescClaims
{
	Allocator alloc;
	char[] bits;
	uint count;
}

fn LoadStatus DescClaims.init(&self, Allocator allocator, uint count, Diag* d)
{
	*self = { .alloc = allocator, .count = count };
	usz n = ((usz)count + 7) / 8;
	if (!n) return OK;
	char*? p = alloc::calloc_try(allocator, (sz)n);
	if (catch p) return d.fail(OUT_OF_MEMORY, UI5199_OUT_OF_MEMORY, SECTION_CODE, NONE, NONE, NONE, "out of memory (desc claims)");
	self.bits = p[:n];
	return OK;
}

fn void DescClaims.free(&self)
{
	if (self.bits.len) alloc::free(self.alloc, self.bits.ptr);
	*self = {};
}

<* Claim DESC `index` for one user; out of range or second user → BUNDLE_INVALID (UI5140). *>
fn LoadStatus DescClaims.claim(&self, uint index, uint user_section, uint user_record, Diag* d)
{
	if (index >= self.count)
	{
		return d.fail(BUNDLE_INVALID, UI5140_CODE_DESC, user_section, NONE, user_record, NONE, "code index out of range");
	}
	char bit = (char)(1 << (index & 7));
	if ((self.bits[index >> 3] & bit) && active(CODE_DESC_USER))
	{
		return d.fail(BUNDLE_INVALID, UI5140_CODE_DESC, user_section, NONE, user_record, NONE, "code has a second user (S-b)");
	}
	self.bits[index >> 3] |= bit;
	return OK;
}

// ---- Opcode rule ----------------------------------------------------------

<* Same rule as vocab::status_for: op ≥ table size → UNSUPPORTED; since > stamped ISA minor → BUNDLE_INVALID. *>
fn LoadStatus op_status_for(uint op, uint size, char since, ushort minor)
{
	if (op >= size && active(CODE_OPCODE_UNKNOWN)) return UNSUPPORTED;
	if (since > minor && active(CODE_OPCODE_SINCE)) return BUNDLE_INVALID;
	return OK;
}

fn uint value_kind_word(ValueKind k) @private
{
	switch (k)
	{
		case BOOL: return TYPE_B;
		case I64: return TYPE_I;
		case F64: return TYPE_F;
		case STRING: return TYPE_S;
		default: return TYPE_POISON;
	}
}

// ---- Verifier ---------------------------------------------------------------

struct Verifier @private
{
	CodeEnv* env;
	CodeDesc* desc;
	VerifyScratch* s;
	Diag* d;
	char[] code;
	uint index;
	uint base;
	uint n;
	uint k;
	uint pc;
	uint depth;
	uint effects;
	uint argc;
	char kind_bit;
	bool reachable;
	bool failed;
	LoadStatus status;
	uint[MAX_CODE_STACK] stack;
	uint[MAX_ARGS_PER_EVENT] args;
}

<*
 Verify one code unit: DESC fields, then decode (opcodes, operand bounds, instr count), then one forward pass of
 abstract interpretation (jumps are forward-only, so each instr is visited once; join states come from snapshots taken
 at the jumps). `code_bytes` = the whole CODE BYTES blob; `index` = DESC index (diag record). Returns OK or the first
 failure in `d` (`UI5140-5154`: section CODE, sub DESC + field offset, or sub BYTES + absolute byte offset).
*>
fn LoadStatus verify_code(char[] code_bytes, uint index, CodeDesc* desc, CodeEnv* env, VerifyScratch* s, Diag* d)
{
	Verifier v = { .env = env, .desc = desc, .s = s, .d = d, .index = index, .base = desc.off };
	if (!s.block) return d.fail(OUT_OF_MEMORY, UI5199_OUT_OF_MEMORY, SECTION_CODE, NONE, NONE, NONE, "verifier scratch not initialised");
	if (v.check_desc(code_bytes) && v.decode()) v.run();
	return v.failed ? v.status : OK;
}

<* Reject unless the check is disabled (mutation build). Returns true when the verify must stop. *>
fn bool Verifier.reject(&self, CheckId id, LoadStatus st, uint code, ushort sub, uint field, String msg)
{
	if (!active(id)) return false;
	self.failed = true;
	self.status = self.d.fail(st, code, SECTION_CODE, sub, self.index, field, msg);
	return true;
}

fn bool Verifier.dreject(&self, CheckId id, LoadStatus st, uint code, uint field, String msg)
	=> self.reject(id, st, code, SUB_CODE_DESC, field, msg);

fn bool Verifier.ireject(&self, CheckId id, uint code, String msg)
	=> self.reject(id, BUNDLE_INVALID, code, SUB_CODE_BYTES, self.base + self.pc, msg);

<* S-e: base kind known, reserved bits zero (else UNSUPPORTED); ref in range for its kind (else BUNDLE_INVALID). *>
fn bool Verifier.check_type(&self, uint w, ushort sub, uint field)
{
	uint base = type_base(w);
	if ((base > TYPE_M || (w & TYPE_RESERVED_MASK)) &&
		self.reject(CODE_TYPE_BASE, UNSUPPORTED, UI5153_TYPE_WORD, sub, field, "type word: unknown base kind or reserved bits")) return false;
	uint ref = type_ref(w);
	bool ref_ok = true;
	switch (base)
	{
		case TYPE_B..TYPE_S: ref_ok = ref == 0;
		case TYPE_H: ref_ok = ref != 0 && ref < self.env.strings.count;
		case TYPE_R..TYPE_M: ref_ok = ref < self.env.records.len;
	}
	if (!ref_ok && self.reject(CODE_TYPE_REF, BUNDLE_INVALID, UI5153_TYPE_WORD, sub, field, "type word: ref out of range")) return false;
	if ((base == TYPE_L || base == TYPE_M) && type_optional(w) &&
		self.reject(CODE_TYPE_OPTIONAL_LIST, BUNDLE_INVALID, UI5153_TYPE_WORD, sub, field, "type word: optional list / model")) return false;
	return true;
}

fn bool Verifier.check_desc(&self, char[] all)
{
	CodeDesc* c = self.desc;
	CodeEnv* env = self.env;
	if (c.kind > CODE_KIND_HANDLER && self.dreject(CODE_DESC_KIND, UNSUPPORTED, UI5140_CODE_DESC, 8, "DESC kind unknown")) return false;
	self.kind_bit = c.kind == CODE_KIND_HANDLER ? IN_HANDLER : IN_EXPR;
	if (c.kind != env.want_kind && self.dreject(CODE_DESC_WANT_KIND, BUNDLE_INVALID, UI5140_CODE_DESC, 8, "DESC kind differs from its user")) return false;
	if (c.flags && self.dreject(CODE_DESC_FLAGS, UNSUPPORTED, UI5140_CODE_DESC, 11, "DESC flags nonzero")) return false;
	if (c.comp != env.comp && self.dreject(CODE_DESC_COMP, BUNDLE_INVALID, UI5140_CODE_DESC, 16, "DESC comp is not its user's component")) return false;
	ulong end;
	if (!add_u64(c.off, c.bytes, &end) || end > all.len)
	{
		if (self.dreject(CODE_DESC_SLICE, BUNDLE_INVALID, UI5140_CODE_DESC, 0, "DESC off + bytes past CODE BYTES")) return false;
		self.code = {};
	}
	else
	{
		self.code = all[c.off:c.bytes];
	}
	if (c.bytes > MAX_CODE_ONE_BYTES && self.dreject(CODE_DESC_BYTES_CAP, BUNDLE_INVALID, UI5150_CODE_SIZE, 4, "code bytes over 32 KiB")) return false;
	if (c.instrs > MAX_CODE_INSTRS && self.dreject(CODE_DESC_INSTRS_CAP, BUNDLE_INVALID, UI5150_CODE_SIZE, 6, "code instrs over 4096")) return false;
	if (c.max_stack > MAX_CODE_STACK && self.dreject(CODE_DESC_STACK_CAP, BUNDLE_INVALID, UI5145_STACK_CAP, 9, "DESC max_stack over 64")) return false;
	if (c.scope_depth > MAX_EACH_NESTING && self.dreject(CODE_DESC_SCOPE_CAP, BUNDLE_INVALID, UI5148_ROW_SCOPE, 10, "DESC scope_depth over 8")) return false;
	if (c.scope_depth > env.row_depth && self.dreject(CODE_DESC_SCOPE_ENV, BUNDLE_INVALID, UI5148_ROW_SCOPE, 10, "DESC scope_depth deeper than its user's rows")) return false;
	if (c.kind == CODE_KIND_EXPR)
	{
		if (!self.check_type(c.result_type, SUB_CODE_DESC, 12)) return false;
		if (c.result_type != env.want_result && self.dreject(CODE_DESC_WANT_RESULT, BUNDLE_INVALID, UI5149_RESULT, 12, "DESC result_type differs from its user")) return false;
		if (c.arg_schema != ARG_SCHEMA_NONE && self.dreject(CODE_ARG_SCHEMA_EXPR, BUNDLE_INVALID, UI5154_EFFECTS, 20, "expression arg_schema is not NONE")) return false;
		return true;
	}
	if (c.result_type && self.dreject(CODE_DESC_HANDLER_RESULT, BUNDLE_INVALID, UI5149_RESULT, 12, "handler result_type nonzero")) return false;
	if (c.arg_schema != env.want_arg_schema && self.dreject(CODE_DESC_WANT_SCHEMA, BUNDLE_INVALID, UI5154_EFFECTS, 20, "DESC arg_schema differs from its user's event")) return false;
	return self.resolve_args();
}

<* I4 arg_schema → handler arg type words. NONE first; bit 31 = vocab event; else EVNT index. *>
fn bool Verifier.resolve_args(&self)
{
	uint schema = self.desc.arg_schema;
	CodeEnv* env = self.env;
	self.argc = 0;
	if (schema == ARG_SCHEMA_NONE) return true;
	if (schema & ARG_SCHEMA_VOCAB)
	{
		uint ev = schema & ~ARG_SCHEMA_VOCAB;
		LoadStatus st = vocab::check(Table.EVENT, ev, env.format_minor);
		if (st != OK && self.dreject(CODE_ARG_SCHEMA_VOCAB, st, UI5154_EFFECTS, 20, "arg_schema vocab event unknown to this format minor")) return false;
		if (ev >= vocab::EVENT_COUNT) return true;
		uint first = vocab::EVENT_ARG_FIRST[ev];
		uint n = vocab::EVENT_ARG_COUNT[ev];
		for (uint i = 0; i < n && i < MAX_ARGS_PER_EVENT; i++)
		{
			uint w = value_kind_word(vocab::EVENT_ARG_KIND[first + i]);
			self.args[self.argc++] = vocab::EVENT_ARG_OPTIONAL[first + i] && w != TYPE_POISON ? type_opt(w) : w;
		}
		return true;
	}
	if (schema >= env.events.len)
	{
		return !self.dreject(CODE_ARG_SCHEMA_EVENT, BUNDLE_INVALID, UI5154_EFFECTS, 20, "arg_schema EVNT index out of range");
	}
	FieldRange r = env.events[schema];
	for (uint i = 0; i < r.count && i < MAX_ARGS_PER_EVENT; i++)
	{
		ulong at = (ulong)r.first + i;
		self.args[self.argc++] = at < env.event_args.len ? env.event_args[at] : TYPE_POISON;
	}
	return true;
}

<* Decode pass: opcode + operand bounds, instr starts into scratch, actual count == declared count. *>
fn bool Verifier.decode(&self)
{
	char[] code = self.code;
	ushort[] offs = self.s.offs;
	uint n = 0;
	usz pc = 0;
	while (pc < code.len)
	{
		self.pc = (uint)pc;
		if (n >= MAX_CODE_INSTRS)
		{
			// Scratch bound (not a CheckId): only reachable when the DESC instrs cap is disabled.
			self.failed = true;
			self.status = self.d.fail(BUNDLE_INVALID, UI5150_CODE_SIZE, SECTION_CODE, SUB_CODE_BYTES, self.index, self.base + self.pc, "code has more than 4096 instrs (scratch bound)");
			return false;
		}
		char op = code[pc];
		usz size = 1;
		if (op == OP_INVALID)
		{
			if (self.ireject(CODE_OPCODE_ZERO, UI5141_OPCODE, "opcode 0 is invalid")) return false;
		}
		else
		{
			LoadStatus st = op_status_for(op, OP_COUNT, op < OP_COUNT ? OPS[op].since : 0, self.env.isa_minor);
			if (st != OK)
			{
				self.failed = true;
				self.status = self.d.fail(st, UI5141_OPCODE, SECTION_CODE, SUB_CODE_BYTES, self.index, self.base + self.pc,
					st == UNSUPPORTED ? "opcode past this reader's ISA table" : "opcode newer than the stamped ISA minor");
				return false;
			}
			if (op < OP_COUNT) size = instr_bytes(op);
		}
		if (size > code.len - pc)
		{
			if (self.ireject(CODE_OPERAND_TRUNC, UI5142_OPERAND, "operand truncated")) return false;
			break;
		}
		offs[n++] = (ushort)pc;
		pc += size;
	}
	offs[n] = (ushort)pc;
	self.n = n;
	if (n != self.desc.instrs && self.dreject(CODE_INSTR_COUNT, BUNDLE_INVALID, UI5150_CODE_SIZE, 6, "DESC instrs differs from the actual count")) return false;
	return true;
}

fn void Verifier.run(&self)
{
	VerifyScratch* s = self.s;
	uint n = self.n;
	if (n) s.snap_depth[:n] = NO_SNAP;
	self.reachable = true;
	self.depth = 0;
	for (uint k = 0; k < n; k++)
	{
		self.k = k;
		self.pc = s.offs[k];
		if (s.snap_depth[k] != NO_SNAP)
		{
			if (self.reachable)
			{
				if (!self.same_as_snap(k) && self.ireject(CODE_JOIN, UI5146_JOIN, "stack depth or types differ at a join")) return;
			}
			else
			{
				self.depth = s.snap_depth[k];
				self.stack[:self.depth] = s.snap[(usz)k * MAX_CODE_STACK:self.depth];
				self.reachable = true;
			}
		}
		else if (!self.reachable)
		{
			if (self.ireject(CODE_UNREACHABLE, UI5151_FLOW, "unreachable instruction")) return;
			self.reachable = true;
			self.depth = 0;
		}
		if (!self.step()) return;
	}
	if (self.reachable)
	{
		self.pc = s.offs[n];
		self.ireject(CODE_FALL_OFF, UI5151_FLOW, "code falls off the end (last reachable instr is not RET / END)");
	}
}

fn bool Verifier.same_as_snap(&self, uint k)
{
	uint sd = self.s.snap_depth[k];
	if (sd != self.depth) return false;
	return self.s.snap[(usz)k * MAX_CODE_STACK:sd] == self.stack[:sd];
}

<* Record the current stack as the state at this jump's target (first jump) or compare with it (later jumps). *>
fn bool Verifier.jump(&self)
{
	ushort[] offs = self.s.offs;
	uint target = (uint)offs[self.k + 1] + rd16(self.code, (usz)self.pc + 1);
	uint lo = self.k + 1;
	uint hi = self.n;
	while (lo < hi)
	{
		uint mid = lo + (hi - lo) / 2;
		if (offs[mid] < target)
		{
			lo = mid + 1;
		}
		else
		{
			hi = mid;
		}
	}
	if (lo >= self.n || offs[lo] != target)
	{
		return !self.ireject(CODE_JUMP_TARGET, UI5143_JUMP, "jump target is not an instruction start inside the code");
	}
	usz at = (usz)lo * MAX_CODE_STACK;
	if (self.s.snap_depth[lo] == NO_SNAP)
	{
		self.s.snap_depth[lo] = (char)self.depth;
		self.s.snap[at:self.depth] = self.stack[:self.depth];
		return true;
	}
	if (!self.same_as_snap(lo)) return !self.ireject(CODE_JOIN, UI5146_JOIN, "stack depth or types differ at a join");
	return true;
}

fn bool Verifier.push(&self, uint w)
{
	if (self.depth >= self.desc.max_stack && self.ireject(CODE_STACK_CAP, UI5145_STACK_CAP, "stack exceeds DESC max_stack")) return false;
	if (self.depth < MAX_CODE_STACK) self.stack[self.depth++] = w;   // hard bound; only past it with checks disabled
	return true;
}

fn bool Verifier.pop(&self, uint* out)
{
	if (self.depth == 0)
	{
		*out = TYPE_POISON;
		return !self.ireject(CODE_STACK_UNDERFLOW, UI5144_STACK_TYPE, "stack underflow");
	}
	*out = self.stack[--self.depth];
	return true;
}

fn bool Verifier.pop_exact(&self, uint want)
{
	uint w;
	if (!self.pop(&w)) return false;
	if (w != want && self.ireject(CODE_STACK_TYPE, UI5144_STACK_TYPE, "operand type mismatch")) return false;
	return true;
}

fn bool Verifier.unop(&self, uint arg, uint result) => self.pop_exact(arg) && self.push(result);
fn bool Verifier.binop(&self, uint arg, uint result) => self.pop_exact(arg) && self.pop_exact(arg) && self.push(result);

<* Pop a value that must be optional (COAL / HAS). *>
fn bool Verifier.pop_optional(&self, uint* out)
{
	if (!self.pop(out)) return false;
	if ((*out == TYPE_POISON || !type_optional(*out)) && self.ireject(CODE_STACK_TYPE, UI5144_STACK_TYPE, "COAL / HAS needs an optional")) return false;
	return true;
}

macro bool is_list_word(uint w) => w != TYPE_POISON && (type_base(w) == TYPE_L || type_base(w) == TYPE_M);

fn uint Verifier.field_type(&self, uint record_word, uint f)
{
	CodeEnv* env = self.env;
	if (record_word == TYPE_POISON) return TYPE_POISON;
	uint rec = type_ref(record_word);
	if (rec >= env.records.len) return TYPE_POISON;
	FieldRange r = env.records[rec];
	if (f >= r.count)
	{
		self.ireject(CODE_OPERAND_FIELD, UI5142_OPERAND, "field index past the record");
		return TYPE_POISON;
	}
	ulong at = (ulong)r.first + f;
	return at < env.field_types.len ? env.field_types[at] : TYPE_POISON;
}

fn bool Verifier.effect(&self)
{
	self.effects++;
	if (self.effects > MAX_HANDLER_EFFECTS && self.ireject(CODE_EFFECTS, UI5154_EFFECTS, "handler STORE + EMIT over 32")) return false;
	return true;
}

<* Type one instruction at self.pc (decode proved the opcode and operand bytes). *>
fn bool Verifier.step(&self)
{
	char[] c = self.code;
	CodeEnv* env = self.env;
	usz o = (usz)self.pc + 1;
	char op = c[self.pc];
	if (op == OP_INVALID || op >= OP_COUNT) return true;   // only with the opcode checks disabled
	if (!(OPS[op].kinds & self.kind_bit) && self.ireject(CODE_OP_KIND, UI5147_OP_KIND, "op not allowed in this code kind")) return false;
	switch (op)
	{
		case OP_PUSH_B:
			if (c[o] > 1 && self.ireject(CODE_OPERAND_BOOL, UI5142_OPERAND, "PUSH_B operand not 0 or 1")) return false;
			return self.push(TYPE_B);
		case OP_PUSH_I:
			if (rd16(c, o) >= env.i64_count && self.ireject(CODE_OPERAND_CONST, UI5142_OPERAND, "i64 constant index out of range")) return false;
			return self.push(TYPE_I);
		case OP_PUSH_F:
			if (rd16(c, o) >= env.f64_count && self.ireject(CODE_OPERAND_CONST, UI5142_OPERAND, "f64 constant index out of range")) return false;
			return self.push(TYPE_F);
		case OP_PUSH_S:
			if (rd32(c, o) >= env.strings.count && self.ireject(CODE_OPERAND_STRING, UI5142_OPERAND, "string id out of range")) return false;
			return self.push(TYPE_S);
		case OP_PUSH_NONE:
			uint t = rd32(c, o);
			if (!self.check_type(t, SUB_CODE_BYTES, self.base + self.pc)) return false;
			if (!type_optional(t) && self.ireject(CODE_TYPE_NOT_OPTIONAL, UI5153_TYPE_WORD, "PUSH_NONE / EQ_O type is not optional")) return false;
			return self.push(t);
		case OP_SLOT:
			ushort sl = rd16(c, o);
			if (sl >= env.slot_types.len)
			{
				if (self.ireject(CODE_OPERAND_SLOT, UI5142_OPERAND, "slot index out of range")) return false;
				return self.push(TYPE_POISON);
			}
			return self.push(env.slot_types[sl]);
		case OP_ROW:
			char d = c[o];
			if (d >= self.desc.scope_depth && self.ireject(CODE_ROW_SCOPE, UI5148_ROW_SCOPE, "ROW depth outside the code's row scope")) return false;
			return self.push(d < env.row_depth && d < MAX_EACH_NESTING ? type_word(TYPE_R, env.row_records[d]) : TYPE_POISON);
		case OP_FIELD:
		case OP_OFIELD:
			uint r;
			if (!self.pop(&r)) return false;
			bool opt = op == OP_OFIELD;
			if ((r == TYPE_POISON || type_base(r) != TYPE_R || type_optional(r) != opt) &&
				self.ireject(CODE_STACK_TYPE, UI5144_STACK_TYPE, "FIELD needs a record, OFIELD an optional record")) return false;
			uint ft = self.field_type(r, rd16(c, o));
			if (self.failed) return false;
			return self.push(opt && ft != TYPE_POISON ? type_opt(ft) : ft);
		case OP_ARG:
			char i = c[o];
			if (i >= self.argc)
			{
				if (self.ireject(CODE_OPERAND_ARG, UI5142_OPERAND, "ARG index past the event's args")) return false;
				return self.push(TYPE_POISON);
			}
			return self.push(self.args[i]);
		case OP_ADD_I..OP_MOD_I: return self.binop(TYPE_I, TYPE_I);
		case OP_NEG_I: return self.unop(TYPE_I, TYPE_I);
		case OP_ADD_F..OP_MOD_F: return self.binop(TYPE_F, TYPE_F);
		case OP_NEG_F: return self.unop(TYPE_F, TYPE_F);
		case OP_CAT: return self.binop(TYPE_S, TYPE_S);
		case OP_EQ_B: return self.binop(TYPE_B, TYPE_B);
		case OP_EQ_I: return self.binop(TYPE_I, TYPE_B);
		case OP_EQ_F: return self.binop(TYPE_F, TYPE_B);
		case OP_EQ_S: return self.binop(TYPE_S, TYPE_B);
		case OP_EQ_H:
			uint a;
			uint b;
			if (!self.pop(&b) || !self.pop(&a)) return false;
			bool both_h = a != TYPE_POISON && b != TYPE_POISON && type_base(a) == TYPE_H && type_base(b) == TYPE_H &&
				!type_optional(a) && !type_optional(b);
			if (!both_h && self.ireject(CODE_STACK_TYPE, UI5144_STACK_TYPE, "EQ_H needs two handles")) return false;
			if (both_h && a != b && self.ireject(CODE_EQ_HANDLE, UI5144_STACK_TYPE, "EQ_H on different handle kinds")) return false;
			return self.push(TYPE_B);
		case OP_EQ_O:
			uint t = rd32(c, o);
			if (!self.check_type(t, SUB_CODE_BYTES, self.base + self.pc)) return false;
			if (!type_optional(t) && self.ireject(CODE_TYPE_NOT_OPTIONAL, UI5153_TYPE_WORD, "PUSH_NONE / EQ_O type is not optional")) return false;
			if (type_base(t) >= TYPE_R && self.ireject(CODE_EQ_RECORD, UI5144_STACK_TYPE, "EQ_O on a record / list type")) return false;
			return self.binop(t, TYPE_B);
		case OP_LT_I:
		case OP_LE_I: return self.binop(TYPE_I, TYPE_B);
		case OP_LT_F:
		case OP_LE_F: return self.binop(TYPE_F, TYPE_B);
		case OP_NOT: return self.unop(TYPE_B, TYPE_B);
		case OP_JMP:
			if (!self.jump()) return false;
			self.reachable = false;
			return true;
		case OP_JF:
			return self.pop_exact(TYPE_B) && self.jump();
		case OP_AND:
		case OP_OR:
			// Jump path keeps the deciding bool; fall-through pops it.
			if (!self.pop_exact(TYPE_B) || !self.push(TYPE_B) || !self.jump()) return false;
			uint w;
			return self.pop(&w);
		case OP_COAL:
			// Present: unwrap + jump (T on the jump path); absent: pop, fall into the default.
			uint t;
			if (!self.pop_optional(&t)) return false;
			if (!self.push(t == TYPE_POISON ? t : t & ~TYPE_OPTIONAL) || !self.jump()) return false;
			uint w;
			return self.pop(&w);
		case OP_HAS:
			uint t;
			return self.pop_optional(&t) && self.push(TYPE_B);
		case OP_WRAP:
			uint t;
			if (!self.pop(&t)) return false;
			if (is_list_word(t) && self.ireject(CODE_LIST_USE, UI5144_STACK_TYPE, "list / model used outside len / empty")) return false;
			if (type_optional(t) && self.ireject(CODE_WRAP_OPTIONAL, UI5144_STACK_TYPE, "WRAP of an optional")) return false;
			return self.push(t == TYPE_POISON ? t : type_opt(t));
		case OP_I2F: return self.unop(TYPE_I, TYPE_F);
		case OP_F2I: return self.unop(TYPE_F, TYPE_I);
		case OP_STR_B: return self.unop(TYPE_B, TYPE_S);
		case OP_STR_I: return self.unop(TYPE_I, TYPE_S);
		case OP_STR_F: return self.unop(TYPE_F, TYPE_S);
		case OP_FMT_I:
		case OP_FMT_F:
			if (!self.check_fmt(op, rd32(c, o))) return false;
			return self.unop(op == OP_FMT_I ? TYPE_I : TYPE_F, TYPE_S);
		case OP_CALL:
			return self.call(c[o]);
		case OP_RET:
			self.reachable = false;
			if (self.depth != 1 && self.ireject(CODE_RESULT, UI5149_RESULT, "RET stack is not exactly [result]")) return false;
			uint t;
			if (!self.pop(&t)) return false;
			if (is_list_word(t) && self.ireject(CODE_LIST_USE, UI5144_STACK_TYPE, "list / model used outside len / empty")) return false;
			if (t != self.desc.result_type && self.ireject(CODE_RESULT, UI5149_RESULT, "RET type differs from DESC result_type")) return false;
			return true;
		case OP_STORE:
			ushort sl = rd16(c, o);
			uint want = TYPE_POISON;
			if (sl >= env.slot_types.len)
			{
				if (self.ireject(CODE_OPERAND_SLOT, UI5142_OPERAND, "slot index out of range")) return false;
			}
			else
			{
				want = env.slot_types[sl];
				bool kind_ok = sl < env.slot_kinds.len && env.slot_kinds[sl] == SlotKind.STATE;
				if ((!kind_ok || is_list_word(want)) &&
					self.ireject(CODE_STORE_TARGET, UI5142_OPERAND, "STORE target is not an own @state of a storable type")) return false;
			}
			return self.pop_exact(want) && self.effect();
		case OP_EMIT:
			return self.emit_event(rd16(c, o), c[o + 2]);
		case OP_END:
			self.reachable = false;
			if (self.depth != 0 && self.ireject(CODE_END_EMPTY, UI5149_RESULT, "END with a nonempty stack")) return false;
			return true;
		default:
			unreachable("opcode %d has no verifier rule", op);
	}
}

fn bool Verifier.check_fmt(&self, char op, uint sid)
{
	if (sid >= self.env.strings.count) return !self.ireject(CODE_OPERAND_STRING, UI5142_OPERAND, "string id out of range");
	String spec = self.env.strings.get(sid) ?? "";
	if (spec.len > FMT_SPEC_MAX_BYTES && self.ireject(CODE_FMT_LEN, UI5152_FMT_SPEC, "fmt spec over 5 bytes (S-d)")) return false;
	FmtSpec? fs = parse_fmt_spec(spec);
	if (catch fs) return !self.ireject(CODE_FMT_PARSE, UI5152_FMT_SPEC, "fmt spec does not parse");
	bool fits = op == OP_FMT_I ? fs.for_i64() : fs.for_f64();
	if (!fits && self.ireject(CODE_FMT_KIND, UI5152_FMT_SPEC, "fmt spec does not fit the operand type")) return false;
	return true;
}

fn bool Verifier.call(&self, char b)
{
	LoadStatus st = vocab::check(Table.BUILTIN, b, self.env.isa_minor);
	if (st != OK && active(CODE_OPERAND_BUILTIN))
	{
		self.failed = true;
		self.status = self.d.fail(st, UI5142_OPERAND, SECTION_CODE, SUB_CODE_BYTES, self.index, self.base + self.pc, "CALL builtin unknown to the stamped ISA minor");
		return false;
	}
	if (b >= vocab::BUILTIN_COUNT) return self.push(TYPE_POISON);
	uint first = vocab::BUILTIN_PARAM_FIRST[b];
	for (uint i = vocab::BUILTIN_PARAM_COUNT[b]; i > 0; i--)
	{
		ValueKind kind = vocab::BUILTIN_PARAMS[first + i - 1];
		if (kind == ValueKind.LIST)
		{
			// The only consumer of L / M values (len_l / empty_l).
			uint w;
			if (!self.pop(&w)) return false;
			if ((!is_list_word(w) || type_optional(w)) && self.ireject(CODE_STACK_TYPE, UI5144_STACK_TYPE, "operand type mismatch")) return false;
			continue;
		}
		if (!self.pop_exact(value_kind_word(kind))) return false;
	}
	return self.push(value_kind_word(vocab::BUILTIN_RESULT[b]));
}

fn bool Verifier.emit_event(&self, ushort ev, char n)
{
	CodeEnv* env = self.env;
	ulong g = (ulong)env.own_event_first + ev;
	if (ev >= env.own_event_count || g >= env.events.len)
	{
		if (self.ireject(CODE_OPERAND_EVENT, UI5142_OPERAND, "EMIT event index out of range")) return false;
		for (uint i = 0; i < n; i++)
		{
			uint w;
			if (!self.pop(&w)) return false;
		}
		return self.effect();
	}
	FieldRange r = env.events[g];
	if (n != r.count && self.ireject(CODE_EMIT_ARITY, UI5142_OPERAND, "EMIT n differs from the event's arg count")) return false;
	for (uint i = n; i > 0; i--)
	{
		ulong at = (ulong)r.first + i - 1;
		uint want = i - 1 < r.count && at < env.event_args.len ? env.event_args[at] : TYPE_POISON;
		if (is_list_word(want) && self.ireject(CODE_LIST_USE, UI5144_STACK_TYPE, "list / model passed as an EMIT arg")) return false;
		if (!self.pop_exact(want)) return false;
	}
	return self.effect();
}
