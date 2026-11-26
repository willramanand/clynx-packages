// FW-C1 parse checks: goldens, every-prefix truncation + byte-mutation corpus, cap +-1 tests, recovery + diag cap.
module fw::tests::parse;
import std::io;
import std::io::file;
import std::core::dstring;
import fw::compiler::lang;

uint failures;
uint checks;

fn void fail(String what, String detail = "")
{
    failures++;
    io::printfn("FAIL parse: %s %s", what, detail);
}

fn void expect(bool ok, String what)
{
    checks++;
    if (!ok) fail(what);
}

struct Parsed
{
    Ast ast;
    Diags diags;
}

fn void Parsed.free(&self)
{
    self.ast.free();
    self.diags.free();
}

fn Parsed parse_text(String src)
{
    Parsed p;
    p.ast.init(mem, src);
    p.diags.init(mem);
    lang::parse(src, &p.ast, &p.diags);
    return p;
}

<* Same parse with a lowered diagnostic cap, so every error / warning site is also exercised as the one that stops. *>
fn Parsed parse_text_capped(String src, uint limit)
{
    Parsed p;
    p.ast.init(mem, src);
    p.diags.init(mem);
    p.diags.limit = limit;
    lang::parse(src, &p.ast, &p.diags);
    return p;
}

// Lowered caps for the stop-at-cap sweep (0 = the first diagnostic already stops).
const uint[*] LOW_CAPS = { 0, 1, 2, 5 };

// Corpus files under tests/framework/compiler/parse/: <name>.uix + golden <name>.ast.
const String[*] CORPUS = { "counter", "quick_settings", "syntax_edges", "crlf", "recovery_decls",
                           "recovery_template", "recovery_handlers" };
// Corpora that must parse with zero diagnostics.
const String[*] CLEAN = { "counter", "quick_settings", "syntax_edges", "crlf" };

fn uint run(String root, bool update)
{
    goldens(root, update);
    corpus_fuzz(root);
    caps();
    deep_nesting();
    diag_cap();
    unit_cases();
    io::printfn("parse checks: %d", checks);
    return failures;
}

fn void render(Parsed* p, String src, DString* out)
{
    p.ast.dump(out);
    out.append_string("-- diagnostics\n");
    p.diags.render(src, out);
}

fn void corpus_path(DString* out, String root, String name, String ext)
{
    out.appendf("%s/tests/framework/compiler/parse/%s%s", root, name, ext);
}

fn bool is_clean(String name)
{
    foreach (c : CLEAN) if (c == name) return true;
    return false;
}

fn void goldens(String root, bool update)
{
    foreach (name : CORPUS)
    {
        DString path;
        path.init(mem);
        defer path.free();
        corpus_path(&path, root, name, ".uix");
        char[]? data = file::load(mem, path.str_view());
        if (catch err = data)
        {
            fail("missing corpus", path.str_view());
            continue;
        }
        defer free(data);
        String src = (String)data;
        Parsed p = parse_text(src);
        defer p.free();
        DString actual;
        actual.init(mem);
        defer actual.free();
        render(&p, src, &actual);
        if (is_clean(name)) expect(p.diags.len() == 0, string::tformat("%s parses without diagnostics", name));
        if (!is_clean(name)) expect(p.diags.len() > 1, string::tformat("%s reports several diagnostics", name));
        DString gpath;
        gpath.init(mem);
        defer gpath.free();
        corpus_path(&gpath, root, name, ".ast");
        if (update)
        {
            if (catch err = file::save(gpath.str_view(), actual.str_view())) fail("cannot write golden", gpath.str_view());
            continue;
        }
        char[]? golden = file::load(mem, gpath.str_view());
        if (catch err = golden)
        {
            fail("missing golden (run with -Update)", gpath.str_view());
            continue;
        }
        defer free(golden);
        checks++;
        if ((String)golden != actual.str_view()) report_diff(name, (String)golden, actual.str_view());
    }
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

// ---------------------------------------------------------------------------------------------------------------
// Structural invariants that must hold for any input (truncated, mutated, hostile).

fn String violation(Parsed* p, String src)
{
    uint n = (uint)src.len;
    uint strings = (uint)p.ast.strings.len();
    foreach (node : p.ast.nodes)
    {
        if (node.start > node.end || node.end > n) return "node range";
        if ((ulong)node.name.start + node.name.len > n || (ulong)node.name2.start + node.name2.len > n) return "node name span";
        if ((ulong)node.text.start + node.text.len > strings) return "node text span";
        if (node.first >= p.ast.nodes.len() || node.last >= p.ast.nodes.len() || node.next >= p.ast.nodes.len()) return "node link";
        if (node.height > lang::MAX_EXPR_DEPTH) return "node height";
    }
    // Children lie inside their parent's range; sibling chains are finite.
    foreach (node : p.ast.nodes)
    {
        sz steps = 0;
        for (uint c = node.first; c; c = p.ast.nodes[c].next)
        {
            if (++steps > p.ast.nodes.len()) return "child cycle";
            if (p.ast.nodes[c].start < node.start || p.ast.nodes[c].end > node.end) return "child outside parent";
        }
    }
    if (p.diags.len() > (sz)p.diags.limit + 1) return "diag count";
    foreach (d : p.diags.items)
    {
        if (d.start > d.end || d.end > n) return "diag range";
        if (d.has_related && (d.related_start > d.related_end || d.related_end > n)) return "diag related range";
    }
    DString out;
    out.init(mem);
    defer out.free();
    render(p, src, &out);
    return "";
}

fn bool invariants(Parsed* p, String src) => violation(p, src).len == 0;

const char[*] MUTATORS = { '"', '<', '>', '(', ')', '@', '{', '}', '\n', ';', '/', '*', '&' };

fn void corpus_fuzz(String root)
{
    foreach (name : CORPUS)
    {
        DString path;
        path.init(mem);
        defer path.free();
        corpus_path(&path, root, name, ".uix");
        char[]? data = file::load(mem, path.str_view());
        if (catch err = data) continue;
        defer free(data);
        String src = (String)data;
        uint bad_prefix = 0;
        String first_bad = "";
        sz first_at = 0;
        uint bad_capped = 0;     // same inputs with a lowered diagnostic cap (LOW_CAPS)
        String first_bad_c = "";
        sz first_at_c = 0;
        uint first_limit = 0;
        for (sz k = 0; k <= src.len; k++)
        {
            Parsed p = parse_text(src[:k]);
            String why = violation(&p, src[:k]);
            if (why.len && !bad_prefix++)
            {
                first_bad = why;
                first_at = k;
            }
            p.free();
            foreach (limit : LOW_CAPS)
            {
                Parsed q = parse_text_capped(src[:k], limit);
                String qwhy = violation(&q, src[:k]);
                if (qwhy.len && !bad_capped++)
                {
                    first_bad_c = qwhy;
                    first_at_c = k;
                    first_limit = limit;
                }
                q.free();
            }
        }
        checks++;
        if (bad_prefix)
        {
            fail(string::tformat("%s prefix invariants broken in %d prefixes", name, bad_prefix),
                 string::tformat("(first: length %d, %s)", first_at, first_bad));
        }
        char[] buffer = mem::new_array(char, src.len);
        defer free(buffer);
        uint bad_mutation = 0;
        String first_bad_m = "";
        sz first_at_m = 0;
        char first_m = 0;
        for (sz k = 0; k < src.len; k++)
        {
            foreach (mi, m : MUTATORS)
            {
                buffer[..] = data[..];
                buffer[k] = m;
                Parsed p = parse_text((String)buffer);
                String why = violation(&p, (String)buffer);
                if (why.len && !bad_mutation++)
                {
                    first_bad_m = why;
                    first_at_m = k;
                    first_m = m;
                }
                p.free();
                uint limit = LOW_CAPS[(k + mi) % LOW_CAPS.len];
                Parsed q = parse_text_capped((String)buffer, limit);
                String qwhy = violation(&q, (String)buffer);
                if (qwhy.len && !bad_capped++)
                {
                    first_bad_c = qwhy;
                    first_at_c = k;
                    first_limit = limit;
                }
                q.free();
            }
        }
        checks++;
        if (bad_capped)
        {
            fail(string::tformat("%s low-cap invariants broken in %d cases", name, bad_capped),
                 string::tformat("(first: offset %d, cap %d, %s)", first_at_c, first_limit, first_bad_c));
        }
        checks++;
        if (bad_mutation)
        {
            fail(string::tformat("%s mutation invariants broken in %d cases", name, bad_mutation),
                 string::tformat("(first: byte %d -> '%c', %s)", first_at_m, first_m, first_bad_m));
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Caps: limit passes, limit + 1 yields its code (framework-language.md §Security review point).

fn void expect_cap(String what, String src, bool over, DiagCode code)
{
    Parsed p = parse_text(src);
    defer p.free();
    checks++;
    bool has = p.diags.has(code);
    if (over && !has) fail(string::tformat("%s: limit+1 must report UI%d", what, code.number));
    if (!over && p.diags.len())
    {
        DString out;
        out.init(mem);
        defer out.free();
        p.diags.render(src, &out);
        fail(string::tformat("%s: limit must parse cleanly", what), out.str_view());
    }
    if (!invariants(&p, src)) fail(string::tformat("%s: invariants", what));
}

fn void cap_pair(String what, DiagCode code, DString* at_limit, DString* over)
{
    expect_cap(what, at_limit.str_view(), false, code);
    expect_cap(what, over.str_view(), true, code);
    at_limit.free();
    over.free();
}

fn DString new_text()
{
    DString s;
    s.init(mem);
    return s;
}

fn void caps()
{
    // File size: 4 MiB.
    {
        DString a = new_text();
        a.append_string("@ui 1\n//");
        a.append_char_repeat('x', lang::MAX_FILE_BYTES - a.len());
        DString b = new_text();
        b.append_string(a.str_view());
        b.append_char('x');
        cap_pair("file size", FILE_TOO_LARGE, &a, &b);
    }
    // Tokens: 1M. `@ui 1` = 2 tokens; each `<a/>` = 2 (open + `/>`); a trailing text run = 1.
    {
        Parsed probe = parse_text("@ui 1\n<a/><a/>");
        expect(probe.ast.token_count == 6, "token accounting: @ui 1 + 2 x <a/> = 6 tokens");
        probe.free();
        uint k = (lang::MAX_TOKENS - 2) / 2;
        DString a = new_text();
        a.append_string("@ui 1\n");
        a.append_string_repeat("<a/>", k);
        DString b = new_text();
        b.append_string(a.str_view());
        b.append_char('x');
        Parsed p = parse_text(a.str_view());
        expect(p.ast.token_count == lang::MAX_TOKENS, "token cap probe sits exactly at the limit");
        p.free();
        cap_pair("tokens", TOO_MANY_TOKENS, &a, &b);
    }
    // Template depth: 64 nested elements / blocks.
    {
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n");
        a.append_string_repeat("<box>", 64);
        a.append_string_repeat("</box>", 64);
        b.append_string("@ui 1\n");
        b.append_string_repeat("<box>", 65);
        b.append_string_repeat("</box>", 65);
        cap_pair("template depth (elements)", TEMPLATE_TOO_DEEP, &a, &b);
        a = new_text();
        b = new_text();
        a.append_string("@ui 1\n");
        a.append_string_repeat("<box>", 63);
        a.append_string("@if (x) { y }");
        a.append_string_repeat("</box>", 63);
        b.append_string("@ui 1\n");
        b.append_string_repeat("<box>", 64);
        b.append_string("@if (x) { y }");
        b.append_string_repeat("</box>", 64);
        cap_pair("template depth (blocks)", TEMPLATE_TOO_DEEP, &a, &b);
    }
    // Expression depth: 64 (tree height; parens, unary, left chains and right-assoc `??` all count).
    {
        cap_pair_expr("expression depth (parens)", "(", "1", ")", 63);
        cap_pair_expr("expression depth (unary)", "!", "x", "", 63);
        cap_pair_expr("expression depth (left chain)", "", "1", "+1", 63);
        cap_pair_expr("expression depth (coalesce chain)", "", "a", " ?? a", 63);
        cap_pair_expr("expression depth (member chain)", "", "a", ".b", 63);
        // Template path interpolation: `@a.b.c…`.
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n@a");
        a.append_string_repeat(".b", 63);
        b.append_string("@ui 1\n@a");
        b.append_string_repeat(".b", 64);
        cap_pair("expression depth (template path)", EXPR_TOO_DEEP, &a, &b);
    }
    // Attributes per element: 256.
    {
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n<box");
        b.append_string("@ui 1\n<box");
        for (uint i = 0; i < 256; i++)
        {
            a.appendf(" a%d", i);
            b.appendf(" a%d", i);
        }
        b.append_string(" extra");
        a.append_string("/>");
        b.append_string("/>");
        cap_pair("attributes", TOO_MANY_ATTRS, &a, &b);
    }
    // String length: 64 KiB (string literals and static attribute values).
    {
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n@derived string s = \"");
        a.append_char_repeat('s', lang::MAX_STRING_BYTES);
        a.append_string("\"\n");
        b.append_string("@ui 1\n@derived string s = \"");
        b.append_char_repeat('s', lang::MAX_STRING_BYTES + 1);
        b.append_string("\"\n");
        cap_pair("string literal length", STRING_TOO_LONG, &a, &b);
        a = new_text();
        b = new_text();
        a.append_string("@ui 1\n<box title=\"");
        a.append_char_repeat('s', lang::MAX_STRING_BYTES);
        a.append_string("\"/>");
        b.append_string("@ui 1\n<box title=\"");
        b.append_char_repeat('s', lang::MAX_STRING_BYTES - 1);
        b.append_string("&amp;s\"/>");
        cap_pair("attribute value length", STRING_TOO_LONG, &a, &b);
    }
    // Handler: 32 statements, nesting 4.
    {
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n<button on:click=\"a");
        a.append_string_repeat("; a", 31);
        a.append_string("\"/>");
        b.append_string("@ui 1\n<button on:click=\"a");
        b.append_string_repeat("; a", 32);
        b.append_string("\"/>");
        cap_pair("handler statements", TOO_MANY_STMTS, &a, &b);
        a = new_text();
        b = new_text();
        a.append_string("@ui 1\n<button on:click=\"");
        a.append_string_repeat("if (c) { ", 4);
        a.append_string("a");
        a.append_string_repeat(" }", 4);
        a.append_string("\"/>");
        b.append_string("@ui 1\n<button on:click=\"");
        b.append_string_repeat("if (c) { ", 5);
        b.append_string("a");
        b.append_string_repeat(" }", 5);
        b.append_string("\"/>");
        cap_pair("handler nesting", STMT_TOO_DEEP, &a, &b);
    }
    // Format width: 64.
    {
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n<text>@(x:.64f) @(n:064d)</text>");
        b.append_string("@ui 1\n<text>@(x:.65f)</text>");
        cap_pair("format width", FORMAT_TOO_WIDE, &a, &b);
    }
    // Name length: 255 bytes (impl cap).
    {
        DString a = new_text();
        DString b = new_text();
        a.append_string("@ui 1\n@state i64 ");
        a.append_char_repeat('n', 255);
        a.append_char('\n');
        b.append_string("@ui 1\n@state i64 ");
        b.append_char_repeat('n', 256);
        b.append_char('\n');
        cap_pair("name length", NAME_TOO_LONG, &a, &b);
    }
}

<* Hostile nesting far past each cap: the recursion guards (`enter()`, handler nesting skip) must stop it with the
   cap code before the stack runs out; node-height checks alone run only after recursion returns. *>
fn void deep_nesting()
{
    deep_case("expression recursion (500k parens)", "@ui 1\n@derived i64 x = ", "(", "1", "", 500_000, EXPR_TOO_DEEP);
    deep_case("expression recursion (500k unary)", "@ui 1\n@derived bool x = ", "!", "x", "", 500_000, EXPR_TOO_DEEP);
    deep_case("expression recursion (template)", "@ui 1\n<text>@(", "-", "1", ")</text>", 500_000, EXPR_TOO_DEEP);
    deep_case("handler nesting (100k if)", "@ui 1\n<button on:click=\"", "if (c) { ", "a", "\"/>", 100_000,
              STMT_TOO_DEEP);
}

fn void deep_case(String what, String head, String unit, String leaf, String tail, uint n, DiagCode code)
{
    DString s = new_text();
    defer s.free();
    s.append_string(head);
    s.append_string_repeat(unit, n);
    s.append_string(leaf);
    s.append_string(tail);
    expect_cap(what, s.str_view(), true, code);
}

fn void cap_pair_expr(String what, String open, String leaf, String close, uint levels)
{
    DString a = new_text();
    DString b = new_text();
    foreach (DString* s : { &a, &b })
    {
        uint n = s == &a ? levels : levels + 1;
        s.append_string("@ui 1\n@derived i64 x = ");
        s.append_string_repeat(open, n);
        s.append_string(leaf);
        s.append_string_repeat(close, n);
        s.append_char('\n');
    }
    cap_pair(what, EXPR_TOO_DEEP, &a, &b);
}

<* 100 diagnostics kept; the 101st error becomes UI1999 and stops the parse. *>
fn void diag_cap()
{
    DString a = new_text();
    DString b = new_text();
    defer a.free();
    defer b.free();
    a.append_string("@ui 1\n");
    a.append_string_repeat("@slot 1\n", 100);
    b.append_string("@ui 1\n");
    b.append_string_repeat("@slot 1\n", 150);
    Parsed p = parse_text(a.str_view());
    expect(p.diags.len() == 100 && !p.diags.has(TOO_MANY_DIAGS), "100 errors -> 100 diagnostics, no UI1999");
    p.free();
    p = parse_text(b.str_view());
    expect(p.diags.len() == 101 && p.diags.items[100].code == TOO_MANY_DIAGS && p.diags.count(TOO_MANY_DIAGS) == 1,
           "150 errors -> 100 diagnostics + UI1999");
    expect(invariants(&p, b.str_view()), "diag cap invariants");
    p.free();
    // Stops at the cap from inside the template (verifier repros): the warning or error that hits the cap must end
    // the parse cleanly, with no read past the source and no node past its end.
    cap_stop_case("100 errors + stray-declaration warning at the cap", a.str_view(), "<box/>\n@componnet\n");
    cap_stop_case("100 errors + stray '<' at the cap", a.str_view(), "<box>a< b</box>\n");
    DString w = new_text();
    defer w.free();
    w.append_string("@ui 1\n<box/>\n");
    w.append_string_repeat("@componnet\n", 150);
    p = parse_text(w.str_view());
    expect(p.diags.len() == 101 && p.diags.items[100].code == TOO_MANY_DIAGS && p.diags.items[99].severity == WARNING,
           "150 warnings -> 100 diagnostics + UI1999");
    expect(invariants(&p, w.str_view()), "warning cap invariants");
    p.free();
}

fn void cap_stop_case(String what, String errors, String tail)
{
    DString s = new_text();
    defer s.free();
    s.append_string(errors);
    s.append_string(tail);
    Parsed p = parse_text(s.str_view());
    defer p.free();
    expect(p.diags.len() == 101 && p.diags.items[100].code == TOO_MANY_DIAGS, what);
    String why = violation(&p, s.str_view());
    if (why.len) fail(what, why);
}

// ---------------------------------------------------------------------------------------------------------------
// Focused cases (U2 lexing, pragma, UTF-8, AST shape).

fn void expect_codes(String what, String src, DiagCode[] codes)
{
    Parsed p = parse_text(src);
    defer p.free();
    checks++;
    bool ok = p.diags.len() == codes.len;
    for (sz i = 0; ok && i < codes.len; i++) ok = p.diags.items[i].code == codes[i];
    if (!ok)
    {
        DString out;
        out.init(mem);
        defer out.free();
        p.diags.render(src, &out);
        fail(what, out.str_view());
    }
    if (!invariants(&p, src)) fail(string::tformat("%s: invariants", what));
}

fn void expect_dump(String what, String src, String want)
{
    Parsed p = parse_text(src);
    defer p.free();
    DString out;
    out.init(mem);
    defer out.free();
    render(&p, src, &out);
    checks++;
    if (out.str_view() != want) report_diff(what, want, out.str_view());
}

fn void unit_cases()
{
    expect_codes("missing pragma", "<box/>", { MISSING_PRAGMA });
    expect_codes("unsupported version", "@ui 2\n", { UNSUPPORTED_VERSION });
    expect_codes("minor version accepted", "@ui 1.3\n", {});
    expect_codes("invalid UTF-8 rejected first", "@ui 1\n<box>\xff</box>", { INVALID_UTF8 });
    expect_codes("overlong UTF-8 rejected", "@ui 1\n\xc0\xaf", { INVALID_UTF8 });
    expect_codes("surrogate UTF-8 rejected", "@ui 1\n\xed\xa0\x80", { INVALID_UTF8 });
    expect_codes("truncated UTF-8 rejected", "@ui 1\n\xe2\x82", { INVALID_UTF8 });
    expect_codes("BOM skipped", "\xef\xbb\xbf@ui 1\n<box/>", {});
    expect_codes("U2: string literal at operand position nests", "@ui 1\n<a class:x=\"a == \"b\"\"/>", {});
    expect_codes("U2: closing quote after operand", "@ui 1\n<a class:x=\"f(\"q\") && y\" b=\"c\"/>", {});
    expect_codes("unterminated directive value", "@ui 1\n<a class:x=\"y", { UNTERMINATED_STRING, UNCLOSED_ELEMENT });
    expect_codes("empty directive value", "@ui 1\n<a class:x=\"\"/>", { SYNTAX });
    expect_codes("reserved word as slot name", "@ui 1\n@state i64 key\n", { RESERVED_WORD });
    expect_codes("integer overflow", "@ui 1\n@state i64 x = 9223372036854775808\n", { INVALID_NUMBER });
    expect_codes("integer max", "@ui 1\n@state i64 x = 9223372036854775807\n", {});
    expect_codes("bad escape", "@ui 1\n@state string s = \"\\q\"\n", { INVALID_ESCAPE });
    expect_codes("surrogate escape", "@ui 1\n@state string s = \"\\u{D800}\"\n", { INVALID_ESCAPE });
    expect_codes("bad entity", "@ui 1\n<text>&nbsp;</text>", { INVALID_ENTITY });
    expect_codes("bare ampersand literal", "@ui 1\n<text>a & b</text>", {});
    expect_codes("unterminated template comment", "@ui 1\n@* never closed", { UNTERMINATED_COMMENT });
    expect_codes("unterminated block comment in header", "@ui 1\n/* never closed", { UNTERMINATED_COMMENT });
    expect_codes("unterminated style", "@ui 1\n<style>.a{}", { UNTERMINATED_STYLE });
    expect_codes("content after style", "@ui 1\n<style></style>\n<box/>", { CONTENT_AFTER_STYLE });
    expect_codes("nested style", "@ui 1\n<box><style>.a{}</style></box>", { NESTED_STYLE });
    expect_codes("plugin hash length", "@ui 1\n@import plugin acme.Chart 12ab\n", { SYNTAX });
    expect_codes("format spec", "@ui 1\n<text>@(x:q)</text>", { INVALID_FORMAT });
    expect_codes("lone at", "@ui 1\n<text>@ x</text>", { SYNTAX });
    // Declaration mode: an operator, member name or keyword argument never continues onto the next line.
    expect_codes("unary operand on next line", "@ui 1\n@state i64 n =\n-1\n", { SYNTAX });
    expect_codes("field name on next line", "@ui 1\n@derived i64 x = a.\nb\n", { SYNTAX });
    expect_codes("slot default on next line", "@ui 1\n@slot\ndefault\n", { SYNTAX });
    expect_dump("text split by a comment keeps one space", "@ui 1\n<text>Hello @* c *@ world</text>",
        "file @0..38\n"
        "  pragma 1.0 @0..5\n"
        "  element text @6..38\n"
        "    text \"Hello world\" @12..31\n"
        "-- diagnostics\n");
    expect_dump("blank split by a comment between interpolations", "@ui 1\n<text>@a @* c *@ @b</text>",
        "file @0..32\n"
        "  pragma 1.0 @0..5\n"
        "  element text @6..32\n"
        "    interp @12..14\n"
        "      ident a @13..14\n"
        "    text \" \" @14..23\n"
        "    interp @23..25\n"
        "      ident b @24..25\n"
        "-- diagnostics\n");
    expect_dump("misspelled declaration warns", "@ui 1\n<box/>\n@componnet X\n",
        "file @0..26\n"
        "  pragma 1.0 @0..5\n"
        "  element box / @6..12\n"
        "  interp @13..23\n"
        "    ident componnet @14..23\n"
        "  text \" X\" @23..26\n"
        "-- diagnostics\n"
        "UI1031 3:1-3:11 warning: line looks like a declaration but is read as template content: "
        "declarations come before the first markup and are spelled exactly\n");
    expect_dump("late declaration warns", "@ui 1\n<box/>\n@state i64 n\n",
        "file @0..26\n"
        "  pragma 1.0 @0..5\n"
        "  element box / @6..12\n"
        "  interp @13..19\n"
        "    ident state @14..19\n"
        "  text \" i64 n\" @19..26\n"
        "-- diagnostics\n"
        "UI1031 3:1-3:7 warning: line looks like a declaration but is read as template content: "
        "declarations come before the first markup and are spelled exactly\n");
    expect_codes("interpolation mid-line does not warn", "@ui 1\n<box/> @stat\n", {});
    expect_dump("U2 interpolated attribute shape", "@ui 1\n<a b=\"@(\"x)\" + y)\"/>",
        "file @0..26\n"
        "  pragma 1.0 @0..5\n"
        "  element a / @6..26\n"
        "    attr b expr @9..24\n"
        "      binary + @14..22\n"
        "        string \"x)\" @14..18\n"
        "        ident y @21..22\n"
        "-- diagnostics\n");
}
