// Ptah framework compiler: `.uix` template (markup) parsing (FW-C1). Byte-wise scanner; code regions inside markup
// (`@(…)`, `@if (…) {`, attribute expressions, handlers) switch to the code lexer at an exact byte position.
// Attribute expressions follow U2: Razor-quoted, string literals + parens nest, the closing `"` counts only where an
// operator (or a statement end) may follow at paren depth 0.
module fw::compiler::lang;

fn bool is_alnum(char c) @inline => (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
fn bool is_name_char(char c) @inline => is_ident_char(c) || c == '-';
fn bool is_tag_char(char c) @inline => is_ident_char(c) || c == '-' || c == '.';

fn bool is_template_kind(NodeKind k) @inline
{
    return k == TEXT || k == INTERP || k == ELEMENT || k == IF || k == FOREACH || k == STYLE;
}

fn uint Parser.skip_ws(&self, uint p)
{
    while (p < self.len && is_space(self.src[p])) p++;
    return p;
}

fn bool Parser.starts_with(&self, uint p, String s)
{
    if (p > self.len || (sz)(self.len - p) < s.len) return false;
    return self.src[p:s.len] == s;
}

fn bool Parser.word_at(&self, uint p, String w)
{
    return self.starts_with(p, w) && !is_ident_char(self.byte(p + (uint)w.len));
}

<* End of an attribute-style name `[A-Za-z_][A-Za-z0-9_-]*` starting at p (p itself when absent). *>
fn uint Parser.name_end(&self, uint p)
{
    if (!is_ident_start(self.byte(p))) return p;
    uint q = p + 1;
    while (is_name_char(self.byte(q))) q++;
    return q;
}

fn uint Parser.tag_end(&self, uint p)
{
    if (!is_ident_start(self.byte(p))) return p;
    uint q = p + 1;
    while (is_tag_char(self.byte(q))) q++;
    return q;
}

fn uint Parser.skip_to_gt(&self, uint p)
{
    while (p < self.len && self.src[p] != '>' && self.src[p] != '<') p++;
    if (self.byte(p) == '>') p++;
    return p;
}

<* `@` at p starts code unless it is `@@` or glued after a letter/digit (`a@b.c`). *>
fn bool Parser.code_at_sign(&self, uint p)
{
    if (self.byte(p + 1) == '@') return false;
    if (p > 0 && p - 1 < self.len && is_alnum(self.src[p - 1])) return false;
    return true;
}

fn void Parser.push_byte(&self, char c) @inline => self.ast.strings.push(c);

// ---------------------------------------------------------------------------------------------------------------
// Template nodes

fn void Parser.template(&self, uint parent, Term term)
{
    while (!self.fatal && self.pos < self.len)
    {
        uint p = self.pos;
        char c = self.src[p];
        if (c == '<')
        {
            char n = self.byte(p + 1);
            if (n == '/')
            {
                if (term == ELEMENT) return;
                if (term == BLOCK && self.matches_open(self.slice(p + 2, self.tag_end(p + 2)))) return;
                self.stray_close();
                continue;
            }
            if (self.at_style_open(p))
            {
                self.style(parent, term);
                continue;
            }
            if (is_ident_start(n))
            {
                self.element(parent);
                continue;
            }
            self.error(UNEXPECTED_CHAR, p, p + 1, "'<' must start a tag; write &lt; for a literal '<'");
            if (self.fatal) return;   // diagnostic cap reached: stop() moved pos to the end
            self.text_run(parent, term, true);
            continue;
        }
        if (c == '}' && term == BLOCK) return;
        if (c == '@' && self.code_at_sign(p))
        {
            self.at_code(parent);
            continue;
        }
        self.text_run(parent, term, false);
    }
}

fn void Parser.text_run(&self, uint parent, Term term, bool force)
{
    if (self.fatal || self.pos >= self.len) return;   // callers scan from pos < len; a stop() moved pos to the end
    uint s = self.pos;
    uint p = s;
    uint mark = (uint)self.ast.strings.len();
    bool space = false;
    // A run split only by a comment (or a recovered error) continues the previous TEXT node, so whitespace on
    // both sides collapses to one space instead of doubling or being dropped as blank.
    uint merge = self.ast.at(parent).last;
    if (merge && self.ast.at(merge).kind == TEXT && self.ast.at(merge).text.start + self.ast.at(merge).text.len == mark)
    {
        mark = self.ast.at(merge).text.start;
        if (self.ast.at(merge).text.len && self.ast.strings[(sz)self.ast.strings.len() - 1] == ' ')
        {
            self.ast.strings.pop()!!;
            space = true;
        }
    }
    else
    {
        merge = 0;
    }
    while (p < self.len)
    {
        char c = self.src[p];
        if (!force || p != s)
        {
            if (c == '<') break;
            if (c == '}' && term == BLOCK) break;
            if (c == '@')
            {
                if (self.byte(p + 1) == '@')
                {
                    if (space) self.push_byte(' ');
                    space = false;
                    self.push_byte('@');
                    p += 2;
                    continue;
                }
                if (self.code_at_sign(p)) break;
            }
        }
        if (is_space(c))
        {
            space = true;
            p++;
            continue;
        }
        if (space) self.push_byte(' ');
        space = false;
        if (c == '&')
        {
            p = self.entity(p);
            continue;
        }
        self.push_byte(c);
        p++;
    }
    if (space) self.push_byte(' ');
    if (p == s) p = s + 1;   // defensive: every caller guarantees progress
    if (merge)
    {
        self.ast.at(merge).text = { mark, (uint)self.ast.strings.len() - mark };
        self.ast.at(merge).end = p;
        self.pos = p;
        return;
    }
    uint n = self.ast.add(TEXT, s, p);
    self.ast.at(n).text = { mark, (uint)self.ast.strings.len() - mark };
    self.ast.append(parent, n);
    self.count();
    self.pos = p;
}

fn void Parser.at_code(&self, uint parent)
{
    uint s = self.pos;
    char n = self.byte(s + 1);
    if (n == '*')
    {
        uint q = s + 2;
        while (q + 1 < self.len && !(self.src[q] == '*' && self.src[q + 1] == '@')) q++;
        if (q + 1 >= self.len)
        {
            self.error(UNTERMINATED_COMMENT, s, s + 2, "'@*' comment needs a closing '*@'");
            self.pos = (uint)self.len;
            return;
        }
        self.pos = q + 2;
        self.count();
        return;
    }
    if (n == '(')
    {
        self.interp_expr(parent, false);
        return;
    }
    if (is_ident_start(n))
    {
        if (self.word_at(s + 1, "if"))
        {
            self.if_block(parent);
            return;
        }
        if (self.word_at(s + 1, "foreach"))
        {
            self.foreach_block(parent);
            return;
        }
        if (self.ast.at(parent).kind == FILE) self.check_stray_decl(s);
        if (self.fatal) return;   // the warning hit the diagnostic cap
        self.path_interp(parent);
        return;
    }
    self.error(SYNTAX, s, s + 1, "expected an expression, 'if' or 'foreach' after '@' (write @@ for a literal '@')");
    self.pos = s + 1;
}

<* A top-level `@word` that starts a line and is within edit distance 2 of a declaration keyword is most likely a
   misspelled or misplaced declaration (`@componnet`, `@state` after markup): warn, then parse it as an interpolation. *>
fn void Parser.check_stray_decl(&self, uint s)
{
    uint b = s;
    while (b > 0 && (self.src[b - 1] == ' ' || self.src[b - 1] == '\t')) b--;
    if (b > 0 && self.src[b - 1] != '\n') return;
    uint e = s + 1;
    while (e < self.len && is_ident_char(self.src[e])) e++;
    String w = (String)self.src[s + 1:e - s - 1];
    foreach (k : DECL_WORDS)
    {
        if (edit_distance_le2(w, k))
        {
            self.warn(DECL_IN_TEMPLATE, s, e, "declarations come before the first markup and are spelled exactly");
            return;
        }
    }
}

const String[] DECL_WORDS = { "component", "import", "record", "prop", "state", "derived", "event", "slot" };

<* Levenshtein distance <= 2, on words of at most 16 bytes (longer words never match a keyword within 2). *>
fn bool edit_distance_le2(String a, String b)
{
    if (a.len > 16 || b.len > 16) return false;
    if ((a.len > b.len ? a.len - b.len : b.len - a.len) > 2) return false;
    uint[17] prev;
    uint[17] cur;
    for (uint j = 0; j <= b.len; j++) prev[j] = j;
    for (uint i = 1; i <= a.len; i++)
    {
        cur[0] = i;
        for (uint j = 1; j <= b.len; j++)
        {
            uint cost = a[i - 1] == b[j - 1] ? 0 : 1;
            uint v = prev[j - 1] + cost;
            if (prev[j] + 1 < v) v = prev[j] + 1;
            if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
            cur[j] = v;
        }
        prev = cur;
    }
    return prev[b.len] <= 2;
}

<* `@(expr [: spec])` at self.pos. *>
fn void Parser.interp_expr(&self, uint parent, bool in_attr)
{
    uint s = self.pos;
    uint n = self.ast.add(INTERP, s, s);
    self.ast.append(parent, n);
    self.count();
    uint saved = self.group_depth;
    self.group_depth = 1;
    self.code_at(s + 2);
    if (self.tok.kind == RPAREN)
    {
        self.error(SYNTAX, s, self.tok.end, "expected an expression inside '@( )'");
        self.ast.append(n, self.error_node());
        self.count();
        self.group_depth = saved;
        self.pos = self.tok.end;
        if (!self.fatal) self.ast.at(n).end = self.pos;
        return;
    }
    uint e = self.expr();
    self.ast.append(n, e);
    self.group_depth = saved;
    if (self.fatal) return;
    if (self.tok.kind == COLON)
    {
        uint fs = self.tok.end;
        uint q = fs;
        while (q < self.len && self.src[q] != ')' && self.src[q] != '"' && self.src[q] != '\n' && self.src[q] != '<') q++;
        if (self.byte(q) != ')')
        {
            self.error(SYNTAX, fs, q, "expected ')' after the format spec");
            self.pos = q;
        }
        else
        {
            self.count();
            self.format_spec(n, fs, q);
            self.pos = q + 1;
            self.count();
        }
    }
    else if (self.tok.kind == RPAREN)
    {
        self.count();
        self.pos = self.tok.end;
    }
    else
    {
        self.error_tok("expected ')'");
        self.pos = self.skip_paren_tail(self.tok.start, in_attr);
    }
    self.ast.at(n).end = self.pos;
}

<* Format spec mini-language (framework-language.md §Expression language): `d ,d 0Nd x X .Nf .N%`, N <= 64. *>
fn void Parser.format_spec(&self, uint n, uint fs, uint fe)
{
    while (fs < fe && self.src[fs] == ' ') fs++;
    while (fe > fs && self.src[fe - 1] == ' ') fe--;
    String spec = self.slice(fs, fe);
    bool ok = false;
    uint width = 0;
    bool too_wide = false;
    if (spec == "d" || spec == ",d" || spec == "x" || spec == "X")
    {
        ok = true;
    }
    else if (spec.len >= 3 && ((spec[0] == '0' && spec[^1] == 'd') || (spec[0] == '.' && (spec[^1] == 'f' || spec[^1] == '%'))))
    {
        ok = true;
        for (sz i = 1; i + 1 < spec.len; i++)
        {
            if (!is_digit(spec[i]))
            {
                ok = false;
                break;
            }
            if (i > 3)
            {
                too_wide = true;
                continue;
            }
            width = width * 10 + (spec[i] - '0');
        }
        if (width > MAX_FORMAT_WIDTH) too_wide = true;
    }
    if (!ok)
    {
        self.error(INVALID_FORMAT, fs, fe > fs ? fe : fs + 1, "expected d ,d 0Nd x X .Nf or .N%");
        return;
    }
    if (too_wide)
    {
        self.error(FORMAT_TOO_WIDE, fs, fe, "");
        return;
    }
    uint mark = (uint)self.ast.strings.len();
    foreach (c : spec) self.push_byte(c);
    Node* node = self.ast.at(n);
    node.text = { mark, (uint)spec.len };
    node.flags |= F_HAS_FMT;
}

<* Error resync inside `@( … )`: to the matching `)` (consumed); in an attribute stops before a depth-0 `"`. *>
fn uint Parser.skip_paren_tail(&self, uint from, bool in_attr)
{
    uint depth = 0;
    uint p = from;
    while (p < self.len)
    {
        char c = self.src[p];
        switch (c)
        {
            case '(':
                depth++;
            case ')':
                if (!depth) return p + 1;
                depth--;
            case '"':
                if (in_attr && !depth) return p;
                p++;
                while (p < self.len && self.src[p] != '"' && self.src[p] != '\n') p += self.src[p] == '\\' ? 2 : 1;
                if (p >= self.len) return (uint)self.len;
            case '\n':
            case '<':
                if (!in_attr && !depth) return p;
            default:
                break;
        }
        p++;
    }
    return (uint)self.len;
}

<* Error resync for a directive / handler attribute value: past the depth-0 closing `"`. *>
fn uint Parser.skip_attr_tail(&self, uint from)
{
    uint depth = 0;
    uint p = from;
    while (p < self.len)
    {
        char c = self.src[p];
        if (c == '(') depth++;
        if (c == ')' && depth) depth--;
        if (c == '"')
        {
            if (!depth) return p + 1;
            p++;
            while (p < self.len && self.src[p] != '"' && self.src[p] != '\n') p += self.src[p] == '\\' ? 2 : 1;
            if (p >= self.len) return (uint)self.len;
        }
        p++;
    }
    return (uint)self.len;
}

<* `@path` (`@a.b.c`; stops at `.` not followed by an identifier). *>
fn void Parser.path_interp(&self, uint parent)
{
    if (self.fatal || self.pos >= self.len) return;
    uint s = self.pos;
    uint p = s + 1;
    uint q = p;
    while (q < self.len && is_ident_char(self.src[q])) q++;
    String w = self.slice(p, q);
    if (is_reserved(w) && w != "event") self.error(RESERVED_WORD, p, q, "");
    self.check_name(p, q);
    uint x = self.leaf(w == "event" ? EVENT_REF : IDENT, p, q);
    self.count();
    while (!self.fatal && self.byte(q) == '.' && is_ident_start(self.byte(q + 1)))
    {
        uint a = q + 1;
        uint b = a;
        while (b < self.len && is_ident_char(self.src[b])) b++;
        self.check_name(a, b);
        uint m = self.ast.add(MEMBER, p, b);
        self.ast.at(m).name = { a, b - a };
        self.ast.append(m, x);
        self.finish(m);
        self.count();
        x = m;
        q = b;
    }
    uint n = self.ast.add(INTERP, s, q);
    self.ast.append(n, x);
    self.ast.append(parent, n);
    self.pos = q;
}

<* Opens the `{` block after an `@if`/`@foreach` header; on a broken header resyncs to a `{` on the same line. *>
fn bool Parser.block_open(&self, uint parent, bool header_ok)
{
    if (self.fatal) return false;
    if (header_ok && self.tok.kind == LBRACE)
    {
        self.block(parent, self.tok.start);
        return true;
    }
    if (header_ok) self.error_tok("expected '{'");
    uint p = self.tok.start;
    while (p < self.len && self.src[p] != '{' && self.src[p] != '\n' && self.src[p] != '<' && self.src[p] != '}') p++;
    if (self.byte(p) == '{')
    {
        self.block(parent, p);
        return true;
    }
    self.pos = p;
    return false;
}

fn void Parser.block(&self, uint parent, uint open)
{
    if (self.tmpl_depth >= MAX_TEMPLATE_DEPTH)
    {
        self.fatal_error(TEMPLATE_TOO_DEEP, open, open + 1, "");
        return;
    }
    uint b = self.ast.add(BLOCK, open, open + 1);
    self.ast.append(parent, b);
    self.count();
    self.pos = open + 1;
    self.tmpl_depth++;
    self.template(b, BLOCK);
    self.tmpl_depth--;
    if (self.fatal) return;
    self.normalize(b);
    if (self.byte(self.pos) == '}')
    {
        self.pos++;
        self.count();
    }
    else
    {
        self.error(UNCLOSED_BLOCK, open, open + 1, "");
    }
    self.ast.at(b).end = self.pos;
}

<* `@if (c) { … } else if (c) { … } else { … }`: one IF node, children = cond, block pairs + optional else block. *>
fn void Parser.if_block(&self, uint parent)
{
    uint s = self.pos;
    uint n = self.ast.add(IF, s, s);
    self.ast.append(parent, n);
    self.count();
    uint saved = self.group_depth;
    self.code_at(s + 3);
    while (!self.fatal)
    {
        bool ok = self.expect(LPAREN, "expected '(' after if");
        uint cond;
        if (ok)
        {
            self.group_depth = 1;
            cond = self.expr();
            self.group_depth = saved;
            ok = self.expect(RPAREN, "expected ')'");
        }
        else
        {
            cond = self.error_node();
        }
        self.ast.append(n, cond);
        if (!self.block_open(n, ok)) break;
        uint q = self.skip_ws(self.pos);
        if (!self.word_at(q, "else")) break;
        self.count();
        q = self.skip_ws(q + 4);
        if (self.byte(q) == '{')
        {
            self.block(n, q);
            break;
        }
        if (self.word_at(q, "if"))
        {
            self.count();
            self.code_at(q + 2);
            continue;
        }
        self.error(SYNTAX, q, q + 1, "expected '{' or 'if' after else");
        self.pos = q;
        break;
    }
    self.group_depth = saved;
    if (!self.fatal) self.ast.at(n).end = self.pos;
}

<* `@foreach (row in source key path) { … }`: children = key path expr, block. *>
fn void Parser.foreach_block(&self, uint parent)
{
    uint s = self.pos;
    uint n = self.ast.add(FOREACH, s, s);
    self.ast.append(parent, n);
    self.count();
    uint saved = self.group_depth;
    self.code_at(s + 8);
    bool ok = self.expect(LPAREN, "expected '(' after foreach");
    uint key = 0;
    if (ok)
    {
        self.group_depth = 1;
        Span row;
        ok = self.ident(&row, "expected a row variable name");
        if (ok) self.ast.at(n).name = row;
        if (ok && !self.tok_is("in"))
        {
            self.error_tok("expected 'in'");
            ok = false;
        }
        if (ok) self.advance();
        Span source;
        if (ok) ok = self.ident(&source, "expected a list slot name");
        if (ok) self.ast.at(n).name2 = source;
        if (ok && !self.tok_is("key"))
        {
            self.error_tok("expected 'key' (a key path is mandatory)");
            ok = false;
        }
        if (ok) self.advance();
        Span first;
        uint kstart = self.tok.start;
        if (ok) ok = self.ident(&first, "expected a key path");
        if (ok)
        {
            key = self.leaf(IDENT, first.start, first.start + first.len);
            while (!self.fatal && self.tok.kind == DOT)
            {
                self.advance();
                Span field;
                if (!self.ident(&field, "expected a field name"))
                {
                    ok = false;
                    break;
                }
                uint m = self.ast.add(MEMBER, kstart, field.start + field.len);
                self.ast.at(m).name = field;
                self.ast.append(m, key);
                self.finish(m);
                key = m;
            }
        }
        self.group_depth = saved;
        if (ok) ok = self.expect(RPAREN, "expected ')'");
    }
    self.group_depth = saved;
    if (self.fatal) return;
    self.ast.append(n, key ? key : self.error_node());
    self.block_open(n, ok);
    if (!self.fatal) self.ast.at(n).end = self.pos;
}

// ---------------------------------------------------------------------------------------------------------------
// Elements + attributes

fn bool Parser.matches_open(&self, String name)
{
    if (!name.len) return false;
    for (uint i = 0; i < self.open_count && i < MAX_TEMPLATE_DEPTH; i++)
    {
        Span s = self.open_names[i];
        if (self.src[s.start:s.len] == name) return true;
    }
    return false;
}

fn void Parser.stray_close(&self)
{
    uint s = self.pos;
    uint q = self.skip_to_gt(s + 2);
    self.error(STRAY_CLOSE, s, q, "");
    self.pos = q;
    self.count();
}

fn void Parser.element(&self, uint parent)
{
    uint s = self.pos;
    uint ns = s + 1;
    uint ne = self.tag_end(ns);
    if (self.tmpl_depth >= MAX_TEMPLATE_DEPTH)
    {
        self.fatal_error(TEMPLATE_TOO_DEEP, s, ne, "");
        return;
    }
    self.check_name(ns, ne);
    uint el = self.ast.add(ELEMENT, s, ne);
    self.ast.at(el).name = { ns, ne - ns };
    self.ast.append(parent, el);
    self.count();
    self.pos = ne;
    uint attrs = 0;
    while (true)
    {
        if (self.fatal) return;
        uint p = self.skip_ws(self.pos);
        self.pos = p;
        if (p >= self.len)
        {
            self.error(UNCLOSED_ELEMENT, s, ne, "expected '>' or '/>'");
            self.ast.at(el).end = p;
            return;
        }
        char c = self.src[p];
        if (c == '/' && self.byte(p + 1) == '>')
        {
            self.pos = p + 2;
            self.ast.at(el).flags |= F_SELF_CLOSING;
            self.ast.at(el).end = self.pos;
            self.count();
            return;
        }
        if (c == '>')
        {
            self.pos = p + 1;
            self.count();
            break;
        }
        if (c == '<')
        {
            self.error(SYNTAX, p, p + 1, "expected '>' or '/>' before '<'");
            self.ast.at(el).end = p;
            return;
        }
        if (++attrs > MAX_ATTRS)
        {
            self.fatal_error(TOO_MANY_ATTRS, p, p + 1, "");
            return;
        }
        self.attribute(el);
        if (self.pos == p)
        {
            uint q = p + 1;
            while (q < self.len && (self.src[q] & 0xC0) == 0x80) q++;
            self.error(UNEXPECTED_CHAR, p, q, "expected an attribute name, '>' or '/>'");
            self.pos = q;
        }
    }
    if (self.open_count < MAX_TEMPLATE_DEPTH) self.open_names[self.open_count] = { ns, ne - ns };
    self.open_count++;
    self.tmpl_depth++;
    self.template(el, ELEMENT);
    self.tmpl_depth--;
    self.open_count--;
    if (self.fatal) return;
    self.normalize(el);
    if (self.pos >= self.len)
    {
        self.error(UNCLOSED_ELEMENT, s, ne, "missing closing tag");
        self.ast.at(el).end = self.pos;
        return;
    }
    // At "</".
    uint cs = self.pos;
    uint cn = cs + 2;
    uint ce = self.tag_end(cn);
    String close = self.slice(cn, ce);
    if (close == self.slice(ns, ne))
    {
        uint q = self.skip_ws(ce);
        if (self.byte(q) == '>')
        {
            q++;
        }
        else
        {
            self.error(SYNTAX, ce, ce, "expected '>'");
        }
        self.pos = q;
        self.count();
        self.ast.at(el).end = q;
        return;
    }
    self.error_related(MISMATCHED_CLOSE, cs, ce, "closing tag does not match the open element", s, ne);
    if (self.matches_open(close))
    {
        self.ast.at(el).end = cs;   // leave it for the matching ancestor
        return;
    }
    self.pos = self.skip_to_gt(ce);
    self.count();
    self.ast.at(el).end = self.pos;
}

<* Recovery after a malformed attribute name ending at p: skips an `="…"` value so it is not re-read as names. *>
fn void Parser.skip_bad_value(&self, uint p)
{
    int v = self.attr_eq(p);
    if (v >= 0) self.pos = self.skip_attr_tail((uint)v);
}

<* After an attribute name ending at p: -1 = no value, -2 = malformed value (reported), else value start (after `"`). *>
fn int Parser.attr_eq(&self, uint p)
{
    uint q = self.skip_ws(p);
    if (self.byte(q) != '=')
    {
        self.pos = p;
        return -1;
    }
    q = self.skip_ws(q + 1);
    if (self.byte(q) != '"')
    {
        self.error(SYNTAX, q, q < self.len ? q + 1 : q, "attribute values are double-quoted");
        while (q < self.len && !is_space(self.src[q]) && self.src[q] != '>' && self.src[q] != '<'
               && !(self.src[q] == '/' && self.byte(q + 1) == '>')) q++;
        self.pos = q;
        return -2;
    }
    self.pos = q + 1;
    return (int)(q + 1);
}

fn void Parser.attribute(&self, uint el)
{
    uint s = self.pos;
    if (self.starts_with(s, "@bind:"))
    {
        uint ps = s + 6;
        uint pe = self.name_end(ps);
        if (pe == ps)
        {
            self.error(SYNTAX, s, ps, "expected a property name after '@bind:'");
            self.skip_bad_value(ps);
            return;
        }
        self.check_name(ps, pe);
        uint n = self.ast.add(ATTR_BIND, s, pe);
        self.ast.at(n).name = { ps, pe - ps };
        self.ast.append(el, n);
        self.count();
        int v = self.attr_eq(pe);
        if (v == -1) self.error(SYNTAX, s, pe, "'@bind:' needs a value naming a @state slot");
        if (v >= 0) self.bind_value(n, (uint)v);
        self.ast.at(n).end = self.pos;
        return;
    }
    uint ne = self.name_end(s);
    if (ne == s) return;
    String name = self.slice(s, ne);
    NodeKind kind = ATTR;
    Span main = { s, ne - s };
    Span unit = {};
    uint end = ne;
    if (self.byte(ne) == ':' && (name == "class" || name == "style" || name == "on"))
    {
        uint ss = ne + 1;
        uint se = self.name_end(ss);
        if (se == ss)
        {
            self.error(SYNTAX, s, ss, "expected a name after ':'");
            self.skip_bad_value(ss);
            return;
        }
        kind = name == "class" ? ATTR_CLASS : name == "style" ? ATTR_STYLE : ATTR_ON;
        main = { ss, se - ss };
        end = se;
        if (kind == ATTR_STYLE && self.byte(se) == '.')
        {
            uint ue = self.name_end(se + 1);
            if (ue == se + 1)
            {
                self.error(SYNTAX, se, se + 1, "expected a unit after '.'");
            }
            else
            {
                unit = { se + 1, ue - se - 1 };
                self.check_name(se + 1, ue);
            }
            end = ue > se + 1 ? ue : se + 1;
        }
    }
    self.check_name(main.start, main.start + main.len);
    uint n = self.ast.add(kind, s, end);
    self.ast.at(n).name = main;
    self.ast.at(n).name2 = unit;
    self.ast.append(el, n);
    self.count();
    int v = self.attr_eq(end);
    if (v == -1)
    {
        if (kind == ATTR)
        {
            self.ast.at(n).attr_value = VALUELESS;
        }
        else
        {
            self.error(SYNTAX, s, end, "directive attributes need a quoted value");
        }
    }
    if (v >= 0)
    {
        switch (kind)
        {
            case ATTR: self.attr_string(n, (uint)v);
            case ATTR_ON: self.handler(n, (uint)v);
            default: self.directive_expr(n, (uint)v);
        }
    }
    if (!self.fatal) self.ast.at(n).end = self.pos;
}

fn void Parser.flush_segment(&self, uint n, uint s, uint e, uint mark, uint* literal)
{
    if (self.ast.strings.len() == mark) return;
    Span text = self.close_text(mark, s, e);
    uint t = self.ast.add(TEXT, s, e);
    self.ast.at(t).text = text;
    self.ast.append(n, t);
    self.count();
    *literal += text.len;
}

<* Plain attribute value: static text, a single typed expression, or string interpolation. *>
fn void Parser.attr_string(&self, uint n, uint v)
{
    uint p = v;
    uint seg = p;
    uint mark = (uint)self.ast.strings.len();
    uint interps = 0;
    uint literal = 0;
    bool closed = false;
    while (!self.fatal && p < self.len)
    {
        char c = self.src[p];
        if (c == '"')
        {
            closed = true;
            break;
        }
        if (c == '@')
        {
            char nx = self.byte(p + 1);
            if (nx == '@')
            {
                self.push_byte('@');
                p += 2;
                continue;
            }
            if (self.code_at_sign(p))
            {
                if (nx == '(' || is_ident_start(nx))
                {
                    self.flush_segment(n, seg, p, mark, &literal);
                    self.pos = p;
                    if (nx == '(')
                    {
                        self.interp_expr(n, true);
                    }
                    else
                    {
                        self.path_interp(n);
                    }
                    interps++;
                    p = self.pos;
                    seg = p;
                    mark = (uint)self.ast.strings.len();
                    continue;
                }
                self.error(SYNTAX, p, p + 1, "expected an expression after '@' (write @@ for a literal '@')");
                p++;
                continue;
            }
        }
        if (c == '&')
        {
            p = self.entity(p);
            continue;
        }
        if (c == '\r' && self.byte(p + 1) == '\n')   // CRLF source: values keep LF only
        {
            p++;
            continue;
        }
        self.push_byte(c);
        p++;
    }
    if (self.fatal) return;
    self.flush_segment(n, seg, p, mark, &literal);
    if (!closed)
    {
        self.error(UNTERMINATED_STRING, v - 1, p, "attribute value is missing its closing '\"'");
        self.pos = (uint)self.len;
    }
    else
    {
        self.pos = p + 1;
    }
    Node* a = self.ast.at(n);
    if (!interps)
    {
        a.attr_value = STATIC;
        a.text = a.first ? self.ast.at(a.first).text : (Span){ mark, 0 };
        a.first = 0;
        a.last = 0;
        return;
    }
    uint only = a.first;
    if (interps == 1 && !literal && only == a.last && self.ast.at(only).kind == INTERP
        && !(self.ast.at(only).flags & F_HAS_FMT))
    {
        uint e = self.ast.at(only).first;
        a.attr_value = EXPR;
        a.first = e;
        a.last = e;
        return;
    }
    a.attr_value = INTERP;
}

<* Accepts the closing quote of a directive/handler value at the current token, else reports and resyncs. *>
fn void Parser.close_directive(&self, uint v)
{
    if (self.fatal) return;
    if (self.tok.kind == STRING)
    {
        self.pos = self.tok.start + 1;
        self.count();
        return;
    }
    if (self.tok.kind == EOF)
    {
        self.error(UNTERMINATED_STRING, v - 1, (uint)self.len, "attribute value is missing its closing '\"'");
        self.pos = (uint)self.len;
        return;
    }
    self.error_tok("expected the closing '\"' of the attribute value");
    self.pos = self.skip_attr_tail(self.tok.start);
}

fn void Parser.directive_expr(&self, uint n, uint v)
{
    if (self.byte(v) == '"')
    {
        self.error(SYNTAX, v - 1, v + 1, "expected an expression");
        self.pos = v + 1;
        return;
    }
    uint saved = self.group_depth;
    self.group_depth = 0;
    self.code_at(v);
    uint e = self.expr();
    self.ast.append(n, e);
    self.group_depth = saved;
    self.close_directive(v);
}

fn void Parser.bind_value(&self, uint n, uint v)
{
    if (self.byte(v) == '"')
    {
        self.error(SYNTAX, v - 1, v + 1, "expected a @state slot name");
        self.pos = v + 1;
        return;
    }
    self.code_at(v);
    Span target;
    if (self.ident(&target, "expected a @state slot name")) self.ast.at(n).name2 = target;
    self.close_directive(v);
}

fn void Parser.handler(&self, uint n, uint v)
{
    if (self.byte(v) == '"')
    {
        self.error(SYNTAX, v - 1, v + 1, "expected a statement");
        self.pos = v + 1;
        return;
    }
    self.stmt_count = 0;
    self.stmt_cap_reported = false;
    self.stmt_nesting = 0;
    uint saved = self.group_depth;
    self.group_depth = 0;
    self.code_at(v);
    uint list = self.ast.add(STMTS, v, v);
    self.ast.append(n, list);
    self.stmt_list(list, false);
    self.group_depth = saved;
    if (self.fatal) return;
    self.ast.at(list).end = self.tok.start;
    self.close_directive(v);
}

// ---------------------------------------------------------------------------------------------------------------
// <style> capture (raw byte range; parsed in FW-C step 5)

fn bool Parser.at_style_open(&self, uint p)
{
    if (!self.starts_with(p, "<style")) return false;
    char c = self.byte(p + 6);
    return c == '>' || is_space(c);
}

fn void Parser.style(&self, uint parent, Term term)
{
    uint s = self.pos;
    uint q = self.skip_ws(s + 6);
    if (self.byte(q) == '>')
    {
        q++;
    }
    else
    {
        self.error(SYNTAX, s, q, "<style> takes no attributes");
        q = self.skip_to_gt(q);
    }
    uint content = q;
    uint close = content;
    bool found = false;
    while (close + 8 <= self.len)
    {
        if (self.src[close] == '<' && self.starts_with(close, "</style>"))
        {
            found = true;
            break;
        }
        close++;
    }
    self.count();
    if (term != TOP) self.error(NESTED_STYLE, s, content, "");
    if (!found) close = (uint)self.len;
    uint n = self.ast.add(STYLE, content, close);
    self.ast.append(parent, n);
    if (!found)
    {
        self.error(UNTERMINATED_STYLE, s, content, "");
        self.pos = (uint)self.len;
        return;
    }
    self.pos = close + 8;
    if (term == TOP)
    {
        uint r = self.skip_ws(self.pos);
        if (r < self.len) self.error(CONTENT_AFTER_STYLE, r, (uint)self.len, "");
        self.pos = (uint)self.len;
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Whitespace (D23): whitespace-only runs between tags dropped (kept between two interpolations); content edges trimmed.

fn bool Parser.is_blank_text(&self, uint c)
{
    Node* n = self.ast.at(c);
    if (n.kind != TEXT) return false;
    String t = self.ast.text_of(c);
    return !t.len || t == " ";
}

fn void Parser.normalize(&self, uint parent)
{
    uint c = self.ast.at(parent).first;
    self.ast.at(parent).first = 0;
    self.ast.at(parent).last = 0;
    uint prev = 0;
    while (c)
    {
        uint next = self.ast.at(c).next;
        self.ast.at(c).next = 0;
        bool keep = true;
        if (self.is_blank_text(c))
        {
            keep = prev && self.ast.at(prev).kind == INTERP && next && self.ast.at(next).kind == INTERP;
        }
        if (keep)
        {
            if (is_template_kind(self.ast.at(c).kind)) prev = c;
            self.ast.append(parent, c);
        }
        c = next;
    }
    uint first = 0;
    uint last = 0;
    for (uint k = self.ast.at(parent).first; k; k = self.ast.at(k).next)
    {
        if (!is_template_kind(self.ast.at(k).kind)) continue;
        if (!first) first = k;
        last = k;
    }
    bool emptied = false;
    if (first && self.ast.at(first).kind == TEXT)
    {
        Node* t = self.ast.at(first);
        if (t.text.len && self.ast.strings[t.text.start] == ' ')
        {
            t.text.start++;
            t.text.len--;
        }
        if (!t.text.len) emptied = true;
    }
    if (last && self.ast.at(last).kind == TEXT)
    {
        Node* t = self.ast.at(last);
        if (t.text.len && self.ast.strings[(sz)t.text.start + t.text.len - 1] == ' ') t.text.len--;
        if (!t.text.len) emptied = true;
    }
    if (!emptied) return;
    c = self.ast.at(parent).first;
    self.ast.at(parent).first = 0;
    self.ast.at(parent).last = 0;
    while (c)
    {
        uint next = self.ast.at(c).next;
        self.ast.at(c).next = 0;
        if (!(self.ast.at(c).kind == TEXT && !self.ast.at(c).text.len)) self.ast.append(parent, c);
        c = next;
    }
}
