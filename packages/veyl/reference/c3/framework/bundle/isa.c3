// Expression ISA v1 (isa 1.0): opcode table, code encoder (CodeBuilder), CODE DESC record, disassembler.
// Spec: docs/architecture/framework-bundle.md §Expression ISA v1, §Sections (CODE DESC), §Clarifications 2026-11-13.
// The OPS table is the opcode numbering (I3): dense u8 in ISA table row order, 0 invalid; new ops only append.
// One table drives encoder, verifier (verify.c3), disassembler and later the VM / AOT.
// Framework layer (R1): imports std + fw::bundle only.
module fw::bundle;
import fw::bundle::vocab;

// ---- Opcodes (I3) ----------------------------------------------------------

const char OP_INVALID = 0;
const char OP_PUSH_B = 1;
const char OP_PUSH_I = 2;
const char OP_PUSH_F = 3;
const char OP_PUSH_S = 4;
const char OP_PUSH_NONE = 5;
const char OP_SLOT = 6;
const char OP_ROW = 7;
const char OP_FIELD = 8;
const char OP_OFIELD = 9;
const char OP_ARG = 10;
const char OP_ADD_I = 11;
const char OP_SUB_I = 12;
const char OP_MUL_I = 13;
const char OP_DIV_I = 14;
const char OP_MOD_I = 15;
const char OP_NEG_I = 16;
const char OP_ADD_F = 17;
const char OP_SUB_F = 18;
const char OP_MUL_F = 19;
const char OP_DIV_F = 20;
const char OP_MOD_F = 21;
const char OP_NEG_F = 22;
const char OP_CAT = 23;
const char OP_EQ_B = 24;
const char OP_EQ_I = 25;
const char OP_EQ_F = 26;
const char OP_EQ_S = 27;
const char OP_EQ_H = 28;
const char OP_EQ_O = 29;
const char OP_LT_I = 30;
const char OP_LE_I = 31;
const char OP_LT_F = 32;
const char OP_LE_F = 33;
const char OP_NOT = 34;
const char OP_JMP = 35;
const char OP_JF = 36;
const char OP_AND = 37;
const char OP_OR = 38;
const char OP_COAL = 39;
const char OP_HAS = 40;
const char OP_WRAP = 41;
const char OP_I2F = 42;
const char OP_F2I = 43;
const char OP_STR_B = 44;
const char OP_STR_I = 45;
const char OP_STR_F = 46;
const char OP_FMT_I = 47;
const char OP_FMT_F = 48;
const char OP_CALL = 49;
const char OP_RET = 50;
const char OP_STORE = 51;
const char OP_EMIT = 52;
const char OP_END = 53;

<* Operand layout after the opcode byte (LE, unaligned). JUMP = u16 forward offset from the next instruction. *>
enum Operands : char
{
	NONE,
	U8,
	U16,
	U32,
	JUMP,
	U16_U8,
}

// Code kinds an op is legal in (DESC kind 0 = EXPR, 1 = HANDLER).
const char IN_EXPR = 1;
const char IN_HANDLER = 2;
const char IN_BOTH = IN_EXPR | IN_HANDLER;

const char POPS_VARIABLE = 0xFF;   // CALL (builtin params), EMIT (n operand)

<*
 One ISA row. `pops` / `pushes` = stack effect on the fall-through path (AND / OR / COAL keep the value and jump on
 the other path; JF pops on both). `since` = ISA minor that added the op (same rule as vocab rows).
*>
struct OpInfo
{
	String name;
	Operands operands;
	char pops;
	char pushes;
	char kinds;
	char since;
}

const OpInfo[*] OPS = {
	{ "INVALID", Operands.NONE, 0, 0, 0, 0 },
	{ "PUSH_B", Operands.U8, 0, 1, IN_BOTH, 0 },
	{ "PUSH_I", Operands.U16, 0, 1, IN_BOTH, 0 },
	{ "PUSH_F", Operands.U16, 0, 1, IN_BOTH, 0 },
	{ "PUSH_S", Operands.U32, 0, 1, IN_BOTH, 0 },
	{ "PUSH_NONE", Operands.U32, 0, 1, IN_BOTH, 0 },
	{ "SLOT", Operands.U16, 0, 1, IN_BOTH, 0 },
	{ "ROW", Operands.U8, 0, 1, IN_BOTH, 0 },
	{ "FIELD", Operands.U16, 1, 1, IN_BOTH, 0 },
	{ "OFIELD", Operands.U16, 1, 1, IN_BOTH, 0 },
	{ "ARG", Operands.U8, 0, 1, IN_HANDLER, 0 },
	{ "ADD_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "SUB_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "MUL_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "DIV_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "MOD_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "NEG_I", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "ADD_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "SUB_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "MUL_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "DIV_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "MOD_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "NEG_F", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "CAT", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "EQ_B", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "EQ_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "EQ_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "EQ_S", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "EQ_H", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "EQ_O", Operands.U32, 2, 1, IN_BOTH, 0 },
	{ "LT_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "LE_I", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "LT_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "LE_F", Operands.NONE, 2, 1, IN_BOTH, 0 },
	{ "NOT", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "JMP", Operands.JUMP, 0, 0, IN_BOTH, 0 },
	{ "JF", Operands.JUMP, 1, 0, IN_BOTH, 0 },
	{ "AND", Operands.JUMP, 1, 0, IN_BOTH, 0 },
	{ "OR", Operands.JUMP, 1, 0, IN_BOTH, 0 },
	{ "COAL", Operands.JUMP, 1, 0, IN_BOTH, 0 },
	{ "HAS", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "WRAP", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "I2F", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "F2I", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "STR_B", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "STR_I", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "STR_F", Operands.NONE, 1, 1, IN_BOTH, 0 },
	{ "FMT_I", Operands.U32, 1, 1, IN_BOTH, 0 },
	{ "FMT_F", Operands.U32, 1, 1, IN_BOTH, 0 },
	{ "CALL", Operands.U8, POPS_VARIABLE, 1, IN_BOTH, 0 },
	{ "RET", Operands.NONE, 1, 0, IN_EXPR, 0 },
	{ "STORE", Operands.U16, 1, 0, IN_HANDLER, 0 },
	{ "EMIT", Operands.U16_U8, POPS_VARIABLE, 0, IN_HANDLER, 0 },
	{ "END", Operands.NONE, 0, 0, IN_HANDLER, 0 },
};

const uint OP_COUNT = OPS.len;   // table size: opcode ≥ OP_COUNT → UNSUPPORTED

fn usz operand_bytes(Operands o)
{
	switch (o)
	{
		case NONE: return 0;
		case U8: return 1;
		case U16: return 2;
		case JUMP: return 2;
		case U32: return 4;
		case U16_U8: return 3;
	}
}

<* Total instruction size for a known opcode (`op` < OP_COUNT). *>
fn usz instr_bytes(char op) => 1 + operand_bytes(OPS[op].operands);

fn bool is_jump(char op) => op < OP_COUNT && OPS[op].operands == Operands.JUMP;
fn bool ends_flow(char op) => op == OP_JMP || op == OP_RET || op == OP_END;

// ---- CODE DESC record (24 B, §Sections) ------------------------------------

const ushort SUB_CODE_DESC = 1;
const ushort SUB_CODE_BYTES = 2;
const usz CODE_DESC_SIZE = 24;
const char CODE_KIND_EXPR = 0;
const char CODE_KIND_HANDLER = 1;
const uint ARG_SCHEMA_NONE = 0xFFFF_FFFF;
const uint ARG_SCHEMA_VOCAB = 0x8000_0000;   // I4: bit 31 set = vocab event id in the low 31 bits

<* `u32 off, u16 bytes, u16 instrs, u8 kind, u8 max_stack, u8 scope_depth, u8 flags, u32 result_type, u32 comp,
   u32 arg_schema`. *>
struct CodeDesc
{
	uint off;
	ushort bytes;
	ushort instrs;
	char kind;
	char max_stack;
	char scope_depth;
	char flags;
	uint result_type;
	uint comp;
	uint arg_schema;
}

<* Decode one DESC record. `rec` must hold ≥ 24 bytes (the container proved rec_size ≥ 24). *>
fn void decode_desc(char[] rec, CodeDesc* out)
{
	out.off = rd32(rec, 0);
	out.bytes = rd16(rec, 4);
	out.instrs = rd16(rec, 6);
	out.kind = rec[8];
	out.max_stack = rec[9];
	out.scope_depth = rec[10];
	out.flags = rec[11];
	out.result_type = rd32(rec, 12);
	out.comp = rd32(rec, 16);
	out.arg_schema = rd32(rec, 20);
}

fn void encode_desc(char[] rec, CodeDesc* d)
{
	wr32(rec, 0, d.off);
	wr16(rec, 4, d.bytes);
	wr16(rec, 6, d.instrs);
	rec[8] = d.kind;
	rec[9] = d.max_stack;
	rec[10] = d.scope_depth;
	rec[11] = d.flags;
	wr32(rec, 12, d.result_type);
	wr32(rec, 16, d.comp);
	wr32(rec, 20, d.arg_schema);
}

// ---- Type words (I1) -------------------------------------------------------

const uint TYPE_B = 0;
const uint TYPE_I = 1;
const uint TYPE_F = 2;
const uint TYPE_S = 3;
const uint TYPE_H = 4;
const uint TYPE_R = 5;
const uint TYPE_L = 6;
const uint TYPE_M = 7;
const uint TYPE_BASE_MASK = 0x0F;
const uint TYPE_RESERVED_MASK = 0x70;
const uint TYPE_OPTIONAL = 0x80;
const uint TYPE_REF_SHIFT = 8;
const uint TYPE_POISON = 0xFFFF_FFFF;   // verifier-internal: never a valid word (reserved bits set)

macro uint type_base(uint w) => w & TYPE_BASE_MASK;
macro bool type_optional(uint w) => (w & TYPE_OPTIONAL) != 0;
macro uint type_ref(uint w) => w >> TYPE_REF_SHIFT;
macro uint type_word(uint base, uint ref = 0, bool optional = false) => base | (optional ? TYPE_OPTIONAL : 0) | ref << TYPE_REF_SHIFT;
macro uint type_opt(uint w) => w | TYPE_OPTIONAL;

// ---- Encoder ---------------------------------------------------------------

excuse { CODE_BUILD_INVALID }

const uint MAX_LABELS = MAX_CODE_INSTRS;

<* Finished code: `bytes` is a view into the builder (valid until reset / free). *>
struct CodeOut
{
	char[] bytes;
	ushort instrs;
	char max_stack;
}

<*
 Code encoder. Emits ops in order, tracks the instruction count (= cost, framework-language.md §Clarifications) and the
 stack depth (max over the fall-through and jump paths). Forward labels: `label()` → `jump(op, l)` → `bind(l)`;
 `finish()` patches every jump. Misuse (unbound label, offset > u16, depth below 0, > 4096 labels, OOM) is sticky and
 makes `finish` fail; the encoder never checks types (the verifier does).
*>
struct CodeBuilder
{
	ByteBuf buf;
	uint instrs;
	int depth;
	int max_depth;
	bool reachable;
	bool bad;
	uint label_count;
	uint patch_count;
	uint[] label_pc;      // bound pc or NONE
	uint[] label_depth;   // depth recorded by the first jump / bind, NONE = none yet
	uint[] patch_at;      // byte offset of a jump's u16 operand
	uint[] patch_label;
}

fn void CodeBuilder.init(&self, Allocator allocator)
{
	*self = {};
	self.buf.init(allocator);
	self.reachable = true;
	uint[]? a = alloc_u32(allocator, (usz)MAX_LABELS * 4);
	if (catch a)
	{
		self.bad = true;
		return;
	}
	self.label_pc = a[:MAX_LABELS];
	self.label_depth = a[MAX_LABELS:MAX_LABELS];
	self.patch_at = a[MAX_LABELS * 2:MAX_LABELS];
	self.patch_label = a[MAX_LABELS * 3:MAX_LABELS];
}

fn void CodeBuilder.free(&self)
{
	if (self.label_pc.len) alloc::free(self.buf.alloc, self.label_pc.ptr);
	self.buf.free();
	*self = {};
}

<* Start a new code; keeps the allocations. *>
fn void CodeBuilder.reset(&self)
{
	self.buf.len = 0;
	self.buf.oom = false;
	self.instrs = 0;
	self.depth = 0;
	self.max_depth = 0;
	self.reachable = true;
	self.bad = !self.label_pc.len;
	self.label_count = 0;
	self.patch_count = 0;
}

fn void CodeBuilder.adjust(&self, int pops, int pushes)
{
	self.depth -= pops;
	if (self.depth < 0)
	{
		self.bad = true;
		self.depth = 0;
	}
	self.depth += pushes;
	if (self.depth > self.max_depth) self.max_depth = self.depth;
}

<* Emit op `op` with operands `a` (first) and `b` (EMIT n). Stack effect from OPS; CALL pops its builtin's params. *>
fn void CodeBuilder.emit(&self, char op, uint a = 0, uint b = 0)
{
	if (op == OP_INVALID || op >= OP_COUNT || is_jump(op))
	{
		self.bad = true;
		return;
	}
	OpInfo* info = &OPS[op];
	// Operands must fit their encoded width; a CALL must name a known builtin (no silent truncation).
	bool fits;
	switch (info.operands)
	{
		case NONE: fits = a == 0 && b == 0;
		case U8: fits = a <= 0xFF && b == 0;
		case U16: fits = a <= 0xFFFF && b == 0;
		case U32: fits = b == 0;
		case JUMP: fits = false;
		case U16_U8: fits = a <= 0xFFFF && b <= 0xFF;
	}
	if (op == OP_CALL && a >= vocab::BUILTIN_COUNT) fits = false;
	if (!fits)
	{
		self.bad = true;
		return;
	}
	self.buf.u8(op);
	switch (info.operands)
	{
		case NONE: break;
		case U8: self.buf.u8((char)a);
		case U16: self.buf.u16((ushort)a);
		case U32: self.buf.u32(a);
		case JUMP: unreachable();
		case U16_U8:
			self.buf.u16((ushort)a);
			self.buf.u8((char)b);
	}
	self.instrs++;
	int pops = info.pops;
	if (op == OP_CALL) pops = a < vocab::BUILTIN_COUNT ? (int)vocab::BUILTIN_PARAM_COUNT[a] : 0;
	if (op == OP_EMIT) pops = (int)b;
	self.adjust(pops, info.pushes);
	if (ends_flow(op)) self.reachable = false;
}

<* New forward label (bind it later, after every jump to it). *>
fn uint CodeBuilder.label(&self)
{
	if (self.label_count >= MAX_LABELS)
	{
		self.bad = true;
		return 0;
	}
	uint l = self.label_count++;
	self.label_pc[l] = NONE;
	self.label_depth[l] = NONE;
	return l;
}

<* Jump op (JMP / JF / AND / OR / COAL) to `label`. The jump path keeps the value for AND / OR / COAL. *>
fn void CodeBuilder.jump(&self, char op, uint label)
{
	if (!is_jump(op) || label >= self.label_count || self.label_pc[label] != NONE || self.patch_count >= MAX_LABELS)
	{
		self.bad = true;
		return;
	}
	self.buf.u8(op);
	self.patch_at[self.patch_count] = (uint)self.buf.len;
	self.patch_label[self.patch_count] = label;
	self.patch_count++;
	self.buf.u16(0);
	self.instrs++;
	int jump_depth = op == OP_JF ? self.depth - 1 : self.depth;
	self.note_label_depth(label, jump_depth);
	self.adjust(OPS[op].pops, 0);
	if (op == OP_JMP) self.reachable = false;
}

fn void CodeBuilder.note_label_depth(&self, uint label, int d)
{
	if (d < 0)
	{
		self.bad = true;
		return;
	}
	if (self.label_depth[label] == NONE)
	{
		self.label_depth[label] = (uint)d;
	}
	else if (self.label_depth[label] != (uint)d)
	{
		self.bad = true;
	}
}

<* Bind `label` at the current position. After JMP / RET / END the depth continues from the jumps to it. *>
fn void CodeBuilder.bind(&self, uint label)
{
	if (label >= self.label_count || self.label_pc[label] != NONE)
	{
		self.bad = true;
		return;
	}
	self.label_pc[label] = (uint)self.buf.len;
	if (self.reachable)
	{
		self.note_label_depth(label, self.depth);
	}
	else if (self.label_depth[label] != NONE)
	{
		self.depth = (int)self.label_depth[label];
		self.reachable = true;
	}
}

<* Append raw bytes (test fixtures: malformed operands, unknown opcodes). Not counted, not tracked. *>
fn void CodeBuilder.raw(&self, char[] bytes) => self.buf.put(bytes);

<* Patch every jump and return the code. Fails on misuse, unbound label, offset > u16, > 32 KiB or > 4096 instrs. *>
fn CodeOut? CodeBuilder.finish(&self)
{
	if (self.bad || self.buf.oom) return CODE_BUILD_INVALID~;
	char[] v = self.buf.view();
	for (uint i = 0; i < self.patch_count; i++)
	{
		uint target = self.label_pc[self.patch_label[i]];
		uint next = self.patch_at[i] + 2;
		if (target == NONE || target < next || target - next > 0xFFFF) return CODE_BUILD_INVALID~;
		wr16(v, self.patch_at[i], (ushort)(target - next));
	}
	if (v.len > MAX_CODE_ONE_BYTES || self.instrs > MAX_CODE_INSTRS || self.max_depth > 255) return CODE_BUILD_INVALID~;
	return { v, (ushort)self.instrs, (char)self.max_depth };
}

// ---- Disassembler ------------------------------------------------------------

<*
 One line per instruction: `pppp  NAME operands`. Jumps print `+off -> target`, CALL the builtin name, type words in
 hex. Never reads past `code`: an unknown opcode prints `.byte 0xNN` and a truncated operand `.trunc` (then stops).
*>
fn void disasm(char[] code, ByteBuf* out)
{
	usz pc = 0;
	while (pc < code.len)
	{
		char op = code[pc];
		put_dec_pad(out, pc, 4);
		put_str(out, "  ");
		if (op == OP_INVALID || op >= OP_COUNT)
		{
			put_str(out, ".byte 0x");
			put_hex(out, op, 2);
			put_str(out, "\n");
			pc++;
			continue;
		}
		OpInfo* info = &OPS[op];
		usz size = instr_bytes(op);
		put_str(out, info.name);
		if (size > code.len - pc)
		{
			put_str(out, " .trunc\n");
			return;
		}
		usz o = pc + 1;
		switch (info.operands)
		{
			case NONE: break;
			case U8:
				put_str(out, " ");
				put_dec(out, code[o]);
				if (op == OP_CALL && code[o] < vocab::BUILTIN_COUNT)
				{
					put_str(out, " ");
					put_str(out, vocab::BUILTIN_NAMES[code[o]]);
				}
			case U16:
				put_str(out, " ");
				put_dec(out, rd16(code, o));
			case U32:
				put_str(out, " ");
				if (op == OP_PUSH_NONE || op == OP_EQ_O)
				{
					put_str(out, "0x");
					put_hex(out, rd32(code, o), 8);
				}
				else
				{
					put_dec(out, rd32(code, o));
				}
			case JUMP:
				ushort off = rd16(code, o);
				put_str(out, " +");
				put_dec(out, off);
				put_str(out, " -> ");
				put_dec_pad(out, pc + size + off, 4);
			case U16_U8:
				put_str(out, " ");
				put_dec(out, rd16(code, o));
				put_str(out, " ");
				put_dec(out, code[o + 2]);
		}
		put_str(out, "\n");
		pc += size;
	}
}

fn void put_str(ByteBuf* out, String s) @private => out.put((char[])s);

fn void put_dec(ByteBuf* out, ulong v) @private => put_dec_pad(out, v, 1);

fn void put_dec_pad(ByteBuf* out, ulong v, usz width) @private
{
	char[20] d;
	usz n = 0;
	do
	{
		d[n++] = (char)('0' + v % 10);
		v /= 10;
	} while (v);
	while (width > n)
	{
		out.u8('0');
		width--;
	}
	while (n) out.u8(d[--n]);
}

fn void put_hex(ByteBuf* out, ulong v, usz digits) @private
{
	const char[16] HEX = "0123456789abcdef";
	while (digits)
	{
		digits--;
		out.u8(HEX[(v >> (digits * 4)) & 15]);
	}
}
