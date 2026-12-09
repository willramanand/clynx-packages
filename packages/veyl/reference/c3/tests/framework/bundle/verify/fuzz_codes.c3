// Verifier property test + fuzz (framework-bundle.md §Steps 3, §Security review S4).
// Property: random well-typed expressions / handlers, encoded with CodeBuilder → instr count and depth equal the cost
// rule (computed independently here), verify OK, and max_stack − 1 → UI5145.
// Fuzz: random + mutated codes, fixed seeds, own xorshift → no trap or hang, deterministic, max µs per code recorded.
module fw::tests::bundle_checks;
import std::io, std::time, fw::bundle, fw::bundle::vocab;

struct Rng
{
	ulong s;
}

fn ulong Rng.next(&self)
{
	ulong x = self.s;
	x ^= x << 13;
	x ^= x >> 7;
	x ^= x << 17;
	self.s = x;
	return x;
}

fn uint Rng.below(&self, uint n) => (uint)(self.next() % n);
fn bool Rng.one_in(&self, uint n) => self.below(n) == 0;

const ulong SEED_PROPERTY = 0x2545_F491_4F6C_DD1D;
const ulong SEED_RANDOM = 0x9E37_79B9_7F4A_7C15;
const ulong SEED_MUTATED = 0xD1B5_4A32_D192_ED03;

macro bool is_fast() => env::COMPILER_OPT_LEVEL == CompilerOptLevel.O0;

// ---- Property: generator + independent cost rule --------------------------------

enum Gt : char
{
	B,
	I,
	F,
	S,
	SO,   // string?
	IO,   // i64?
	RO,   // R(tile)?
	HO,   // H(icon)?
}

<* The handler being generated binds EV_CHANGED (I, B?), so ARG 0 / ARG 1 are in scope. *>
bool g_args;

struct Cost
{
	uint n;   // instructions (cost rule)
	uint d;   // stack depth (cost rule)
}

macro Cost leaf(uint n) => { n, 1 };
macro uint umax(uint a, uint b) => a > b ? a : b;
<* Binary operator / 2-arg call: depth = max(d0, 1 + d1). *>
macro Cost bin(Cost a, Cost b, uint extra) => { a.n + b.n + extra, umax(a.d, 1 + b.d) };
<* Branching (&&, ||, ??, ternary): every operand starts at the same depth. *>
macro Cost branch(Cost a, Cost b, uint extra) => { a.n + b.n + extra, umax(a.d, b.d) };

fn uint gt_word(Gt t)
{
	switch (t)
	{
		case B: return bundle::TYPE_B;
		case I: return bundle::TYPE_I;
		case F: return bundle::TYPE_F;
		case S: return bundle::TYPE_S;
		case SO: return bundle::type_opt(bundle::TYPE_S);
		case IO: return bundle::type_opt(bundle::TYPE_I);
		case RO: return bundle::type_word(bundle::TYPE_R, REC_TILE, true);
		case HO: return bundle::type_word(bundle::TYPE_H, S_ICON, true);
	}
}

fn bool kind_gt(ValueKind k, Gt* out)
{
	switch (k)
	{
		case BOOL: *out = B;
		case I64: *out = I;
		case F64: *out = F;
		case STRING: *out = S;
		default: return false;
	}
	return true;
}

<* CALL a random builtin whose result is `t` (params I/F/S/B or LIST). Returns false if none fits. *>
fn bool gen_call(Rng* r, CodeBuilder* b, Gt t, uint budget, Cost* out)
{
	uint[vocab::BUILTIN_COUNT] fits;
	uint nf;
	for (uint i = 0; i < vocab::BUILTIN_COUNT; i++)
	{
		Gt res;
		if (!kind_gt(vocab::BUILTIN_RESULT[i], &res) || res != t) continue;
		bool ok = true;
		for (uint p = 0; p < vocab::BUILTIN_PARAM_COUNT[i]; p++)
		{
			Gt pt;
			ValueKind k = vocab::BUILTIN_PARAMS[vocab::BUILTIN_PARAM_FIRST[i] + p];
			if (k != ValueKind.LIST && !kind_gt(k, &pt)) ok = false;
		}
		if (ok) fits[nf++] = i;
	}
	if (!nf) return false;
	uint bi = fits[r.below(nf)];
	Cost c = { 1, 0 };
	for (uint p = 0; p < vocab::BUILTIN_PARAM_COUNT[bi]; p++)
	{
		ValueKind k = vocab::BUILTIN_PARAMS[vocab::BUILTIN_PARAM_FIRST[bi] + p];
		Cost a;
		if (k == ValueKind.LIST)
		{
			b.emit(bundle::OP_SLOT, r.one_in(2) ? SL_TILES : SL_ITEMS);
			a = leaf(1);
		}
		else
		{
			Gt pt;
			kind_gt(k, &pt);
			a = gen(r, b, pt, budget);
		}
		c.n += a.n;
		c.d = umax(c.d, p + a.d);
	}
	b.emit(bundle::OP_CALL, bi);
	*out = c;
	return true;
}

fn Cost gen_ternary(Rng* r, CodeBuilder* b, Gt t, uint budget)
{
	uint l_else = b.label();
	uint l_end = b.label();
	Cost c = gen(r, b, B, budget);
	b.jump(bundle::OP_JF, l_else);
	Cost x = gen(r, b, t, budget);
	b.jump(bundle::OP_JMP, l_end);
	b.bind(l_else);
	Cost y = gen(r, b, t, budget);
	b.bind(l_end);
	return branch(branch(c, x, 0), y, 2);
}

fn Cost gen_coal(Rng* r, CodeBuilder* b, Gt opt, Gt t, uint budget)
{
	uint l = b.label();
	Cost a = gen(r, b, opt, budget);
	b.jump(bundle::OP_COAL, l);
	Cost d = gen(r, b, t, budget);
	b.bind(l);
	return branch(a, d, 1);
}

<* String interpolation part: a string expression or str(i64 / f64 / bool) (+1 conversion). *>
fn Cost gen_part(Rng* r, CodeBuilder* b, uint budget)
{
	switch (r.below(4))
	{
		case 0:
			Cost c = gen(r, b, I, budget);
			b.emit(bundle::OP_STR_I);
			return { c.n + 1, c.d };
		case 1:
			Cost c = gen(r, b, F, budget);
			b.emit(bundle::OP_STR_F);
			return { c.n + 1, c.d };
		case 2:
			Cost c = gen(r, b, B, budget);
			b.emit(bundle::OP_STR_B);
			return { c.n + 1, c.d };
		default:
			return gen(r, b, S, budget);
	}
}

<* Emit one well-typed expression of type `t`; returns its cost-rule count and depth. Test-only recursion (budget ≤ 6). *>
fn Cost gen(Rng* r, CodeBuilder* b, Gt t, uint budget)
{
	bool leaf_only = budget == 0;
	uint sub = budget ? budget - 1 : 0;
	switch (t)
	{
		case B:
			switch (leaf_only ? r.below(3) : r.below(19))
			{
				case 0:
					b.emit(bundle::OP_PUSH_B, r.below(2));
					return leaf(1);
				case 1:
					b.emit(bundle::OP_SLOT, SL_ON);
					return leaf(1);
				case 2:
					b.emit(bundle::OP_ROW, 0);
					b.emit(bundle::OP_FIELD, 4);
					return leaf(2);
				case 3:
					Cost a = gen(r, b, I, sub);
					Cost c = gen(r, b, I, sub);
					b.emit(r.one_in(2) ? bundle::OP_EQ_I : (r.one_in(2) ? bundle::OP_LT_I : bundle::OP_LE_I));
					return bin(a, c, 1);
				case 4:
					Cost a = gen(r, b, F, sub);
					Cost c = gen(r, b, F, sub);
					b.emit(r.one_in(2) ? bundle::OP_LT_F : bundle::OP_LE_F);
					return bin(a, c, 1);
				case 5:
					// a != b = EQ + NOT
					Cost a = gen(r, b, S, sub);
					Cost c = gen(r, b, S, sub);
					b.emit(bundle::OP_EQ_S);
					b.emit(bundle::OP_NOT);
					return bin(a, c, 2);
				case 6:
					Cost a = gen(r, b, B, sub);
					b.emit(bundle::OP_NOT);
					return { a.n + 1, a.d };
				case 7:
					uint l = b.label();
					Cost a = gen(r, b, B, sub);
					b.jump(r.one_in(2) ? bundle::OP_AND : bundle::OP_OR, l);
					Cost c = gen(r, b, B, sub);
					b.bind(l);
					return branch(a, c, 1);
				case 8:
					Cost a = gen(r, b, r.one_in(2) ? SO : IO, sub);
					b.emit(bundle::OP_HAS);
					return { a.n + 1, a.d };
				case 9:
					Cost c;
					if (gen_call(r, b, B, sub, &c)) return c;
					b.emit(bundle::OP_PUSH_B, 1);
					return leaf(1);
				case 10:
					// x == none
					Cost a = gen(r, b, SO, sub);
					b.emit(bundle::OP_PUSH_NONE, gt_word(SO));
					b.emit(bundle::OP_EQ_O, gt_word(SO));
					return bin(a, leaf(1), 1);
				case 11:
					Cost a = gen(r, b, B, sub);
					Cost c = gen(r, b, B, sub);
					b.emit(bundle::OP_EQ_B);
					return bin(a, c, 1);
				case 12:
					Cost a = gen(r, b, IO, sub);
					Cost c = gen(r, b, IO, sub);
					b.emit(bundle::OP_EQ_O, gt_word(IO));
					return bin(a, c, 1);
				case 13:
					b.emit(bundle::OP_SLOT, SL_ICON);
					b.emit(bundle::OP_ROW, 0);
					b.emit(bundle::OP_FIELD, 3);
					b.emit(bundle::OP_EQ_H);
					return bin(leaf(1), leaf(2), 1);
				case 14:
					Cost a = gen(r, b, F, sub);
					Cost c = gen(r, b, F, sub);
					b.emit(bundle::OP_EQ_F);
					return bin(a, c, 1);
				case 15:
					Cost a = gen(r, b, r.one_in(2) ? RO : HO, sub);
					b.emit(bundle::OP_HAS);
					return { a.n + 1, a.d };
				case 16:
					Cost a = gen(r, b, HO, sub);
					Cost c = gen(r, b, HO, sub);
					b.emit(bundle::OP_EQ_O, gt_word(HO));
					return bin(a, c, 1);
				default:
					return gen_ternary(r, b, B, sub);
			}
		case I:
			switch (leaf_only ? r.below(3) : r.below(11))
			{
				case 0:
					b.emit(bundle::OP_PUSH_I, r.below(4));
					return leaf(1);
				case 9:
					// handler arg (EV_CHANGED arg 0: I)
					if (g_args) { b.emit(bundle::OP_ARG, 0); } else { b.emit(bundle::OP_PUSH_I, 1); }
					return leaf(1);
				case 1:
					b.emit(bundle::OP_SLOT, SL_COUNT);
					return leaf(1);
				case 2:
					b.emit(bundle::OP_ROW, 1);
					b.emit(bundle::OP_FIELD, 0);
					return leaf(2);
				case 3:
				case 4:
					Cost a = gen(r, b, I, sub);
					Cost c = gen(r, b, I, sub);
					b.emit((char)(bundle::OP_ADD_I + r.below(5)));
					return bin(a, c, 1);
				case 5:
					Cost a = gen(r, b, I, sub);
					b.emit(bundle::OP_NEG_I);
					return { a.n + 1, a.d };
				case 6:
					Cost a = gen(r, b, F, sub);
					b.emit(bundle::OP_F2I);
					return { a.n + 1, a.d };
				case 7:
					Cost c;
					if (gen_call(r, b, I, sub, &c)) return c;
					b.emit(bundle::OP_PUSH_I, 0);
					return leaf(1);
				case 8:
					return gen_coal(r, b, IO, I, sub);
				default:
					return gen_ternary(r, b, I, sub);
			}
		case F:
			switch (leaf_only ? r.below(2) : r.below(8))
			{
				case 0:
					b.emit(bundle::OP_PUSH_F, r.below(2));
					return leaf(1);
				case 1:
					b.emit(bundle::OP_SLOT, SL_RATIO);
					return leaf(1);
				case 2:
				case 3:
					Cost a = gen(r, b, F, sub);
					Cost c = gen(r, b, F, sub);
					b.emit((char)(bundle::OP_ADD_F + r.below(5)));
					return bin(a, c, 1);
				case 4:
					Cost a = gen(r, b, F, sub);
					b.emit(bundle::OP_NEG_F);
					return { a.n + 1, a.d };
				case 5:
					Cost a = gen(r, b, I, sub);
					b.emit(bundle::OP_I2F);
					return { a.n + 1, a.d };
				case 6:
					Cost c;
					if (gen_call(r, b, F, sub, &c)) return c;
					b.emit(bundle::OP_PUSH_F, 0);
					return leaf(1);
				default:
					return gen_ternary(r, b, F, sub);
			}
		case S:
			switch (leaf_only ? r.below(3) : r.below(10))
			{
				case 0:
					b.emit(bundle::OP_PUSH_S, r.below(test_strings.len));
					return leaf(1);
				case 1:
					b.emit(bundle::OP_SLOT, r.one_in(2) ? SL_TITLE : SL_LABEL);
					return leaf(1);
				case 2:
					b.emit(bundle::OP_ROW, 0);
					b.emit(bundle::OP_FIELD, r.below(2));
					return leaf(2);
				case 3:
				case 4:
					// interpolation, k parts = parts + (k − 1) CAT
					uint k = 2 + r.below(3);
					Cost c = gen_part(r, b, sub);
					for (uint i = 1; i < k; i++)
					{
						Cost p = gen_part(r, b, sub);
						b.emit(bundle::OP_CAT);
						c = bin(c, p, 1);
					}
					return c;
				case 5:
					uint[*] specs = { S_FMT_D, S_FMT_X, S_FMT_PAD, S_FMT_GROUP };
					Cost a = gen(r, b, I, sub);
					b.emit(bundle::OP_FMT_I, specs[r.below(specs.len)]);
					return { a.n + 1, a.d };
				case 6:
					Cost a = gen(r, b, F, sub);
					b.emit(bundle::OP_FMT_F, r.one_in(2) ? S_FMT_2F : S_FMT_PCT);
					return { a.n + 1, a.d };
				case 7:
					Cost c;
					if (gen_call(r, b, S, sub, &c)) return c;
					b.emit(bundle::OP_PUSH_S, S_EMPTY);
					return leaf(1);
				case 8:
					return gen_coal(r, b, SO, S, sub);
				default:
					return gen_ternary(r, b, S, sub);
			}
		case SO:
			switch (leaf_only ? r.below(3) : r.below(5))
			{
				case 0:
					b.emit(bundle::OP_SLOT, SL_MAYBE_S);
					return leaf(1);
				case 1:
					b.emit(bundle::OP_ROW, 0);
					b.emit(bundle::OP_FIELD, 2);
					return leaf(2);
				case 2:
					b.emit(bundle::OP_PUSH_NONE, gt_word(SO));
					return leaf(1);
				case 3:
					// implicit wrap (C2) adds 1
					Cost a = gen(r, b, S, sub);
					b.emit(bundle::OP_WRAP);
					return { a.n + 1, a.d };
				case 4:
					// maybe_tile?.label = OFIELD 1
					Cost a = gen(r, b, RO, sub);
					b.emit(bundle::OP_OFIELD, 1);
					return { a.n + 1, a.d };
				default:
					return gen_ternary(r, b, SO, sub);
			}
		case IO:
			switch (leaf_only ? r.below(2) : r.below(4))
			{
				case 0:
					b.emit(bundle::OP_SLOT, SL_MAYBE_I);
					return leaf(1);
				case 1:
					b.emit(bundle::OP_PUSH_NONE, gt_word(IO));
					return leaf(1);
				case 2:
					Cost a = gen(r, b, I, sub);
					b.emit(bundle::OP_WRAP);
					return { a.n + 1, a.d };
				default:
					return gen_ternary(r, b, IO, sub);
			}
		case RO:
			switch (leaf_only ? r.below(2) : r.below(4))
			{
				case 0:
					b.emit(bundle::OP_SLOT, SL_MAYBE_TILE);
					return leaf(1);
				case 1:
					b.emit(bundle::OP_PUSH_NONE, gt_word(RO));
					return leaf(1);
				case 2:
					b.emit(bundle::OP_SLOT, SL_TILE);
					b.emit(bundle::OP_WRAP);
					return leaf(2);
				default:
					return gen_ternary(r, b, RO, sub);
			}
		case HO:
			switch (leaf_only ? 0 : r.below(4))
			{
				case 0:
					b.emit(bundle::OP_PUSH_NONE, gt_word(HO));
					return leaf(1);
				case 1:
					b.emit(bundle::OP_SLOT, SL_ICON);
					b.emit(bundle::OP_WRAP);
					return leaf(2);
				case 2:
					b.emit(bundle::OP_ROW, 0);
					b.emit(bundle::OP_FIELD, 3);
					b.emit(bundle::OP_WRAP);
					return leaf(3);
				default:
					return gen_ternary(r, b, HO, sub);
			}
	}
}

<* One handler statement: assign own @state, emit own event, if (cond + JF + then) or if/else (+ JMP + else). *>
fn Cost gen_stmt(Rng* r, CodeBuilder* b, uint budget, bool allow_if)
{
	switch (allow_if ? r.below(5) : r.below(3))
	{
		case 0:
			ushort[*] slots = { SL_COUNT, SL_ON, SL_RATIO, SL_MAYBE_S, SL_MAYBE_I };
			Gt[*] types = { I, B, F, SO, IO };
			uint i = r.below(slots.len);
			Cost a = gen(r, b, types[i], budget);
			b.emit(bundle::OP_STORE, slots[i]);
			return { a.n + 1, a.d };
		case 1:
			ushort ev = r.one_in(2) ? EV_TOGGLED : EV_CHANGED;
			Cost c = { 1, 0 };
			Cost a = gen(r, b, ev == EV_TOGGLED ? S : I, budget);
			c = { c.n + a.n, umax(c.d, a.d) };
			if (ev == EV_CHANGED && g_args && r.one_in(2))
			{
				// re-emit the handler's own B? arg
				b.emit(bundle::OP_ARG, 1);
				c = { c.n + 1, umax(c.d, 2) };
			}
			else if (ev == EV_CHANGED)
			{
				Cost w = gen(r, b, B, budget);
				b.emit(bundle::OP_WRAP);
				c = { c.n + w.n + 1, umax(c.d, 1 + w.d) };
			}
			b.emit(bundle::OP_EMIT, ev, ev == EV_TOGGLED ? 1 : 2);
			return c;
		case 2:
			b.emit(bundle::OP_EMIT, EV_CLICKED, 0);
			return { 1, 0 };
		case 3:
			uint l_end = b.label();
			Cost c = gen(r, b, B, budget);
			b.jump(bundle::OP_JF, l_end);
			Cost x = gen_stmt(r, b, budget, false);
			b.bind(l_end);
			return branch(c, x, 1);
		default:
			uint l_else = b.label();
			uint l_end = b.label();
			Cost c = gen(r, b, B, budget);
			b.jump(bundle::OP_JF, l_else);
			Cost x = gen_stmt(r, b, budget, false);
			b.jump(bundle::OP_JMP, l_end);
			b.bind(l_else);
			Cost y = gen_stmt(r, b, budget, false);
			b.bind(l_end);
			return branch(branch(c, x, 0), y, 2);
	}
}

fn void property_checks()
{
	Rng r = { SEED_PROPERTY };
	CodeEnv env = test_env();
	VerifyScratch s;
	Diag d;
	if (s.init(mem, &d) != OK) unreachable();
	defer s.free();
	uint iters = is_fast() ? 5_000 : 50_000;
	uint bad_cost;
	uint bad_verify;
	uint bad_cap;
	uint built_n;
	uint max_instrs;
	uint handlers;
	bool[bundle::OP_COUNT] seen;
	for (uint it = 0; it < iters; it++)
	{
		CodeBuilder* b = fresh();
		bool handler = r.one_in(4);
		g_args = handler && r.one_in(2);
		Gt t = Gt::from_ordinal(r.below(Gt::values.len));
		Cost c;
		if (handler)
		{
			c = { 0, 0 };
			uint k = 1 + r.below(4);
			for (uint i = 0; i < k; i++)
			{
				Cost st = gen_stmt(&r, b, 1 + r.below(3), true);
				c = { c.n + st.n, umax(c.d, st.d) };
			}
			b.emit(bundle::OP_END);
		}
		else
		{
			c = gen(&r, b, t, 1 + r.below(6));
			b.emit(bundle::OP_RET);
		}
		c.n++;
		CodeOut? o = b.finish();
		if (catch o)
		{
			if (bad_cost++ < 5) io::printfn("  property %d: encoder refused a well-typed code", it);
			continue;
		}
		built_n++;
		if (handler) handlers++;
		if (o.instrs > max_instrs) max_instrs = o.instrs;
		for (usz pc = 0; pc < o.bytes.len; pc += bundle::instr_bytes(o.bytes[pc])) seen[o.bytes[pc]] = true;
		if (o.instrs != c.n || o.max_stack != c.d)
		{
			if (bad_cost++ < 5) io::printfn("  property %d: encoder %d / %d, cost rule %d / %d", it, o.instrs, o.max_stack, c.n, c.d);
			continue;
		}
		uint schema = g_args ? EV_CHANGED : bundle::ARG_SCHEMA_VOCAB | vocab::EVENT_CLICK;
		CodeDesc desc = handler ? handler_desc(o, schema, 2) : expr_desc(o, gt_word(t), 2);
		want_desc(&env, &desc);
		if (bundle::verify_code(o.bytes, it, &desc, &env, &s, &d) != OK)
		{
			if (bad_verify++ < 5)
			{
				io::printfn("  property %d: verify %d %s", it, d.code, d.message());
				ByteBuf dis;
				dis.init(mem);
				bundle::disasm(o.bytes, &dis);
				io::printfn("%s", (String)dis.view());
				dis.free();
			}
			continue;
		}
		if (desc.max_stack)
		{
			desc.max_stack--;
			if (bundle::verify_code(o.bytes, it, &desc, &env, &s, &d) != BUNDLE_INVALID || d.code != bundle::UI5145_STACK_CAP)
			{
				if (bad_cap++ < 5) io::printfn("  property %d: max_stack - 1 not caught (%d)", it, d.code);
			}
		}
	}
	g_args = false;
	io::printfn("  property: %d codes (%d handlers), largest %d instrs", built_n, handlers, max_instrs);
	uint unseen;
	for (char op = 1; op < bundle::OP_COUNT; op++)
	{
		if (seen[op]) continue;
		unseen++;
		io::printfn("  property: opcode %s never generated", bundle::OPS[op].name);
	}
	check(unseen == 0, "property: every opcode generated");
	check(bad_cost == 0, "property: encoder count + depth == cost rule");
	check(bad_verify == 0, "property: well-typed codes verify OK");
	check(bad_cap == 0, "property: max_stack - 1 → UI5145");
}

// ---- Fuzz ------------------------------------------------------------------------

const usz FUZZ_BUF = 512;

struct FuzzStats
{
	ulong hash;
	ulong max_ns;
	uint ok;
	uint[16] by_code;   // UI5140 + i
	uint other;
}

fn void FuzzStats.add(&self, LoadStatus st, Diag* d, ulong ns)
{
	if (ns > self.max_ns) self.max_ns = ns;
	ulong h = self.hash ^ (ulong)st.ordinal;
	h *= 0x100_0000_01B3;
	if (st == OK)
	{
		self.ok++;
	}
	else
	{
		h ^= d.code;
		h *= 0x100_0000_01B3;
		foreach (c : d.text[:d.text_len])
		{
			h ^= c;
			h *= 0x100_0000_01B3;
		}
		if (d.code >= 5140 && d.code < 5156) { self.by_code[d.code - 5140]++; } else { self.other++; }
	}
	self.hash = h;
}

<* Count instrs like the decoder would (unknown / zero opcode = 1 byte), for plausible DESC instrs. *>
fn ushort count_instrs(char[] code)
{
	usz pc = 0;
	uint n = 0;
	while (pc < code.len)
	{
		char op = code[pc];
		pc += op == 0 || op >= bundle::OP_COUNT ? 1 : bundle::instr_bytes(op);
		n++;
	}
	return (ushort)n;
}

const uint[*] FUZZ_TYPES = {
	bundle::TYPE_B, bundle::TYPE_I, bundle::TYPE_F, bundle::TYPE_S, 0x83, 0x81, 0x80, 0x82, 0x604, 0x684, 0x4, 0x5, 0x85, 0x105, 0x6, 0x106, 0x207,
	0x86, 0x8, 0x10, 0x303, 0xFFFF_FFFF, 0x1005,
};

fn void random_desc(Rng* r, CodeDesc* d, usz len)
{
	d.off = 0;
	d.bytes = (ushort)len;
	d.kind = r.one_in(40) ? (char)(2 + r.below(254)) : (char)r.below(2);
	d.max_stack = r.one_in(30) ? (char)r.below(256) : (char)r.below(10);
	d.scope_depth = r.one_in(30) ? (char)r.below(256) : (char)r.below(3);
	d.flags = r.one_in(60) ? (char)(1 + r.below(255)) : 0;
	d.result_type = r.one_in(20) ? (uint)r.next() : FUZZ_TYPES[r.below(FUZZ_TYPES.len)];
	d.comp = r.one_in(60) ? (uint)r.next() : TEST_COMP;
	switch (r.below(6))
	{
		case 0: d.arg_schema = (uint)r.next();
		case 1: d.arg_schema = bundle::ARG_SCHEMA_VOCAB | r.below(20);
		case 2: d.arg_schema = r.below(7);
		default: d.arg_schema = bundle::ARG_SCHEMA_NONE;
	}
	if (d.kind == bundle::CODE_KIND_HANDLER && r.one_in(2)) d.result_type = 0;
}

<* Random code: mostly known opcodes with small operands, sometimes raw bytes. Returns the length. *>
fn usz random_code(Rng* r, char[] buf)
{
	usz len = 1 + (usz)r.below(64);
	usz pc = 0;
	while (pc < len)
	{
		if (r.one_in(12))
		{
			buf[pc++] = (char)r.next();
			continue;
		}
		char op = (char)(1 + r.below(bundle::OP_COUNT - 1));
		buf[pc++] = op;
		usz ob = bundle::instr_bytes(op) - 1;
		for (usz i = 0; i < ob && pc < len; i++) buf[pc++] = r.one_in(6) ? (char)r.next() : (i == 0 ? (char)r.below(8) : 0);
	}
	if (r.one_in(2)) buf[pc++] = r.one_in(2) ? bundle::OP_RET : bundle::OP_END;
	return pc;
}

<* Mutate a copy of a valid code in `buf`: set / flip / insert / delete / truncate, 1-4 times. *>
fn usz mutate_code(Rng* r, char[] src, char[] buf)
{
	usz len = src.len;
	buf[:len] = src[..];
	uint k = 1 + r.below(4);
	for (uint m = 0; m < k; m++)
	{
		usz at = len ? r.below((uint)len) : 0;
		switch (r.below(6))
		{
			case 0:
				if (len) buf[at] = (char)r.next();
			case 1:
				if (len) buf[at] ^= (char)(1 << r.below(8));
			case 2:
				if (len) buf[at] = (char)r.below(bundle::OP_COUNT + 2);
			case 3:
				if (len + 1 < FUZZ_BUF)
				{
					for (usz i = len; i > at; i--) buf[i] = buf[i - 1];
					buf[at] = (char)r.next();
					len++;
				}
			case 4:
				if (len)
				{
					for (usz i = at; i + 1 < len; i++) buf[i] = buf[i + 1];
					len--;
				}
			default:
				len = at;
		}
	}
	return len;
}

<* Sometimes the user expects something else than the DESC claims (kind, result word, arg_schema). *>
fn void fuzz_want(Rng* r, CodeEnv* env)
{
	if (!r.one_in(16)) return;
	switch (r.below(3))
	{
		case 0: env.want_kind = (char)r.below(2);
		case 1: env.want_result = FUZZ_TYPES[r.below(FUZZ_TYPES.len)];
		default: env.want_arg_schema = r.one_in(2) ? bundle::ARG_SCHEMA_VOCAB | r.below(20) : r.below(7);
	}
}

<* One fuzz case: verify, timed; the blob may carry the code at an offset or be shorter than DESC claims. *>
fn void fuzz_one(Rng* r, char[] code, CodeDesc* d, CodeEnv* env, VerifyScratch* s, FuzzStats* st, char[] blob)
{
	usz pre = r.one_in(8) ? r.below(8) : 0;
	blob[pre:code.len] = code[..];
	d.off = (uint)pre;
	usz blob_len = pre + code.len;
	if (r.one_in(25)) blob_len = blob_len ? r.below((uint)blob_len) : 0;
	if (r.one_in(25)) d.off = (uint)r.next();
	Diag dg;
	Clock t0 = clock::now();
	LoadStatus status = bundle::verify_code(blob[:blob_len], 0, d, env, s, &dg);
	ulong ns = (ulong)t0.to_now();
	st.add(status, &dg, ns);
}

fn FuzzStats fuzz_random(uint n, VerifyScratch* s)
{
	Rng r = { SEED_RANDOM };
	CodeEnv env = test_env();
	char[FUZZ_BUF] buf;
	char[FUZZ_BUF + 16] blob;
	FuzzStats st;
	for (uint i = 0; i < n; i++)
	{
		usz len = random_code(&r, buf[..]);
		CodeDesc d;
		random_desc(&r, &d, len);
		d.instrs = r.one_in(10) ? (ushort)r.below(70) : count_instrs(buf[:len]);
		want_desc(&env, &d);
		fuzz_want(&r, &env);
		fuzz_one(&r, buf[:len], &d, &env, s, &st, blob[..]);
	}
	return st;
}

<* Seed pool for mutation: every example + property-style codes from a fixed seed. *>
struct SeedPool
{
	uint count;
	char[FUZZ_BUF][96] code;
	usz[96] len;
	CodeDesc[96] desc;
}

fn void build_seed_pool(SeedPool* p)
{
	p.count = 0;
	for (uint i = 0; i < example_count(); i++)
	{
		ExampleCode* x = example_code(i);
		p.code[p.count][:x.bytes.len] = x.bytes[..];
		p.len[p.count] = x.bytes.len;
		p.desc[p.count] = x.desc;
		p.count++;
	}
	Rng r = { SEED_PROPERTY ^ 0x5555 };
	while (p.count < 96)
	{
		CodeBuilder* b = fresh();
		Gt t = Gt::from_ordinal(r.below(Gt::values.len));
		bool handler = r.one_in(3);
		g_args = handler && r.one_in(2);
		if (handler)
		{
			gen_stmt(&r, b, 2, true);
			gen_stmt(&r, b, 2, true);
			b.emit(bundle::OP_END);
		}
		else
		{
			gen(&r, b, t, 4);
			b.emit(bundle::OP_RET);
		}
		CodeOut? o = b.finish();
		if (catch o) continue;
		if (o.bytes.len > FUZZ_BUF - 8) continue;
		p.code[p.count][:o.bytes.len] = o.bytes[..];
		p.len[p.count] = o.bytes.len;
		uint schema = g_args ? EV_CHANGED : bundle::ARG_SCHEMA_VOCAB | vocab::EVENT_CLICK;
		p.desc[p.count] = handler ? handler_desc(o, schema, 2) : expr_desc(o, gt_word(t), 2);
		p.count++;
	}
	g_args = false;
}

fn FuzzStats fuzz_mutated(uint n, SeedPool* p, VerifyScratch* s)
{
	Rng r = { SEED_MUTATED };
	CodeEnv env = test_env();
	char[FUZZ_BUF] buf;
	char[FUZZ_BUF + 16] blob;
	FuzzStats st;
	for (uint i = 0; i < n; i++)
	{
		uint k = r.below(p.count);
		usz len = mutate_code(&r, p.code[k][:p.len[k]], buf[..]);
		CodeDesc d = p.desc[k];
		want_desc(&env, &p.desc[k]);
		fuzz_want(&r, &env);
		d.bytes = r.one_in(10) ? (ushort)r.below(600) : (ushort)len;
		if (!r.one_in(4)) d.instrs = count_instrs(buf[:len]);
		if (r.one_in(8))
		{
			CodeDesc rd;
			random_desc(&r, &rd, len);
			switch (r.below(6))
			{
				case 0: d.kind = rd.kind;
				case 1: d.max_stack = rd.max_stack;
				case 2: d.scope_depth = rd.scope_depth;
				case 3: d.result_type = rd.result_type;
				case 4: d.arg_schema = rd.arg_schema;
				default: d.instrs = (ushort)r.below(70);
			}
		}
		fuzz_one(&r, buf[:len], &d, &env, s, &st, blob[..]);
	}
	return st;
}

fn void print_stats(String name, uint n, FuzzStats* st)
{
	io::printf("  fuzz %s: %d codes, %d OK, max %d us, hash %016x; codes", name, n, st.ok, st.max_ns / 1000, st.hash);
	for (uint i = 0; i < 16; i++) if (st.by_code[i]) io::printf(" %d:%d", 5140 + i, st.by_code[i]);
	if (st.other) io::printf(" other:%d", st.other);
	io::printn("");
}

fn void fuzz_checks()
{
	uint n = is_fast() ? 100_000 : 1_000_000;
	uint again = n / 10;
	VerifyScratch s;
	Diag d;
	if (s.init(mem, &d) != OK) unreachable();
	defer s.free();
	SeedPool* pool = mem::new(SeedPool);
	defer mem::free(pool);
	build_seed_pool(pool);

	FuzzStats ra = fuzz_random(n, &s);
	FuzzStats ma = fuzz_mutated(n, pool, &s);
	print_stats("random", n, &ra);
	print_stats("mutated", n, &ma);
	// Determinism: a prefix re-run (fresh scratch contents irrelevant) gives the same outcome hash.
	FuzzStats r1 = fuzz_random(again, &s);
	FuzzStats r2 = fuzz_random(again, &s);
	FuzzStats m1 = fuzz_mutated(again, pool, &s);
	FuzzStats m2 = fuzz_mutated(again, pool, &s);
	check(r1.hash == r2.hash && m1.hash == m2.hash, "fuzz: deterministic outcomes (prefix re-run)");
	uint covered;
	for (uint i = 0; i < 15; i++) if (ra.by_code[i] + ma.by_code[i]) covered++;
	check(covered == 15, string::tformat("fuzz: every UI5140-5154 code reached (%d / 15)", covered));
	uint deep;
	foreach (c : (uint[*]){ 3, 4, 5, 6, 7, 8, 9, 11, 12 }) deep += ra.by_code[c] + ma.by_code[c];
	check(ra.ok > 0 && ma.ok > 0 && deep > n / 10, "fuzz: codes reach the abstract interpreter (OK + UI5143-5149, 5151, 5152 rejects > 10%)");
	// No hang: one code is ≤ 32 KiB / 4096 instrs; 50 ms per code would mean a non-advancing loop.
	check(ra.max_ns < 50_000_000 && ma.max_ns < 50_000_000, "fuzz: max time per code under 50 ms");
}

<* Mutation build: every verifier check disabled in turn, fuzzed codes must still never trap. *>
fn void fuzz_disabled_checks() @feat(FW_BUNDLE_MUTATION)
{
	VerifyScratch s;
	Diag d;
	if (s.init(mem, &d) != OK) unreachable();
	defer s.free();
	SeedPool* pool = mem::new(SeedPool);
	defer mem::free(pool);
	build_seed_pool(pool);
	uint runs;
	for (uint id = CheckId.CODE_DESC_CAP.ordinal; id < CheckId::values.len; id++)
	{
		fw::bundle::mutation_disable(CheckId::from_ordinal(id));
		fuzz_random(5_000, &s);
		fuzz_mutated(5_000, pool, &s);
		runs++;
	}
	fw::bundle::mutation_disable(ALL_ON);
	io::printfn("fw::bundle verifier: %d checks each disabled under 10,000 fuzzed codes, no trap", runs);
}
