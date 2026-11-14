// Counter + QuickSettings codes hand-encoded with CodeBuilder (the FW-C2 / FW-C8 encoder target): each verifies OK,
// its instr count equals the cost rule (framework-language.md §Clarifications), and the disassembly matches a golden.
module fw::tests::bundle_checks;
import std::io, fw::bundle, fw::bundle::vocab;

struct ExampleCode
{
	String group;
	String name;
	char[] bytes;      // owned copy
	CodeDesc desc;
	uint rule_instrs;  // cost rule, counted by hand from the source expression
	uint rule_depth;
}

ExampleCode[32] g_examples;
uint g_example_count;
bool g_examples_ready;

fn uint example_count()
{
	build_examples();
	return g_example_count;
}

fn ExampleCode* example_code(uint i)
{
	build_examples();
	return &g_examples[i];
}

fn void free_examples()
{
	for (uint i = 0; i < g_example_count; i++) free_bytes(g_examples[i].bytes);
	g_example_count = 0;
	g_examples_ready = false;
}

<* Finish the shared builder into an example; `kind` 0 = expression (result type), 1 = handler (arg schema). *>
fn void add_example(String group, String name, char kind, uint result_or_schema, char scope, uint rule_instrs, uint rule_depth)
{
	CodeOut o = built(&g_cb);
	CodeDesc d = kind == bundle::CODE_KIND_EXPR ? expr_desc(o, result_or_schema, scope) : handler_desc(o, result_or_schema, scope);
	g_examples[g_example_count++] = { group, name, dup(o.bytes), d, rule_instrs, rule_depth };
}

fn void build_examples()
{
	if (g_examples_ready) return;
	g_examples_ready = true;
	uint click = bundle::ARG_SCHEMA_VOCAB | vocab::EVENT_CLICK;

	// ---- Counter ----
	// @derived label = "Count: {count}": parts 2 (literal 1, str(count) 1+1) + 1 CAT + RET = 5; depth 2.
	CodeBuilder* b = fresh();
	b.emit(bundle::OP_PUSH_S, S_COUNT);
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_STR_I);
	b.emit(bundle::OP_CAT);
	b.emit(bundle::OP_RET);
	add_example("counter", "label", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 0, 5, 2);
	// <text text=@label>: slot + RET.
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_LABEL);
	b.emit(bundle::OP_RET);
	add_example("counter", "text", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 0, 2, 1);
	// @if (count > 10): swap → 10 < count: 2 + LT + RET = 4; depth 2.
	b = fresh();
	b.emit(bundle::OP_PUSH_I, 0);
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_LT_I);
	b.emit(bundle::OP_RET);
	add_example("counter", "if_big", bundle::CODE_KIND_EXPR, bundle::TYPE_B, 0, 4, 2);
	// @foreach item in items (inner row): @item.name = row + field + RET = 3.
	b = fresh();
	b.emit(bundle::OP_ROW, 1);
	b.emit(bundle::OP_FIELD, 1);
	b.emit(bundle::OP_RET);
	add_example("counter", "item_name", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 2, 3, 1);
	// @bind title.
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_TITLE);
	b.emit(bundle::OP_RET);
	add_example("counter", "bind_title", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 0, 2, 1);
	// on:click { emit clicked }: EMIT + END = 2.
	b = fresh();
	b.emit(bundle::OP_EMIT, EV_CLICKED, 0);
	b.emit(bundle::OP_END);
	add_example("counter", "on_click", bundle::CODE_KIND_HANDLER, click, 0, 2, 0);
	// on:click { count = count + 1 }: slot, literal, ADD, STORE, END = 5; depth 2.
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_PUSH_I, 1);
	b.emit(bundle::OP_ADD_I);
	b.emit(bundle::OP_STORE, SL_COUNT);
	b.emit(bundle::OP_END);
	add_example("counter", "increment", bundle::CODE_KIND_HANDLER, click, 0, 5, 2);

	// ---- QuickSettings ----
	// summary = active == 0 ? "All off" : "{active} on": cond 3 + "All off" 1 + interp (1+1 + 1 + CAT) 4 + 2 + RET = 11.
	b = fresh();
	uint l_else = b.label();
	uint l_end = b.label();
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_PUSH_I, 2);
	b.emit(bundle::OP_EQ_I);
	b.jump(bundle::OP_JF, l_else);
	b.emit(bundle::OP_PUSH_S, S_ALL_OFF);
	b.jump(bundle::OP_JMP, l_end);
	b.bind(l_else);
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_STR_I);
	b.emit(bundle::OP_PUSH_S, S_ON);
	b.emit(bundle::OP_CAT);
	b.bind(l_end);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "summary", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 0, 11, 2);
	// @foreach t in tiles: t.on, t.label, t.icon = row + field + RET.
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 4);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "tile_on", bundle::CODE_KIND_EXPR, bundle::TYPE_B, 1, 3, 1);
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 1);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "tile_label", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 1, 3, 1);
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 3);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "tile_icon", bundle::CODE_KIND_EXPR, bundle::type_word(bundle::TYPE_H, S_ICON), 1, 3, 1);
	// @if (has(t.detail)): row + field + HAS + RET = 4.
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 2);
	b.emit(bundle::OP_HAS);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "has_detail", bundle::CODE_KIND_EXPR, bundle::TYPE_B, 1, 4, 1);
	// t.detail ?? "": 2 + COAL + 1 + RET = 5.
	b = fresh();
	uint l_have = b.label();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 2);
	b.jump(bundle::OP_COAL, l_have);
	b.emit(bundle::OP_PUSH_S, S_EMPTY);
	b.bind(l_have);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "detail_or_empty", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 1, 5, 1);
	// aria-label = "Open {t.label} settings": parts 1 + 2 + 1, 2 CAT, RET = 7; depth max(1, 1+1, 1+1) = 2.
	b = fresh();
	b.emit(bundle::OP_PUSH_S, S_OPEN);
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 1);
	b.emit(bundle::OP_CAT);
	b.emit(bundle::OP_PUSH_S, S_SETTINGS);
	b.emit(bundle::OP_CAT);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "aria_label", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 1, 7, 2);
	// @if (len(tiles) > 0): swap → 0 < len(tiles): 1 + (1 + CALL) + LT + RET = 5; depth 2.
	b = fresh();
	b.emit(bundle::OP_PUSH_I, 2);
	b.emit(bundle::OP_SLOT, SL_TILES);
	b.emit(bundle::OP_CALL, vocab::BUILTIN_LEN_L);
	b.emit(bundle::OP_LT_I);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "any_tiles", bundle::CODE_KIND_EXPR, bundle::TYPE_B, 0, 5, 2);
	// fmt(ratio, ".1%"): slot + FMT + RET = 3.
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_RATIO);
	b.emit(bundle::OP_FMT_F, S_FMT_PCT);
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "ratio_pct", bundle::CODE_KIND_EXPR, bundle::TYPE_S, 0, 3, 1);
	// t.detail == none: row + field + none + EQ_O + RET = 5; depth 2.
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 2);
	b.emit(bundle::OP_PUSH_NONE, bundle::type_opt(bundle::TYPE_S));
	b.emit(bundle::OP_EQ_O, bundle::type_opt(bundle::TYPE_S));
	b.emit(bundle::OP_RET);
	add_example("quick_settings", "detail_none", bundle::CODE_KIND_EXPR, bundle::TYPE_B, 1, 5, 2);
	// on:click { emit toggled(t.id) }: row + field + EMIT + END = 4.
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 0);
	b.emit(bundle::OP_EMIT, EV_TOGGLED, 1);
	b.emit(bundle::OP_END);
	add_example("quick_settings", "on_toggle", bundle::CODE_KIND_HANDLER, click, 1, 4, 1);
	b = fresh();
	b.emit(bundle::OP_ROW, 0);
	b.emit(bundle::OP_FIELD, 0);
	b.emit(bundle::OP_EMIT, EV_DETAILS, 1);
	b.emit(bundle::OP_END);
	add_example("quick_settings", "on_details", bundle::CODE_KIND_HANDLER, click, 1, 4, 1);
	// on:click { on = !on }: slot + NOT + STORE + END = 4.
	b = fresh();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.emit(bundle::OP_NOT);
	b.emit(bundle::OP_STORE, SL_ON);
	b.emit(bundle::OP_END);
	add_example("quick_settings", "toggle_dnd", bundle::CODE_KIND_HANDLER, click, 0, 4, 1);
	// on:click { if on { active = active + 1 } else { emit clicked } }: cond 1 + JF + 4 + JMP + 1 + END = 9.
	b = fresh();
	l_else = b.label();
	l_end = b.label();
	b.emit(bundle::OP_SLOT, SL_ON);
	b.jump(bundle::OP_JF, l_else);
	b.emit(bundle::OP_SLOT, SL_COUNT);
	b.emit(bundle::OP_PUSH_I, 1);
	b.emit(bundle::OP_ADD_I);
	b.emit(bundle::OP_STORE, SL_COUNT);
	b.jump(bundle::OP_JMP, l_end);
	b.bind(l_else);
	b.emit(bundle::OP_EMIT, EV_CLICKED, 0);
	b.bind(l_end);
	b.emit(bundle::OP_END);
	add_example("quick_settings", "if_handler", bundle::CODE_KIND_HANDLER, click, 0, 9, 2);
}

fn void example_checks()
{
	CodeEnv env = test_env();
	ByteBuf counter;
	ByteBuf qs;
	counter.init(mem);
	qs.init(mem);
	defer counter.free();
	defer qs.free();
	for (uint i = 0; i < example_count(); i++)
	{
		ExampleCode* x = example_code(i);
		String name = string::tformat("example %s.%s", x.group, x.name);
		want_desc(&env, &x.desc);
		expect_ok(verify_in(x.bytes, x.desc, &env), name);
		bool cost_ok = x.desc.instrs == x.rule_instrs && x.desc.max_stack == x.rule_depth;
		if (!cost_ok) io::printfn("  %s: encoder %d instrs depth %d, cost rule %d / %d", name, x.desc.instrs, x.desc.max_stack, x.rule_instrs, x.rule_depth);
		check(cost_ok, string::tformat("%s: encoder count == cost rule", name));
		ByteBuf* out = x.group == "counter" ? &counter : &qs;
		out.put((char[])string::tformat("; %s  kind=%s instrs=%d max_stack=%d scope=%d\n", x.name,
			x.desc.kind == bundle::CODE_KIND_EXPR ? "expr" : "handler", x.desc.instrs, x.desc.max_stack, x.desc.scope_depth));
		bundle::disasm(x.bytes, out);
	}
	golden("counter", counter.view());
	golden("quick_settings", qs.view());
}
