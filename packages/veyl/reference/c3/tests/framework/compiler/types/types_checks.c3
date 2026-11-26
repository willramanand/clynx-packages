// FW-C2 type checks: typed goldens, negative corpus (one file per code), boundary pairs (cost, folded string,
// @foreach nesting, bundle caps), folder value tables, shortest f64 round-trip, Env injection, checker fuzz.
module fw::tests::types;
import std::io;
import std::io::file;
import std::core::dstring;
import std::collections::list;
import fw::compiler::lang;

uint failures;
uint checks;

fn void fail(String what, String detail = "")
{
    failures++;
    io::printfn("FAIL types: %s %s", what, detail);
}

fn void expect(bool ok, String what)
{
    checks++;
    if (!ok) fail(what);
}

struct Run
{
    String src;
    Ast ast;
    Diags diags;
    Checked out;
}

fn void Run.free(&self)
{
    self.out.free();
    self.ast.free();
    self.diags.free();
}

fn Run check_text(String src, Env* env = null, uint limit = lang::MAX_DIAGS)
{
    Run r;
    r.src = src;
    r.ast.init(mem, src);
    r.diags.init(mem);
    r.diags.limit = limit;
    r.out.init(mem);
    lang::parse(src, &r.ast, &r.diags);
    lang::check(&r.ast, env, &r.diags, &r.out);
    return r;
}

fn void Run.render(&self, DString* out)
{
    self.out.dump(&self.ast, out);
    out.append_string("-- diagnostics\n");
    self.diags.render(self.src, out);
}

fn String Run.diag_text(&self)
{
    DString out;
    out.init(tmem);
    self.diags.render(self.src, &out);
    return out.str_view();
}

fn uint run(String root, bool update)
{
    goldens(root, update);
    negatives(root);
    cost_bounds();
    string_bounds();
    contains_bounds();
    depth_guards();
    foreach_bounds();
    bundle_caps();
    folder_tables();
    shortest_round_trip();
    env_injection();
    unit_cases();
    checker_fuzz(root);
    io::printfn("type checks: %d", checks);
    return failures;
}

// ---------------------------------------------------------------------------------------------------------------
// Typed goldens: tests/framework/compiler/types/<name>.uix -> <name>.types (dump + diagnostics).

const String[*] CORPUS = { "counter", "quick_settings", "exprs" };
const String[*] CLEAN = { "counter", "quick_settings" };

fn String? load(String root, String rel)
{
    String path = string::tformat("%s/tests/framework/compiler/%s", root, rel);
    char[]? data = file::load(tmem, path);
    if (catch err = data) return err~;
    return (String)data;
}

fn void report_diff(String name, String want, String got)
{
    uint line = 1;
    sz i = 0;
    sz ls = 0;
    while (i < want.len && i < got.len && want[i] == got[i])
    {
        if (want[i] == '\n')
        {
            line++;
            ls = i + 1;
        }
        i++;
    }
    sz we = ls;
    while (we < want.len && want[we] != '\n') we++;
    sz ge = ls;
    while (ge < got.len && got[ge] != '\n') ge++;
    fail(string::tformat("golden %s differs at line %d", name, line),
         string::tformat("\n  want: %s\n  got:  %s", want[ls:we - ls], got[ls:ge - ls]));
}

fn void goldens(String root, bool update)
{
    foreach (name : CORPUS)
    {
        String? src = load(root, string::tformat("types/%s.uix", name));
        if (catch err = src)
        {
            fail("missing corpus", name);
            continue;
        }
        Run r = check_text(src);
        defer r.free();
        DString actual;
        actual.init(mem);
        defer actual.free();
        r.render(&actual);
        expect(r.out.ran, string::tformat("%s is checked", name));
        foreach (c : CLEAN)
        {
            if (c == name) expect(r.diags.len() == 0, string::tformat("%s checks without diagnostics", name));
        }
        String gpath = string::tformat("%s/tests/framework/compiler/types/%s.types", root, name);
        if (update)
        {
            if (catch err = file::save(gpath, actual.str_view())) fail("cannot write golden", gpath);
            continue;
        }
        char[]? golden = file::load(tmem, gpath);
        if (catch err = golden)
        {
            fail("missing golden (run with -Update)", gpath);
            continue;
        }
        checks++;
        if ((String)golden != actual.str_view()) report_diff(name, (String)golden, actual.str_view());
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Negative corpus: types/neg/<file>.uix must report exactly one diagnostic, starting with `UIxxxx L:C-L:C`.

struct Neg
{
    String file;
    String want;
}

const Neg[*] NEGATIVES = {
    { "ui2101", "UI2101 3:18-3:21" },
    { "ui2102", "UI2102 3:18-3:19" },
    { "ui2103", "UI2103 5:20-5:21" },
    { "ui2104", "UI2104 4:18-4:19" },
    { "ui2105", "UI2105 3:18-3:22" },
    { "ui2106", "UI2106 4:16-4:21" },
    { "ui2107", "UI2107 3:25-3:28" },
    { "ui2109", "UI2109 3:7-3:14" },
    { "ui2110", "UI2110 4:12-4:13" },
    { "ui2111", "UI2111 3:19-3:23" },
    { "ui2112", "UI2112 3:7-3:16" },
    { "ui2201", "UI2201 5:19-5:20" },
    { "ui2202", "UI2202 6:19-6:20" },
    { "ui2203", "UI2203 5:24-5:28" },
    { "ui2204", "UI2204 3:18-3:23" },
    { "ui2502", "UI2502 3:16-3:21 warning" },
};

fn void negatives(String root)
{
    foreach (n : NEGATIVES)
    {
        String? src = load(root, string::tformat("types/neg/%s.uix", n.file));
        if (catch err = src)
        {
            fail("missing negative", n.file);
            continue;
        }
        Run r = check_text(src);
        defer r.free();
        String got = r.diag_text();
        checks++;
        if (r.diags.len() != 1 || !got.starts_with(n.want)) fail(string::tformat("negative %s: want %s", n.file, n.want), got);
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Boundary pairs.

fn void expect_clean(String what, Run* r)
{
    checks++;
    if (r.diags.len()) fail(string::tformat("%s: at the limit must check cleanly", what), r.diag_text());
}

fn void expect_has(String what, Run* r, DiagCode code)
{
    checks++;
    if (!r.diags.has(code)) fail(string::tformat("%s: limit+1 must report UI%d", what, code.number), r.diag_text());
}

fn CodeUnit* unit_of(Run* r, CodeKind kind)
{
    foreach (&u : r.out.units) if (u.kind == kind) return u;
    return null;
}

fn void cost_bounds()
{
    // Instructions: `@s` (string slot) parts cost 1 each (STR_S is free) + 1 CAT between parts + RET:
    // 2048 parts = 2048 + 2047 + 1 = 4096. One `@n` (i64, +1 STR_I) = 4097.
    String head = "@ui 1\n@component t.Cost\n@prop string s\n@prop i64 n\n\n<text>";
    {
        DString a;
        a.init(mem);
        defer a.free();
        a.append_string(head);
        a.append_string_repeat(".@s", 1024);    // "." text part + "@s": 2 parts per repeat
        a.append_string("</text>\n");
        Run r = check_text(a.str_view());
        defer r.free();
        expect_clean("4096 instructions", &r);
        CodeUnit* u = unit_of(&r, TEXT);
        expect(u && u.instrs == 4096, string::tformat("text run of 2048 parts costs 4096 (got %d)", u ? u.instrs : 0));
    }
    {
        DString a;
        a.init(mem);
        defer a.free();
        a.append_string(head);
        a.append_string(".@n");
        a.append_string_repeat(".@s", 1023);
        a.append_string("</text>\n");
        Run r = check_text(a.str_view());
        defer r.free();
        expect_has("4097 instructions", &r, CODE_TOO_LARGE);
        CodeUnit* u = unit_of(&r, TEXT);
        expect(u && u.poisoned && u.instrs == 4097, "4097-instruction unit is rejected");
    }
    // Stack: clamp(a, a, X) has depth 2 + d(X); 31 levels over min(a, a) (d 2) = 64, over clamp(a, a, a) (d 3) = 65.
    bool[2] bools = { false, true };
    foreach (handler : bools)
    {
        foreach (over : bools)
        {
            DString e;
            e.init(mem);
            defer e.free();
            e.append_string_repeat("clamp(a, a, ", 31);
            e.append_string(over ? "clamp(a, a, a)" : "min(a, a)");
            e.append_char_repeat(')', 31);
            DString src;
            src.init(mem);
            defer src.free();
            src.append_string("@ui 1\n@component t.Stack\n@prop i64 a\n@state i64 v\n");
            if (handler)
            {
                src.appendf("\n<button on:click=\"v = %s\"/>\n", e.str_view());
            }
            else
            {
                src.appendf("@derived i64 d = %s\n", e.str_view());
            }
            Run r = check_text(src.str_view());
            defer r.free();
            String what = string::tformat("%s stack %d", handler ? "handler" : "expression", over ? 65 : 64);
            CodeUnit* u = unit_of(&r, handler ? CodeKind.HANDLER : CodeKind.DERIVED);
            expect(u && u.max_stack == (over ? 65 : 64), string::tformat("%s: depth (got %d)", what, u ? u.max_stack : 0));
            if (over)
            {
                expect_has(what, &r, CODE_TOO_LARGE);
            }
            else
            {
                expect_clean(what, &r);
            }
        }
    }
    // `>` / `>=` have no opcode: operands are emitted swapped into LT / LE (framework-bundle.md ISA), so the depth is
    // max(d(r), 1 + d(l)). min(n, n) has depth 2: `min > 1` = 3 but `min < 1` = 2, and the mirrored forms flip.
    String[8] forms = { "min(n, n) > 1", "min(n, n) >= 1", "min(n, n) < 1", "min(n, n) <= 1",
                        "1 > min(n, n)", "1 >= min(n, n)", "1 < min(n, n)", "1 <= min(n, n)" };
    uint[8] depths = { 3, 3, 2, 2, 2, 2, 3, 3 };
    foreach (k, form : forms)
    {
        Run r = check_text(string::tformat("@ui 1\n@component t.Swap\n@prop i64 n\n@derived bool a = %s\n", form));
        defer r.free();
        expect_clean(form, &r);
        CodeUnit* u = unit_of(&r, DERIVED);
        expect(u && u.max_stack == depths[k], string::tformat("%s: stack %d (got %d)", form, depths[k], u ? u.max_stack : 0));
    }
}

fn void string_bounds()
{
    // 16 literals of 64 KiB = exactly 1 MiB folded (allowed); one more byte = UI2503 at the concatenation.
    DString chunk;
    chunk.init(mem);
    defer chunk.free();
    chunk.append_char('"');
    chunk.append_char_repeat('x', 65536);
    chunk.append_char('"');
    bool[2] bools = { false, true };
    foreach (over : bools)
    {
        DString src;
        src.init(mem);
        defer src.free();
        src.append_string("@ui 1\n@component t.Big\n@derived i64 n = len(");
        for (int i = 0; i < 16; i++)
        {
            if (i) src.append_string(" + ");
            src.append_string(chunk.str_view());
        }
        if (over) src.append_string(" + \"y\"");
        src.append_string(")\n");
        Run r = check_text(src.str_view());
        defer r.free();
        if (over)
        {
            expect_has("folded string 1 MiB + 1", &r, FOLDED_STRING_TOO_LONG);
            expect(r.diags.len() == 1, "1 MiB + 1 reports one diagnostic");
        }
        else
        {
            expect_clean("folded string 1 MiB", &r);
            CodeUnit* u = unit_of(&r, DERIVED);
            expect(u && u.folded && u.value.i == 16 * 65536, "1 MiB string folds; len = 1048576");
        }
    }
    // Scratch budget (16 MiB per fold root): a balanced tree of 2048 x fmt(1e308, ".64f") (374 bytes each) copies
    // ~9 MiB; two of them in one root exceed the budget although each string stays under 1 MiB.
    DString tree;
    tree.init(mem);
    defer tree.free();
    balanced(&tree, 2048);
    foreach (over : bools)
    {
        DString src;
        src.init(mem);
        defer src.free();
        src.appendf("@ui 1\n@component t.Budget\n@derived i64 n = len(%s)", tree.str_view());
        if (over) src.appendf(" + len(%s)", tree.str_view());
        src.append_char('\n');
        Run r = check_text(src.str_view());
        defer r.free();
        if (over)
        {
            expect_has("fold budget", &r, FOLDED_STRING_TOO_LONG);
            expect(r.diag_text().contains("16 MiB"), "fold budget note names the budget");
        }
        else
        {
            expect_clean("fold budget", &r);
        }
    }
    // Arena reset: the budget is per fold root, so ~9 MiB roots in separate units, or separate closed subtrees of
    // one unit, never accumulate (without the reset the second root would exceed 16 MiB).
    String[2] reset_forms = { "@prop i64 k\n@derived i64 a = len(%s)\n@derived i64 b = len(%s)\n",
                              "@prop i64 k\n@derived i64 a = len(%s) + k + len(%s)\n" };
    foreach (form : reset_forms)
    {
        DString src;
        src.init(mem);
        defer src.free();
        src.append_string("@ui 1\n@component t.Reset\n");
        src.appendf(form, tree.str_view(), tree.str_view());
        Run r = check_text(src.str_view());
        defer r.free();
        expect_clean("fold arena reset per root", &r);
    }
}

// Depth guards fail closed. Source cannot reach the checker's 256-level walk bound (UI1904 caps expression height at
// 64 and is fatal), so the PAREN chain is spliced in by hand: `(1)` gets `extra` more PARENs, which puts the literal
// at depth extra + 1. At 256 it checks and folds; one deeper poisons the unit with exactly one UI1904.
fn Run check_deep(uint extra)
{
    String src = "@ui 1\n@component t.Deep\n@derived i64 d = (1)\n";
    Run r;
    r.src = src;
    r.ast.init(mem, src);
    r.diags.init(mem);
    r.out.init(mem);
    lang::parse(src, &r.ast, &r.diags);
    uint p = 0;
    for (uint k = 1; k < r.ast.nodes.len(); k++)
    {
        if (r.ast.at(k).kind == PAREN) p = k;
    }
    uint leaf = r.ast.at(p).first;
    uint start = r.ast.at(p).start;
    uint end = r.ast.at(p).end;
    uint at = p;
    for (uint k = 0; k < extra; k++)
    {
        uint c = r.ast.add(PAREN, start, end);
        r.ast.at(at).first = c;
        r.ast.at(at).last = c;
        at = c;
    }
    r.ast.at(at).first = leaf;
    r.ast.at(at).last = leaf;
    lang::check(&r.ast, null, &r.diags, &r.out);
    return r;
}

fn void depth_guards()
{
    uint[4] extras = { lang::MAX_AST_DEPTH - 2, lang::MAX_AST_DEPTH - 1, lang::MAX_AST_DEPTH, 300 };
    foreach (extra : extras)
    {
        Run r = check_deep(extra);
        defer r.free();
        CodeUnit* u = unit_of(&r, DERIVED);
        String what = string::tformat("hand-built PAREN chain, literal at depth %d", extra + 1);
        if (extra < lang::MAX_AST_DEPTH)
        {
            expect(r.diags.len() == 0 && u && !u.poisoned && u.folded && u.value.i == 1, string::tformat("%s checks and folds", what));
        }
        else
        {
            expect(r.diags.len() == 1 && r.diags.has(EXPR_TOO_DEEP) && r.diag_text().contains("guard (256): type") && u && u.poisoned,
                   string::tformat("%s: one UI1904, unit poisoned (%s)", what, r.diag_text()));
        }
    }
}

// contains() folds in linear time (KMP): a^n vs a^(m-1)b costs ~n·m byte compares with the naive search.
fn void contains_bounds()
{
    List{uint} table;
    table.init(mem);
    defer table.free();
    // Differential vs std String.contains over every {a,b} string: haystack 0..7 bytes, needle 0..4 bytes.
    char[7] hb;
    char[4] nb;
    uint diffs = 0;
    for (uint hl = 0; hl <= 7; hl++)
    {
        for (uint hbits = 0; hbits < (1u << hl); hbits++)
        {
            for (uint i = 0; i < hl; i++) hb[i] = (hbits >> i) & 1 ? 'b' : 'a';
            String h = (String)hb[:hl];
            for (uint nl = 0; nl <= 4; nl++)
            {
                for (uint nbits = 0; nbits < (1u << nl); nbits++)
                {
                    for (uint i = 0; i < nl; i++) nb[i] = (nbits >> i) & 1 ? 'b' : 'a';
                    String n = (String)nb[:nl];
                    usz steps = 0;
                    if (lang::find_bytes(h, n, &table, &steps) != h.contains(n)) diffs++;
                }
            }
        }
    }
    expect(diffs == 0, string::tformat("find_bytes matches std contains on all {a,b} strings (%d diffs)", diffs));
    // Work bound on the adversarial pair: <= 2·(n + m) compares (naive search: ~n·m = 6.7e7 here).
    DString hay;
    hay.init(mem);
    defer hay.free();
    hay.append_char_repeat('a', 16384);
    DString needle;
    needle.init(mem);
    defer needle.free();
    needle.append_char_repeat('a', 8191);
    needle.append_char('b');
    {
        usz steps = 0;
        bool found = lang::find_bytes(hay.str_view(), needle.str_view(), &table, &steps);
        expect(!found && steps <= 2 * (16384 + 8192), string::tformat("contains a^16384 / a^8191b: linear work (%d compares)", steps));
        hay.append_char('b');
        steps = 0;
        found = lang::find_bytes(hay.str_view(), needle.str_view(), &table, &steps);
        expect(found && steps <= 2 * (16385 + 8192), string::tformat("contains a^16384b / a^8191b: found, linear work (%d compares)", steps));
    }
    // End to end through the folder: both answers fold.
    bool[2] bools = { false, true };
    foreach (tail : bools)
    {
        String src = string::tformat("@ui 1\n@component t.Contains\n@derived bool c = contains(\"%s%s\", \"%s\")\n",
                                     hay.str_view()[:16384], tail ? "b" : "", needle.str_view());
        Run r = check_text(src);
        defer r.free();
        expect_clean("contains folds", &r);
        CodeUnit* u = unit_of(&r, DERIVED);
        expect(u && u.folded && u.value.b == tail, string::tformat("contains folds to %s", tail ? "true" : "false"));
        usz work = r.out.fold_steps;
        expect(work > 0 && work <= 2 * (16385 + 8192), string::tformat("contains fold uses the linear search (%d compares)", work));
    }
    // The KMP table (4 bytes per needle byte) counts against the 16 MiB per-root budget with the arena:
    // arena + 4·m = budget - 1, budget (fold) and budget + 1 (UI2503).
    int[3] deltas = { -1, 0, 1 };
    foreach (d : deltas)
    {
        Folder f;
        f.init(mem);
        defer f.free();
        Value h = f.string(0, hay.str_view());
        Value n = f.string(0, needle.str_view());
        usz target = (usz)((sz)lang::FOLD_BUDGET - 4 * needle.len() + d);
        DString pad;
        pad.init(mem);
        defer pad.free();
        pad.append_char_repeat('p', 1024 * 1024);
        while ((usz)f.arena.len() < target)
        {
            usz k = target - (usz)f.arena.len();
            f.string(0, pad.str_view()[:k < 1024 * 1024 ? k : 1024 * 1024]);
        }
        bool found = f.contains(0, h, n);
        if (d <= 0)
        {
            expect(!f.failed && found, string::tformat("contains at budget %+d folds", d));
        }
        else
        {
            expect(f.failed && f.fail_note.contains("16 MiB"), "contains table over the budget fails (UI2503)");
        }
    }
}

fn void balanced(DString* out, uint n)
{
    if (n == 1)
    {
        out.append_string("fmt(1e308, \".64f\")");
        return;
    }
    out.append_char('(');
    balanced(out, n / 2);
    out.append_string(" + ");
    balanced(out, n - n / 2);
    out.append_char(')');
}

fn void foreach_bounds()
{
    int[2] depths = { 8, 9 };
    foreach (levels : depths)
    {
        DString src;
        src.init(mem);
        defer src.free();
        src.append_string("@ui 1\n@component t.Nest\n@record R { v: i64 }\n@prop list<R> l\n\n<box>");
        for (int i = 0; i < levels; i++) src.appendf("@foreach (r%d in l key r%d.v) { <box>", i, i);
        src.appendf("@r%d.v", levels - 1);
        for (int i = 0; i < levels; i++) src.append_string("</box> }");
        src.append_string("</box>\n");
        Run r = check_text(src.str_view());
        defer r.free();
        if (levels == 9)
        {
            expect_has("@foreach nesting 9", &r, FOREACH_TOO_DEEP);
            expect(r.diags.count(FOREACH_TOO_DEEP) == 1, "@foreach nesting is reported once");
        }
        else
        {
            expect_clean("@foreach nesting 8", &r);
        }
    }
}

<* `count` declarations from `fmt` (one %d), at the limit and one over. *>
fn void cap_case(String what, String head, String fmt, String tail, uint limit)
{
    bool[2] bools = { false, true };
    foreach (over : bools)
    {
        DString src;
        src.init(mem);
        defer src.free();
        src.append_string(head);
        uint n = over ? limit + 1 : limit;
        for (uint i = 0; i < n; i++) src.appendf(fmt, i);
        src.append_string(tail);
        Run r = check_text(src.str_view());
        defer r.free();
        if (over)
        {
            expect_has(what, &r, BUNDLE_CAP);
            expect(r.diags.count(BUNDLE_CAP) == 1, string::tformat("%s: one UI2601", what));
        }
        else
        {
            expect_clean(what, &r);
        }
    }
}

fn void bundle_caps()
{
    String h = "@ui 1\n@component t.Caps\n";
    cap_case("records 4096", h, "@record R%d { v: i64 }\n", "", lang::MAX_RECORDS);
    cap_case("fields 256", string::tformat("%s@record R {", h), " f%d: i64;", " }\n", lang::MAX_FIELDS);
    cap_case("slots 16384", h, "@prop i64 s%d\n", "", lang::MAX_SLOTS);
    cap_case("events 1024", h, "@event e%d()\n", "", lang::MAX_EVENTS);
    cap_case("event args 16", string::tformat("%s@event e(", h), "i64 a%d, ", "bool z)\n", lang::MAX_EVENT_ARGS - 1);
    cap_case("content slots 64", h, "@slot s%d\n", "", lang::MAX_CONTENT_SLOTS);
}

// ---------------------------------------------------------------------------------------------------------------
// Folder tables: `@state T v = <expr>` folds to `want`; `warn` = UI2502 expected.

struct Fold
{
    String ty;
    String expr;
    String want;
    bool warn;
}

const Fold[*] FOLDS = {
    // i64 saturation + totality (D3)
    { "i64", "9223372036854775807 + 1", "9223372036854775807", true },
    { "i64", "-9223372036854775807 - 2", "-9223372036854775808", true },
    { "i64", "4611686018427387904 * 2", "9223372036854775807", true },
    { "i64", "-4611686018427387904 * 2", "-9223372036854775808", false },
    { "i64", "7 / 0", "0", true },
    { "i64", "7 % 0", "0", true },
    { "i64", "-7 / 2", "-3", false },
    { "i64", "-7 % 2", "-1", false },
    { "i64", "(-9223372036854775807 - 1) / -1", "9223372036854775807", true },
    { "i64", "(-9223372036854775807 - 1) % -1", "0", false },
    { "i64", "-(-9223372036854775807 - 1)", "9223372036854775807", true },
    { "i64", "abs(-9223372036854775807 - 1)", "9223372036854775807", true },
    { "i64", "abs(-3)", "3", false },
    { "i64", "i64(1e300)", "9223372036854775807", true },
    { "i64", "i64(-1e300)", "-9223372036854775808", true },
    { "i64", "i64(2.9)", "2", false },
    { "i64", "i64(-2.9)", "-2", false },
    { "i64", "clamp(5, 10, 1)", "1", false },
    { "i64", "clamp(5, 1, 10)", "5", false },
    { "i64", "min(3, -4) + max(3, -4)", "-1", false },
    { "i64", "len(\"é😀\")", "2", false },
    { "i64", "len(\"\")", "0", false },
    // f64 (B2 round half away from zero; non-finite -> 0.0)
    { "f64", "round(2.5)", "3", false },
    { "f64", "round(-2.5)", "-3", false },
    { "f64", "round(0.49999999999999994)", "0", false },
    { "f64", "round(-0.5)", "-1", false },
    { "f64", "floor(-1.5) + ceil(1.2)", "0", false },
    { "f64", "clamp(5.0, 10.0, 1.0)", "1", false },
    { "f64", "abs(-0.0)", "0", false },
    { "f64", "1.0 / 0.0", "0", true },
    { "f64", "1e308 * 10.0", "0", true },
    { "f64", "5.5 % 2.0", "1.5", false },
    { "f64", "1 + 0.5", "1.5", false },
    { "f64", "f64(3)", "3", false },
    // str (B2 shortest round-trip, ECMAScript layout)
    { "string", "str(0)", "\"0\"", false },
    { "string", "str(-0.0)", "\"0\"", false },
    { "string", "str(0.1)", "\"0.1\"", false },
    { "string", "str(1e21)", "\"1e+21\"", false },
    { "string", "str(1e20)", "\"100000000000000000000\"", false },
    { "string", "str(1e-7)", "\"1e-7\"", false },
    { "string", "str(0.000001)", "\"0.000001\"", false },
    { "string", "str(5e-324)", "\"5e-324\"", false },
    { "string", "str(1.7976931348623157e308)", "\"1.7976931348623157e+308\"", false },
    { "string", "str(-1.5)", "\"-1.5\"", false },
    { "string", "str(0.1 + 0.2)", "\"0.30000000000000004\"", false },
    { "string", "str(-9223372036854775807 - 1)", "\"-9223372036854775808\"", false },
    { "string", "str(true) + str(false)", "\"truefalse\"", false },
    // fmt (H7)
    { "string", "fmt(1.0, \".64f\")", "\"1.0000000000000000000000000000000000000000000000\"...(66 bytes)", false },
    { "string", "fmt(-1.005, \".2f\")", "\"-1.00\"", false },
    { "string", "fmt(-0.001, \".2f\")", "\"0.00\"", false },
    { "string", "fmt(2.5, \".0f\")", "\"3\"", false },
    { "string", "fmt(-2.5, \".0f\")", "\"-3\"", false },
    { "string", "fmt(0.125, \".2%\")", "\"12.50%\"", false },
    { "string", "fmt(0.5, \".0%\")", "\"50%\"", false },
    { "string", "fmt(-42, \"05d\")", "\"-0042\"", false },
    { "string", "fmt(42, \"064d\")", "\"000000000000000000000000000000000000000000000000\"...(64 bytes)", false },
    { "string", "fmt(-1234567, \",d\")", "\"-1,234,567\"", false },
    { "string", "fmt(-9223372036854775807 - 1, \",d\")", "\"-9,223,372,036,854,775,808\"", false },
    { "string", "fmt(-1, \"x\")", "\"ffffffffffffffff\"", false },
    { "string", "fmt(255, \"X\")", "\"FF\"", false },
    { "string", "fmt(5e-324, \".2f\")", "\"0.00\"", false },
    // string builtins
    { "string", "plural(1, \"item\", \"items\")", "\"item\"", false },
    { "string", "plural(0, \"item\", \"items\")", "\"items\"", false },
    { "string", "plural(-1, \"item\", \"items\")", "\"items\"", false },
    { "string", "trim(\"\\u{3000} a b\\t\\n\")", "\"a b\"", false },
    { "string", "\"a\" + \"\" + \"b\"", "\"ab\"", false },
    { "bool", "contains(\"abc\", \"\") && starts_with(\"abc\", \"ab\") && ends_with(\"abc\", \"bc\")", "true", false },
    { "bool", "empty(trim(\" \"))", "true", false },
    { "bool", "\"a\" == \"a\" && \"a\" != \"b\" && -0.0 == 0.0", "true", false },
    { "bool", "1 < 2 && 2 <= 2 && 3 > 2 && 3 >= 3", "true", false },
    { "bool", "false && 1 / 0 == 0", "false", false },
    { "bool", "true || 1 / 0 == 0", "true", false },
    { "i64", "true ? 1 : 1 / 0", "1", false },
    // optionals inside a closed expression
    { "i64", "none ?? 4", "4", false },
    { "bool", "has(none ?? 3 == 3 ? 1 : none)", "true", false },
    { "i64?", "none", "none", false },
    { "i64?", "1 > 2 ? 5 : none", "none", false },
};

fn void folder_tables()
{
    foreach (f : FOLDS)
    {
        String src = string::tformat("@ui 1\n@component t.Fold\n@state %s v = %s\n", f.ty, f.expr);
        Run r = check_text(src);
        defer r.free();
        checks++;
        CodeUnit* u = unit_of(&r, DEFAULT);
        if (!u || !u.folded || r.diags.errors())
        {
            fail(string::tformat("fold %s: not folded", f.expr), r.diag_text());
            continue;
        }
        DString got;
        got.init(mem);
        defer got.free();
        r.out.dump_const(&got, &u.value);
        if (got.str_view() != f.want) fail(string::tformat("fold %s", f.expr), string::tformat("want %s got %s", f.want, got.str_view()));
        bool warned = r.diags.has(CONSTANT_FALLBACK);
        if (warned != f.warn) fail(string::tformat("fold %s: UI2502 %s", f.expr, f.warn ? "missing" : "unexpected"));
        if (f.warn) expect(u.fallbacks > 0, string::tformat("fold %s counts its fallbacks", f.expr));
    }
    // Direct formatter edges (no parse): fmt N = 64 in both kinds, negatives.
    DString o;
    o.init(mem);
    defer o.free();
    lang::fmt_f(&o, 0.1, { FIXED, 64 });
    expect(o.str_view() == "0.1000000000000000055511151231257827021181583404541015625000000000", "fmt_f(0.1, .64f) exact");
    o.clear();
    lang::fmt_f(&o, -1e-70, { FIXED, 64 });
    expect(o.str_view() == "0.0000000000000000000000000000000000000000000000000000000000000000", "fmt_f(-1e-70, .64f) = unsigned zero");
    o.clear();
    lang::fmt_f(&o, 0.995, { PERCENT, 64 });
    expect(o.str_view().starts_with("99.4999999999999995559107901499373838305473327636718750"), "fmt_f(0.995, .64%) exact shift");
    o.clear();
    lang::fmt_f(&o, 9.5, { FIXED, 0 });
    expect(o.str_view() == "10", "fmt_f(9.5, .0f) carries");
    o.clear();
    lang::fmt_i(&o, -5, { ZERO, 64 });
    expect(o.len() == 64 && o.str_view().starts_with("-000") && o.str_view().ends_with("05"), "fmt_i(-5, 064d) width includes the sign");
    o.clear();
    lang::fmt_i(&o, 999, { GROUP, 0 });
    expect(o.str_view() == "999", "fmt_i(999, ,d) no separator");
    // Spec grammar = BI3 fw::bundle::parse_fmt_spec accept set.
    String[11] good = { "d", ",d", "x", "X", "01d", "064d", ".0f", ".64f", ".0%", ".64%", ".9f" };
    foreach (s : good)
    {
        expect(@ok(lang::parse_num_spec(s)), string::tformat("spec '%s' accepted", s));
    }
    String[15] bad_specs = { "", "00d", "0d", "065d", ".65f", ".05f", ".00f", "+d", "d ", "0x", ".f", ".100f", "0100d", "xx", "D" };
    foreach (s : bad_specs)
    {
        expect(!@ok(lang::parse_num_spec(s)), string::tformat("spec '%s' rejected", s));
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Shortest round-trip (H9): every power of two and 20000 pseudo-random finite doubles print digits that parse back to
// the same value; a fixed table pins the layout of known hard cases (power-of-two neighbours fixed in H9).

struct StrCase
{
    double x;
    String want;
}

const StrCase[*] STR_CASES = {
    { 5e-324, "5e-324" },
    { 2.2250738585072014e-308, "2.2250738585072014e-308" },
    { 9007199254740992.0, "9007199254740992" },
    { 9007199254740993.0, "9007199254740992" },
    { 1.7976931348623157e308, "1.7976931348623157e+308" },
    { 8.98846567431158e307, "8.98846567431158e+307" },
    { 4.940656458412465e-324 * 2, "1e-323" },
    { 1e23, "1e+23" },
    { 123456789012345680000.0, "123456789012345680000" },
    { 0.3, "0.3" },
    { 2.0 / 3.0, "0.6666666666666666" },
    { 1.0e-6, "0.000001" },
    { 1.5e-7, "1.5e-7" },
};

fn bool round_trips(double x)
{
    DString s;
    s.init(tmem);
    lang::str_f(&s, x);
    double? y = s.str_view().to_double();
    if (catch err = y) return false;
    return bitcast(y, ulong) == bitcast(x, ulong) || (x == 0.0 && y == 0.0);
}

fn void shortest_round_trip()
{
    uint bad = 0;
    double first_bad;
    for (int e = -1074; e <= 1023; e++)
    {
        double x = bitcast(e >= -1022 ? (ulong)(e + 1023) << 52 : 1UL << (e + 1074), double);
        if (!round_trips(x) && !bad++) first_bad = x;
    }
    ulong state = 0x9E3779B97F4A7C15;
    for (int i = 0; i < 20000; i++)
    {
        state ^= state << 13;
        state ^= state >> 7;
        state ^= state << 17;
        double x = bitcast(state, double);
        if (!lang::is_finite(x) || x == 0.0) continue;
        if (!round_trips(x) && !bad++) first_bad = x;
    }
    checks++;
    if (bad) fail(string::tformat("str_f round-trip broken for %d values", bad), string::tformat("(first %g)", first_bad));
    foreach (c : STR_CASES)
    {
        DString s;
        s.init(tmem);
        lang::str_f(&s, c.x);
        expect(s.str_view() == c.want, string::tformat("str_f %s (got %s)", c.want, s.str_view()));
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Env injection (H5): imported records, plugin handle kinds, child-component event arguments.

fn bool child_event_arg(void* ctx, String tag, String event, String arg, EnvField* out, uint* index)
{
    if (tag != "Child" || event != "changed" || arg != "value") return false;
    *out = { .name = "value", .kind = I64 };
    *index = 0;
    return true;
}

fn void env_injection()
{
    EnvField[2] fields = { { .name = "a", .kind = I64 }, { .name = "chart", .kind = HANDLE, .handle_kind = "chart", .optional = true } };
    EnvRecord[1] records = { { .name = "Ext", .fields = &fields } };
    String[1] kinds = { "chart" };
    Env env = { .records = &records, .handle_kinds = &kinds, .event_arg = &child_event_arg };
    String src = "@ui 1\n@component t.Env\n@prop Ext e\n@prop handle<chart>? c\n@state i64 count\n"
                 "@derived i64 v = e.a\n@derived bool same = e.chart == c\n\n"
                 "<Child on:changed=\"count = event.value\" on:other=\"count = event.anything\"/>\n";
    Run r = check_text(src, &env);
    defer r.free();
    expect_clean("env records / handle kinds / event hook", &r);
    Run bad = check_text("@ui 1\n@component t.Env\n@prop Ext e\n@derived i64 v = e.a\n");
    defer bad.free();
    expect(bad.diags.has(UNKNOWN_TYPE), "without the env, Ext is unknown");
    Run ev = check_text("@ui 1\n@component t.Env\n@state bool b\n\n<Child on:changed=\"b = event.value\"/>\n", &env);
    defer ev.free();
    expect(ev.diags.has(TYPE_MISMATCH), "hook-typed event argument is checked");
}

// ---------------------------------------------------------------------------------------------------------------
// Focused cases.

fn void expect_codes(String what, String src, DiagCode[] codes)
{
    Run r = check_text(src);
    defer r.free();
    checks++;
    bool ok = r.diags.len() == codes.len;
    for (sz i = 0; ok && i < codes.len; i++) ok = r.diags.items[i].code == codes[i];
    if (!ok) fail(what, r.diag_text());
}

const String H = "@ui 1\n@component t.U\n";

fn void unit_cases()
{
    // Gate: a fatal parse skips the checker entirely.
    {
        Run r = check_text("@ui 1\n@component t.U\n@derived i64 a = \"x\"\n<box>\xff</box>");
        defer r.free();
        expect(!r.out.ran && !r.diags.has(TYPE_MISMATCH), "fatal parse diagnostic skips the checker");
    }
    {
        Run r = check_text("@ui 1\n@component t.U\n@derived i64 a = \"x\"\n<box>");
        defer r.free();
        expect(r.out.ran && r.diags.has(TYPE_MISMATCH), "non-fatal parse diagnostic still runs the checker");
    }
    // D27 + pair rule.
    expect_codes("int literal adapts to f64", string::tformat("%s@prop f64 x\n@derived bool a = x > 1 && 1 < x && x == 2\n", H), {});
    expect_codes("int literal does not adapt to a f64 slot read as i64", string::tformat("%s@prop i64 n\n@derived f64 a = n\n", H), { TYPE_MISMATCH });
    expect_codes("mixed i64 / f64 arithmetic", string::tformat("%s@prop i64 n\n@prop f64 x\n@derived f64 a = n + x\n", H), { TYPE_MISMATCH });
    expect_codes("min of mixed slots", string::tformat("%s@prop i64 n\n@prop f64 x\n@derived f64 a = min(x, n)\n", H), { TYPE_MISMATCH });
    expect_codes("min adapts a literal", string::tformat("%s@prop f64 x\n@derived f64 a = min(1, x)\n", H), {});
    expect_codes("round of i64 (C6)", string::tformat("%s@prop i64 n\n@derived f64 a = round(n)\n", H), { TYPE_MISMATCH });
    // Optionals (C2 / C3 / C5).
    expect_codes("?? needs an optional left", string::tformat("%s@prop i64 n\n@derived i64 a = n ?? 1\n", H), { TYPE_MISMATCH });
    expect_codes("?? right must be plain", string::tformat("%s@prop i64? n\n@prop i64? m\n@derived i64 a = n ?? m\n", H), { TYPE_MISMATCH });
    expect_codes("has() of a plain value", string::tformat("%s@prop i64 n\n@derived bool a = has(n)\n", H), { TYPE_MISMATCH });
    expect_codes("str of an optional", string::tformat("%s@prop i64? n\n@derived string a = str(n)\n", H), { OPTIONAL_AS_VALUE });
    expect_codes("interp of an optional", string::tformat("%s@prop i64? n\n\n<text>@n</text>\n", H), { OPTIONAL_AS_VALUE });
    expect_codes("optional wraps into optional", string::tformat("%s@prop i64 n\n@derived i64? a = n\n", H), {});
    expect_codes(". on an optional record", string::tformat("%s@record R { v: i64 }\n@prop R? r\n@derived i64 a = r.v\n", H), { OPTIONAL_AS_VALUE });
    expect_codes("?. on a plain record", string::tformat("%s@record R { v: i64 }\n@prop R r\n@derived i64? a = r?.v\n", H), { TYPE_MISMATCH });
    // Lists / records.
    expect_codes("list in an attribute", string::tformat("%s@record R { v: i64 }\n@prop list<R> l\n\n<box data-x=\"@(l)\"/>\n", H), { TYPE_MISMATCH });
    expect_codes("len of a list expression", string::tformat("%s@record R { v: i64 }\n@prop list<R> l\n@prop bool b\n@derived i64 a = len(b ? l : l)\n", H), { TYPE_MISMATCH });
    expect_codes("record equality", string::tformat("%s@record R { v: i64 }\n@prop R r\n@derived bool a = r == r\n", H), { TYPE_MISMATCH });
    expect_codes("derived list", string::tformat("%s@record R { v: i64 }\n@prop list<R> l\n@derived list<R> a = l\n", H), { BAD_TYPE });
    expect_codes("optional list", string::tformat("%s@record R { v: i64 }\n@prop list<R>? a\n", H), { BAD_TYPE });
    expect_codes("record field of record type", string::tformat("%s@record R { v: i64 }\n@record S { r: R }\n", H), { BAD_TYPE });
    expect_codes("duplicate field", string::tformat("%s@record R { v: i64; v: bool }\n", H), { DUPLICATE_NAME });
    expect_codes("duplicate event", string::tformat("%s@event e()\n@event e()\n", H), { DUPLICATE_NAME });
    expect_codes("foreach over a scalar", string::tformat("%s@prop i64 n\n\n<box>@foreach (r in n key r) { <box/> }</box>\n", H), { TYPE_MISMATCH });
    expect_codes("foreach over an unknown slot", string::tformat("%s\n<box>@foreach (r in nope key r) { <box/> }</box>\n", H), { UNKNOWN_NAME });
    expect_codes("row shadows a slot", string::tformat("%s@record R { v: i64 }\n@prop list<R> l\n\n<box>@foreach (l in l key l.v) { <box/> }</box>\n", H), { DUPLICATE_NAME });
    // Handlers.
    expect_codes("assign to a row", string::tformat("%s@record R { v: i64 }\n@prop list<R> l\n\n<box>@foreach (r in l key r.v) { <button on:click=\"r = r\"/> }</box>\n", H), { READONLY_TARGET });
    expect_codes("assign to derived", string::tformat("%s@derived i64 d = 1\n\n<button on:click=\"d = 2\"/>\n", H), { READONLY_TARGET });
    expect_codes("assign wrong type", string::tformat("%s@state i64 s\n\n<button on:click=\"s = true\"/>\n", H), { TYPE_MISMATCH });
    expect_codes("assign none to optional state", string::tformat("%s@state i64? s\n\n<button on:click=\"s = none; s = 3\"/>\n", H), {});
    expect_codes("emit wrong arity", string::tformat("%s@event e(i64 a)\n\n<button on:click=\"emit e(1, 2)\"/>\n", H), { BAD_EMIT });
    expect_codes("emit wrong arg type", string::tformat("%s@event e(i64 a)\n\n<button on:click=\"emit e(true)\"/>\n", H), { TYPE_MISMATCH });
    expect_codes("handler if needs bool", string::tformat("%s@state i64 s\n\n<button on:click=\"if (s) { s = 1 }\"/>\n", H), { TYPE_MISMATCH });
    expect_codes("unknown event argument", string::tformat("%s@state f64 s\n\n<box on:pointer-move=\"s = event.nope\"/>\n", H), { UNKNOWN_FIELD });
    expect_codes("event not on element is unknown (silent)", string::tformat("%s@state f64 s\n\n<text on:pointer-move=\"s = event.x\"/>\n", H), {});
    expect_codes("bare event", string::tformat("%s@state f64 s\n\n<box on:click=\"s = event\"/>\n", H), { TYPE_MISMATCH });
    // Classes / styles / if.
    expect_codes("class toggle needs bool", string::tformat("%s@prop i64 n\n\n<box class:on=\"n\"/>\n", H), { TYPE_MISMATCH });
    expect_codes("style needs f64", string::tformat("%s@prop string s\n\n<box style:width=\"s\"/>\n", H), { TYPE_MISMATCH });
    expect_codes("@if needs bool", string::tformat("%s@prop i64 n\n\n<box>@if (n) { <box/> }</box>\n", H), { TYPE_MISMATCH });
    expect_codes("fmt spec not literal", string::tformat("%s@prop string s\n@derived string a = fmt(1, s)\n", H), { FORMAT_MISMATCH });
    expect_codes("interp spec bundle grammar", string::tformat("%s@prop i64 n\n\n<text>@(n : 00d)</text>\n", H), { FORMAT_MISMATCH });
    expect_codes("x spec on f64", string::tformat("%s@prop f64 x\n\n<text>@(x : x)</text>\n", H), { FORMAT_MISMATCH });
    expect_codes("unknown builtin arity", string::tformat("%s@derived i64 a = min(1)\n", H), { UNKNOWN_BUILTIN });
    expect_codes("non-finite float literal", string::tformat("%s@derived f64 a = 1e999\n", H), { INVALID_NUMBER });
    // Poisoning: one error per bad subtree, no cascade.
    expect_codes("poison does not cascade", string::tformat("%s@derived i64 a = nope + 1 + nope2\n", H), { UNKNOWN_NAME, UNKNOWN_NAME });
    // Diagnostic cap: the checker stops at the cap (limit 3 -> 3 + UI1999).
    {
        Run r = check_text(string::tformat("%s@derived i64 a = x1\n@derived i64 b = x2\n@derived i64 c = x3\n@derived i64 d = x4\n@derived i64 e = x5\n", H), null, 3);
        defer r.free();
        expect(r.diags.len() == 4 && r.diags.has(TOO_MANY_DIAGS), "checker stops at the diagnostic cap");
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Fuzz: every prefix + byte mutations of the corpora through parse + check. No trap, <= limit + 1 diagnostics, every
// range inside the source, and the same input twice gives the same dump + diagnostics (Run.render = Checked.dump,
// then the rendered diagnostics).

const char[*] MUTATORS = { '"', '(', ')', '@', '{', '}', '.', '?', '1', 'e', '+', ' ', '\n' };
const String[*] FUZZ_CORPUS = { "types/counter.uix", "types/quick_settings.uix", "types/exprs.uix", "parse/syntax_edges.uix" };

fn String fuzz_violation(String src, bool twice)
{
    Run r = check_text(src);
    defer r.free();
    if (r.diags.len() > (sz)lang::MAX_DIAGS + 1) return "diag count";
    foreach (d : r.diags.items)
    {
        if (d.start > d.end || d.end > src.len) return "diag range";
        if (d.has_related && (d.related_start > d.related_end || d.related_end > src.len)) return "related range";
    }
    if (r.out.ran && r.out.info.len() != r.ast.nodes.len()) return "info table size";
    foreach (u : r.out.units)
    {
        if (!u.poisoned && (u.instrs > 4096 || u.max_stack > 64)) return "unit over the cost caps";
    }
    if (!twice) return "";
    DString a;
    a.init(mem);
    defer a.free();
    r.render(&a);
    Run s = check_text(src);
    defer s.free();
    DString b;
    b.init(mem);
    defer b.free();
    s.render(&b);
    if (a.str_view() != b.str_view()) return "nondeterministic";
    return "";
}

fn void checker_fuzz(String root)
{
    foreach (name : FUZZ_CORPUS)
    {
        String? src = load(root, name);
        if (catch err = src)
        {
            fail("missing fuzz corpus", name);
            continue;
        }
        uint bad = 0;
        String first = "";
        sz first_at = 0;
        for (sz k = 0; k <= src.len; k++)
        {
            String why = fuzz_violation(src[:k], k % 16 == 0);
            if (why.len && !bad++)
            {
                first = why;
                first_at = k;
            }
        }
        char[] buffer = mem::new_array(char, src.len);
        defer free(buffer);
        for (sz k = 0; k < src.len; k++)
        {
            foreach (mi, m : MUTATORS)
            {
                buffer[..] = src[..];
                buffer[k] = m;
                String why = fuzz_violation((String)buffer, (k + mi) % 16 == 0);
                if (why.len && !bad++)
                {
                    first = why;
                    first_at = k;
                }
            }
        }
        checks++;
        if (bad) fail(string::tformat("%s checker fuzz: %d violations", name, bad), string::tformat("(first at %d: %s)", first_at, first));
    }
}
