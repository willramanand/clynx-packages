// Ptah framework compiler: `.uix` parser (FW-C1). Grammar: docs/architecture/framework-language.md §Grammar sketch.
//
// Trust boundary: sources come from possibly untrusted workspaces. Every cap from framework-language.md §Security
// review point is enforced here (constants in diag.c3; table + tests in docs/architecture/framework-compiler.md):
// file size and UTF-8 before any scan, a token budget on every consumed token, template + expression nesting before
// each recursive descent (so recursion never exceeds the cap), attributes per element, string length, handler size.
// Resource caps stop the parse (fatal); syntax errors resync at declaration / element / statement boundaries.
// No index is used unchecked: byte reads go through `byte()` or explicit `< src.len` tests.
// Designed not to trap on any input; fuzzed under --safe=yes (corpus prefixes + mutations), not proven.
module fw::compiler::lang;

enum Term : char
{
    TOP,
    ELEMENT,
    BLOCK,
}

struct Parser
{
    String src;
    uint len;               // src.len, <= MAX_FILE_BYTES (checked first)
    Ast* ast;
    Diags* diags;
    Lexer lex;
    Token tok;
    uint prev_end;          // end of the previous code token (line-end diagnostics in declaration mode)
    uint pos;               // markup cursor
    bool fatal;
    bool stop_at_nl;        // declaration mode: a newline at group depth 0 ends an expression
    uint group_depth;       // open parens / braces in code mode
    uint expr_depth;        // live expression recursion
    uint tmpl_depth;        // open elements + blocks
    uint stmt_count;
    bool stmt_cap_reported;
    uint stmt_nesting;
    uint open_count;
    Span[MAX_TEMPLATE_DEPTH] open_names;
}

<* Parses one `.uix` source into `ast` (initialized with the same source) and `diags`. Designed not to trap; fuzzed under --safe=yes. *>
fn void parse(String source, Ast* ast, Diags* diags)
{
    Parser p = { .src = source, .ast = ast, .diags = diags };
    p.lex.src = source;
    ast.add(FILE, 0, 0);
    if (source.len > MAX_FILE_BYTES)
    {
        p.fatal_error(FILE_TOO_LARGE, 0, 0, "");
        return;
    }
    ast.at(0).end = (uint)source.len;
    p.len = (uint)source.len;
    p.lex.len = p.len;
    uint bad = 0;
    if (!valid_utf8(source, &bad))
    {
        p.fatal_error(INVALID_UTF8, bad, bad + 1, "");
        return;
    }
    uint start = 0;
    if (source.len >= 3 && source[0] == 0xEF && source[1] == 0xBB && source[2] == 0xBF) start = 3;
    p.file(start);
    ast.fix_extents(0, 0);
}

fn bool valid_utf8(String s, uint* bad)
{
    sz i = 0;
    while (i < s.len)
    {
        char c = s[i];
        if (c < 0x80)
        {
            i++;
            continue;
        }
        sz need;
        uint cp;
        uint min;
        if (c >= 0xC2 && c <= 0xDF) { need = 1; cp = c & 0x1F; min = 0x80; }
        else if (c >= 0xE0 && c <= 0xEF) { need = 2; cp = c & 0x0F; min = 0x800; }
        else if (c >= 0xF0 && c <= 0xF4) { need = 3; cp = c & 0x07; min = 0x10000; }
        else { *bad = (uint)i; return false; }
        if (i + need >= s.len) { *bad = (uint)i; return false; }
        for (sz k = 1; k <= need; k++)
        {
            char d = s[i + k];
            if ((d & 0xC0) != 0x80) { *bad = (uint)i; return false; }
            cp = (cp << 6) | (d & 0x3F);
        }
        if (cp < min || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) { *bad = (uint)i; return false; }
        i += need + 1;
    }
    return true;
}

// ---------------------------------------------------------------------------------------------------------------
// Diagnostics + budget

fn void Parser.stop(&self)
{
    self.fatal = true;
    uint end = (uint)self.len;
    self.pos = end;
    self.lex.pos = end;
    self.tok = { .kind = EOF, .nl_before = true, .start = end, .end = end };
}

<* Ranges are clamped to the source so a diagnostic at end of input never points past it. *>
fn void Parser.clamp(&self, uint* start, uint* end) @inline
{
    if (*end > self.len) *end = self.len;
    if (*start > *end) *start = *end;
}

fn void Parser.error(&self, DiagCode code, uint start, uint end, String note)
{
    if (self.fatal) return;
    self.clamp(&start, &end);
    if (!self.diags.add(code, start, end, note)) self.stop();
}

fn void Parser.warn(&self, DiagCode code, uint start, uint end, String note)
{
    if (self.fatal) return;
    self.clamp(&start, &end);
    if (!self.diags.add_warning(code, start, end, note)) self.stop();
}

fn void Parser.error_related(&self, DiagCode code, uint start, uint end, String note, uint rs, uint re)
{
    if (self.fatal) return;
    self.clamp(&start, &end);
    self.clamp(&rs, &re);
    if (!self.diags.add(code, start, end, note))
    {
        self.stop();
        return;
    }
    Diag* d = self.diags.items.get_ref(self.diags.items.len() - 1);
    d.has_related = true;
    d.related_start = rs;
    d.related_end = re;
}

fn void Parser.fatal_error(&self, DiagCode code, uint start, uint end, String note)
{
    self.error(code, start, end, note);
    self.stop();
}

<* One token consumed. Over MAX_TOKENS the parse stops with UI1902. *>
fn void Parser.count(&self)
{
    if (self.fatal) return;
    self.ast.token_count++;
    if (self.ast.token_count > MAX_TOKENS) self.fatal_error(TOO_MANY_TOKENS, self.pos, self.pos, "");
}

fn char Parser.byte(&self, uint p) @inline => p < self.len ? self.src[p] : 0;

fn String Parser.slice(&self, uint start, uint end) @inline => self.src[start:end - start];

fn void Parser.check_name(&self, uint start, uint end)
{
    if (end - start > MAX_NAME_BYTES) self.error(NAME_TOO_LONG, start, end, "");
}

fn bool is_reserved(String w)
{
    switch (w)
    {
        case "true":
        case "false":
        case "none":
        case "if":
        case "else":
        case "foreach":
        case "in":
        case "key":
        case "emit":
        case "event":
            return true;
        default:
            return false;
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Code mode (declarations, expressions, handlers)

fn void Parser.code_at(&self, uint pos)
{
    if (self.fatal) return;
    self.lex.pos = pos;
    self.prev_end = pos;
    self.tok = self.lex.next();
}

fn void Parser.advance(&self)
{
    if (self.fatal) return;
    self.count();
    if (self.fatal) return;
    self.prev_end = self.tok.end;
    self.tok = self.lex.next();
}

fn String Parser.tok_text(&self) => self.slice(self.tok.start, self.tok.end);

<* Current token is the identifier `word` (in declaration mode: on the same line). *>
fn bool Parser.tok_is(&self, String word) => self.tok.kind == IDENT && !self.nl_stop() && self.tok_text() == word;

fn bool Parser.accept(&self, Tok kind)
{
    if (self.tok.kind != kind || self.nl_stop()) return false;
    self.advance();
    return true;
}

<* Reports the current token as unexpected. In declaration mode a token on the next line means the line ended:
   the diagnostic points at the end of the previous token instead. *>
fn void Parser.error_tok(&self, String note)
{
    if (self.nl_stop())
    {
        self.error(SYNTAX, self.prev_end, self.prev_end, note.len ? note : "unexpected end of line");
        return;
    }
    if (self.tok.kind == ERROR && self.tok.has_err)
    {
        self.error(self.tok.err, self.tok.start, self.tok.end, "");
        return;
    }
    self.error(SYNTAX, self.tok.start, self.tok.end, note);
}

fn bool Parser.expect(&self, Tok kind, String note)
{
    if (self.accept(kind)) return true;
    self.error_tok(note);
    return false;
}

<* Consumes an identifier into `out`; reports reserved words and long names. *>
fn bool Parser.ident(&self, Span* out, String note)
{
    if (self.tok.kind != IDENT || self.nl_stop())
    {
        self.error_tok(note);
        return false;
    }
    String w = self.tok_text();
    if (is_reserved(w))
    {
        self.error(RESERVED_WORD, self.tok.start, self.tok.end, "");
        self.advance();
        return false;
    }
    self.check_name(self.tok.start, self.tok.end);
    *out = { self.tok.start, self.tok.end - self.tok.start };
    self.advance();
    return true;
}

fn bool Parser.nl_stop(&self) @inline => self.stop_at_nl && self.group_depth == 0 && self.tok.nl_before;

// ---------------------------------------------------------------------------------------------------------------
// Expressions. Depth: every recursive entry passes `enter()` (cap MAX_EXPR_DEPTH, fatal UI1904) and every built node
// checks its tree height (same cap), so later recursive passes over the AST are bounded too.

fn bool Parser.enter(&self)
{
    if (self.fatal) return false;
    if (self.expr_depth >= MAX_EXPR_DEPTH)
    {
        self.fatal_error(EXPR_TOO_DEEP, self.tok.start, self.tok.end, "");
        return false;
    }
    self.expr_depth++;
    return true;
}

fn uint Parser.error_node(&self)
{
    uint at = self.nl_stop() ? self.prev_end : self.tok.start;
    uint n = self.ast.add(ERROR, at, at);
    self.ast.at(n).height = 1;
    return n;
}

fn uint Parser.leaf(&self, NodeKind kind, uint start, uint end)
{
    uint n = self.ast.add(kind, start, end);
    Node* node = self.ast.at(n);
    node.height = 1;
    node.name = { start, end - start };
    return n;
}

<* Sets the height of `n` from its children; over the cap = fatal UI1904. *>
fn void Parser.finish(&self, uint n)
{
    uint h = 0;
    for (uint c = self.ast.at(n).first; c; c = self.ast.at(c).next)
    {
        uint ch = self.ast.at(c).height;
        if (ch > h) h = ch;
    }
    h++;
    Node* node = self.ast.at(n);
    if (h > MAX_EXPR_DEPTH)
    {
        node.height = (ushort)MAX_EXPR_DEPTH;
        self.fatal_error(EXPR_TOO_DEEP, node.start, node.end, "");
        return;
    }
    node.height = (ushort)h;
}

fn uint Parser.expr(&self)
{
    if (!self.enter()) return self.error_node();
    defer self.expr_depth--;
    uint cond = self.binary(1);
    if (self.fatal || self.tok.kind != QUESTION || self.nl_stop()) return cond;
    self.advance();
    uint a = self.expr();
    self.expect(COLON, "expected ':' in conditional expression");
    uint b = self.expr();
    uint start = self.ast.at(cond).start;
    uint end = self.ast.at(b).end;
    uint n = self.ast.add(TERNARY, start, end);
    self.ast.append(n, cond);
    self.ast.append(n, a);
    self.ast.append(n, b);
    self.finish(n);
    return n;
}

fn int binary_prec(Tok kind, Op* op)
{
    switch (kind)
    {
        case QQ: *op = COALESCE; return 1;
        case OROR: *op = OR; return 2;
        case ANDAND: *op = AND; return 3;
        case EQ: *op = EQ; return 4;
        case NE: *op = NE; return 4;
        case LT: *op = LT; return 5;
        case LE: *op = LE; return 5;
        case GT: *op = GT; return 5;
        case GE: *op = GE; return 5;
        case PLUS: *op = ADD; return 6;
        case MINUS: *op = SUB; return 6;
        case STAR: *op = MUL; return 7;
        case SLASH: *op = DIV; return 7;
        case PERCENT: *op = MOD; return 7;
        default: return -1;
    }
}

fn uint Parser.binary(&self, int min)
{
    uint lhs = self.unary();
    while (!self.fatal && !self.nl_stop())
    {
        Op op;
        int prec = binary_prec(self.tok.kind, &op);
        if (prec < min) break;
        self.advance();
        if (!self.enter()) return self.error_node();
        // `??` is right-associative; everything else is left-associative.
        uint rhs = self.binary(op == COALESCE ? prec : prec + 1);
        self.expr_depth--;
        uint start = self.ast.at(lhs).start;
        uint end = self.ast.at(rhs).end;
        uint n = self.ast.add(BINARY, start, end);
        self.ast.at(n).op = op;
        self.ast.append(n, lhs);
        self.ast.append(n, rhs);
        self.finish(n);
        lhs = n;
    }
    return lhs;
}

fn uint Parser.unary(&self)
{
    if ((self.tok.kind != BANG && self.tok.kind != MINUS) || self.nl_stop()) return self.postfix();
    uint start = self.tok.start;
    Op op = self.tok.kind == BANG ? NOT : NEG;
    self.advance();
    if (!self.enter()) return self.error_node();
    uint x = self.unary();
    self.expr_depth--;
    uint n = self.ast.add(UNARY, start, self.ast.at(x).end);
    self.ast.at(n).op = op;
    self.ast.append(n, x);
    self.finish(n);
    return n;
}

fn uint Parser.postfix(&self)
{
    uint x = self.primary();
    while (!self.fatal && !self.nl_stop() && (self.tok.kind == DOT || self.tok.kind == QDOT))
    {
        NodeKind kind = self.tok.kind == DOT ? MEMBER : OPT_MEMBER;
        self.advance();
        if (self.tok.kind != IDENT || self.nl_stop())
        {
            self.error_tok("expected field name");
            break;
        }
        self.check_name(self.tok.start, self.tok.end);
        uint n = self.ast.add(kind, self.ast.at(x).start, self.tok.end);
        self.ast.at(n).name = { self.tok.start, self.tok.end - self.tok.start };
        self.advance();
        self.ast.append(n, x);
        self.finish(n);
        x = n;
    }
    return x;
}

fn uint Parser.primary(&self)
{
    uint start = self.tok.start;
    uint end = self.tok.end;
    if (self.nl_stop())
    {
        self.error_tok("expected expression");
        return self.error_node();
    }
    switch (self.tok.kind)
    {
        case INT:
            uint n = self.leaf(LIT_INT, start, end);
            long value;
            if (!parse_int(self.slice(start, end), &value))
            {
                self.error(INVALID_NUMBER, start, end, "integer literal out of i64 range");
                value = 0;
            }
            self.ast.at(n).ival = value;
            self.advance();
            return n;
        case FLOAT:
            uint n = self.leaf(LIT_FLOAT, start, end);
            self.advance();
            return n;
        case STRING:
            uint n = self.leaf(LIT_STRING, start, end);
            self.ast.at(n).name = {};
            Span text = self.decode_string(self.tok);
            self.ast.at(n).text = text;
            self.advance();
            return n;
        case IDENT:
            String w = self.tok_text();
            if (w == "true" || w == "false")
            {
                uint n = self.leaf(LIT_BOOL, start, end);
                self.ast.at(n).ival = w == "true" ? 1 : 0;
                self.advance();
                return n;
            }
            if (w == "none")
            {
                uint n = self.leaf(LIT_NONE, start, end);
                self.advance();
                return n;
            }
            if (w == "event")
            {
                uint n = self.leaf(EVENT_REF, start, end);
                self.advance();
                return n;
            }
            if (is_reserved(w))
            {
                self.error(RESERVED_WORD, start, end, "");
                uint n = self.error_node();
                self.advance();
                return n;
            }
            self.check_name(start, end);
            self.advance();
            if (self.tok.kind != LPAREN || self.nl_stop()) return self.leaf(IDENT, start, end);
            return self.call(start, end);
        case LPAREN:
            self.advance();
            self.group_depth++;
            uint inner = self.expr();
            self.group_depth--;
            uint close = self.tok.end;
            if (!self.expect(RPAREN, "expected ')'")) close = self.ast.at(inner).end;
            uint n = self.ast.add(PAREN, start, close);
            self.ast.append(n, inner);
            self.finish(n);
            return n;
        case ERROR:
            self.error_tok("");
            uint n = self.error_node();
            self.advance();
            return n;
        default:
            self.error_tok("expected expression");
            return self.error_node();
    }
}

fn uint Parser.call(&self, uint name_start, uint name_end)
{
    uint n = self.ast.add(CALL, name_start, name_end);
    self.ast.at(n).name = { name_start, name_end - name_start };
    self.advance();   // '('
    self.group_depth++;
    if (self.tok.kind != RPAREN)
    {
        while (!self.fatal)
        {
            uint arg = self.expr();
            self.ast.append(n, arg);
            if (!self.accept(COMMA)) break;
        }
    }
    self.group_depth--;
    uint end = self.tok.end;
    if (!self.expect(RPAREN, "expected ')' after arguments")) end = self.tok.start;
    self.ast.at(n).end = end;
    self.finish(n);
    return n;
}

fn bool parse_int(String s, long* out)
{
    ulong v = 0;
    uint base = 10;
    sz i = 0;
    if (s.len > 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X'))
    {
        base = 16;
        i = 2;
    }
    for (; i < s.len; i++)
    {
        char c = s[i];
        if (c == '_') continue;
        uint d;
        switch
        {
            case c >= '0' && c <= '9': d = c - '0';
            case c >= 'a' && c <= 'f': d = c - 'a' + 10;
            case c >= 'A' && c <= 'F': d = c - 'A' + 10;
            default: return false;
        }
        if (d >= base) return false;
        if (v > ((ulong)long::max - (ulong)d) / base) return false;
        v = v * base + d;
    }
    *out = (long)v;
    return true;
}

// ---------------------------------------------------------------------------------------------------------------
// Decoded text arena

fn void Parser.push_utf8(&self, uint cp)
{
    if (cp < 0x80)
    {
        self.ast.strings.push((char)cp);
    }
    else if (cp < 0x800)
    {
        self.ast.strings.push((char)(0xC0 | (cp >> 6)));
        self.ast.strings.push((char)(0x80 | (cp & 0x3F)));
    }
    else if (cp < 0x10000)
    {
        self.ast.strings.push((char)(0xE0 | (cp >> 12)));
        self.ast.strings.push((char)(0x80 | ((cp >> 6) & 0x3F)));
        self.ast.strings.push((char)(0x80 | (cp & 0x3F)));
    }
    else
    {
        self.ast.strings.push((char)(0xF0 | (cp >> 18)));
        self.ast.strings.push((char)(0x80 | ((cp >> 12) & 0x3F)));
        self.ast.strings.push((char)(0x80 | ((cp >> 6) & 0x3F)));
        self.ast.strings.push((char)(0x80 | (cp & 0x3F)));
    }
}

fn bool valid_scalar(uint cp) @inline => cp > 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF);

<* Closes a decoded run started at `mark`; over MAX_STRING_BYTES the run is dropped with UI1906. *>
fn Span Parser.close_text(&self, uint mark, uint start, uint end)
{
    uint len = (uint)self.ast.strings.len() - mark;
    if (len > MAX_STRING_BYTES)
    {
        self.error(STRING_TOO_LONG, start, end, "");
        while (self.ast.strings.len() > mark) self.ast.strings.remove_last()!!;
        return { mark, 0 };
    }
    return { mark, len };
}

<* Decodes a string token (quotes included in the range). Escapes: \n \t \" \\ \u{H..}. *>
fn Span Parser.decode_string(&self, Token t)
{
    if (t.has_err) self.error(t.err, t.start, t.end, "");
    uint mark = (uint)self.ast.strings.len();
    uint p = t.start + 1;
    uint stop = t.end;
    if (!t.has_err && stop > p) stop--;   // closing quote
    while (p < stop)
    {
        char c = self.src[p];
        if (c != '\\')
        {
            self.ast.strings.push(c);
            p++;
            continue;
        }
        char e = self.byte(p + 1);
        switch (e)
        {
            case 'n': self.ast.strings.push('\n'); p += 2;
            case 't': self.ast.strings.push('\t'); p += 2;
            case '"': self.ast.strings.push('"'); p += 2;
            case '\\': self.ast.strings.push('\\'); p += 2;
            case 'u':
                uint q = p + 2;
                uint cp = 0;
                uint digits = 0;
                bool ok = self.byte(q) == '{';
                if (ok)
                {
                    q++;
                    while (q < stop && is_hex(self.src[q]) && digits < 7)
                    {
                        char h = self.src[q];
                        cp = cp * 16 + (is_digit(h) ? h - '0' : (h | 0x20) - 'a' + 10);
                        digits++;
                        q++;
                    }
                    ok = digits >= 1 && digits <= 6 && self.byte(q) == '}' && q < stop && valid_scalar(cp);
                }
                if (!ok)
                {
                    self.error(INVALID_ESCAPE, p, q < stop ? q + 1 : stop, "expected \\u{1-6 hex digits} naming a Unicode scalar");
                    p = q < stop ? q + 1 : stop;
                    continue;
                }
                self.push_utf8(cp);
                p = q + 1;
            default:
                uint end = p + 2 <= stop ? p + 2 : stop;
                self.error(INVALID_ESCAPE, p, end, "");
                p = end;
        }
    }
    return self.close_text(mark, t.start, t.end);
}

<* At `&`: decodes `&lt; &gt; &amp; &quot; &#N; &#xH;` into the arena; returns the position after it.
   `&` not followed by a `;`-terminated name within 12 bytes stays a literal `&`. *>
fn uint Parser.entity(&self, uint p)
{
    uint q = p + 1;
    uint limit = p + 12;
    while (q < self.len && q < limit && (is_ident_char(self.src[q]) || self.src[q] == '#')) q++;
    if (q == p + 1 || self.byte(q) != ';')
    {
        self.ast.strings.push('&');
        return p + 1;
    }
    String name = self.slice(p + 1, q);
    uint end = q + 1;
    switch (name)
    {
        case "lt": self.ast.strings.push('<'); return end;
        case "gt": self.ast.strings.push('>'); return end;
        case "amp": self.ast.strings.push('&'); return end;
        case "quot": self.ast.strings.push('"'); return end;
    }
    if (name.len >= 2 && name[0] == '#')
    {
        bool hex = name[1] == 'x' || name[1] == 'X';
        uint i = hex ? 2 : 1;
        uint cp = 0;
        uint digits = 0;
        bool ok = i < name.len;
        for (; ok && i < name.len; i++)
        {
            char c = name[i];
            if (hex ? !is_hex(c) : !is_digit(c)) { ok = false; break; }
            if (++digits > 7) { ok = false; break; }
            cp = cp * (hex ? 16 : 10) + (is_digit(c) ? c - '0' : (c | 0x20) - 'a' + 10);
        }
        if (ok && valid_scalar(cp))
        {
            self.push_utf8(cp);
            return end;
        }
    }
    self.error(INVALID_ENTITY, p, end, "allowed: &lt; &gt; &amp; &quot; &#N; &#xH;");
    return end;
}

// ---------------------------------------------------------------------------------------------------------------
// File + declarations

fn bool is_decl_keyword(String w)
{
    switch (w)
    {
        case "@component":
        case "@import":
        case "@record":
        case "@prop":
        case "@state":
        case "@derived":
        case "@event":
        case "@slot":
            return true;
        default:
            return false;
    }
}

fn void Parser.file(&self, uint start)
{
    self.stop_at_nl = true;
    self.code_at(start);
    self.pragma();
    while (!self.fatal)
    {
        if (self.tok.kind == ERROR && self.tok.has_err && self.tok.err == UNTERMINATED_COMMENT)
        {
            self.error(UNTERMINATED_COMMENT, self.tok.start, self.tok.end, "");
            self.stop();
            break;
        }
        if (self.tok.kind != AT_IDENT || !is_decl_keyword(self.tok_text())) break;
        if (self.decl())
        {
            self.decl_end();
        }
        else
        {
            self.resync_line();
        }
    }
    self.stop_at_nl = false;
    if (self.fatal) return;
    self.pos = self.tok.start;
    self.template(0, TOP);
    self.normalize(0);
}

fn void Parser.pragma(&self)
{
    if (self.tok.kind != AT_IDENT || self.tok_text() != "@ui")
    {
        self.error(MISSING_PRAGMA, self.tok.start, self.tok.start, "first line must be '@ui 1'");
        return;
    }
    uint start = self.tok.start;
    self.advance();
    long major = 0;
    long minor = 0;
    bool ok = (self.tok.kind == INT || self.tok.kind == FLOAT) && !self.tok.nl_before;
    if (ok) ok = parse_version(self.tok_text(), &major, &minor);
    if (!ok)
    {
        self.error(MISSING_PRAGMA, start, self.tok.start > start ? self.tok.start : start, "expected '@ui MAJOR[.MINOR]'");
        self.resync_line();
        return;
    }
    uint n = self.ast.add(PRAGMA, start, self.tok.end);
    self.ast.at(n).ival = major;
    self.ast.at(n).ival2 = minor;
    self.ast.append(0, n);
    if (major != 1) self.error(UNSUPPORTED_VERSION, self.tok.start, self.tok.end, "this compiler supports @ui 1");
    self.advance();
    self.decl_end();
}

fn bool parse_version(String s, long* major, long* minor)
{
    long* cur = major;
    uint digits = 0;
    foreach (c : s)
    {
        if (c == '.' && cur == major && digits)
        {
            cur = minor;
            digits = 0;
            continue;
        }
        if (!is_digit(c) || ++digits > 4) return false;
        *cur = *cur * 10 + (long)(c - (char)'0');
    }
    return digits > 0;
}

fn void Parser.decl_end(&self)
{
    if (self.fatal || self.tok.kind == EOF || self.tok.nl_before) return;
    self.error(DECL_END, self.tok.start, self.tok.end, "");
    self.resync_line();
}

<* Declaration-level resync: skip tokens to the next line. *>
fn void Parser.resync_line(&self)
{
    if (self.tok.nl_before) return;   // already at the next line (the declaration keyword is always consumed first)
    while (!self.fatal && self.tok.kind != EOF)
    {
        self.advance();
        if (self.tok.nl_before) return;
    }
}

fn uint Parser.decl_node(&self, NodeKind kind, uint start)
{
    uint n = self.ast.add(kind, start, start);
    self.ast.append(0, n);
    return n;
}

fn void Parser.close_decl(&self, uint n, uint end) => self.ast.at(n).end = end;

fn bool Parser.qname(&self, Span* out)
{
    uint start = self.tok.start;
    Span part;
    if (!self.ident(&part, "expected a qualified name")) return false;
    while (self.tok.kind == DOT && !self.nl_stop())
    {
        self.advance();
        if (!self.ident(&part, "expected a name after '.'")) return false;
    }
    uint end = part.start + part.len;
    self.check_name(start, end);
    *out = { start, end - start };
    return true;
}

fn bool Parser.decl(&self)
{
    String word = self.tok_text();
    uint start = self.tok.start;
    self.advance();
    switch (word)
    {
        case "@component":
            uint n = self.decl_node(COMPONENT, start);
            Span name;
            if (!self.qname(&name)) return false;
            self.ast.at(n).name = name;
            self.close_decl(n, name.start + name.len);
            return true;
        case "@import":
            return self.import_decl(start);
        case "@record":
            return self.record_decl(start);
        case "@prop":
        case "@state":
            uint n = self.decl_node(word == "@prop" ? PROP : STATE, start);
            if (!self.type(n)) return false;
            Span name;
            if (!self.ident(&name, "expected a slot name")) return false;
            self.ast.at(n).name = name;
            uint end = name.start + name.len;
            if (self.tok.kind == ASSIGN && !self.nl_stop())
            {
                self.advance();
                uint init = self.expr();
                self.ast.append(n, init);
                end = self.ast.at(init).end;
            }
            if (self.tok_is("bind") && !self.nl_stop())
            {
                self.advance();
                if (!self.expect(LPAREN, "expected '(' after bind")) return false;
                if (self.tok_is("queue"))
                {
                    self.ast.at(n).bind = QUEUE;
                }
                else if (self.tok_is("reject"))
                {
                    self.ast.at(n).bind = REJECT;
                }
                else
                {
                    self.error_tok("expected 'queue' or 'reject'");
                    return false;
                }
                self.advance();
                end = self.tok.end;
                if (!self.expect(RPAREN, "expected ')'")) return false;
            }
            self.close_decl(n, end);
            return true;
        case "@derived":
            uint n = self.decl_node(DERIVED, start);
            if (!self.type(n)) return false;
            Span name;
            if (!self.ident(&name, "expected a slot name")) return false;
            self.ast.at(n).name = name;
            if (!self.expect(ASSIGN, "expected '=' (derived values need an expression)")) return false;
            uint value = self.expr();
            self.ast.append(n, value);
            self.close_decl(n, self.ast.at(value).end);
            return true;
        case "@event":
            uint n = self.decl_node(EVENT_DECL, start);
            Span name;
            if (!self.ident(&name, "expected an event name")) return false;
            self.ast.at(n).name = name;
            if (!self.expect(LPAREN, "expected '('")) return false;
            self.group_depth++;
            defer self.group_depth--;
            if (self.tok.kind != RPAREN)
            {
                while (!self.fatal)
                {
                    uint param = self.ast.add(PARAM, self.tok.start, self.tok.start);
                    self.ast.append(n, param);
                    if (!self.type(param)) return false;
                    Span pname;
                    if (!self.ident(&pname, "expected a parameter name")) return false;
                    self.ast.at(param).name = pname;
                    self.ast.at(param).end = pname.start + pname.len;
                    if (!self.accept(COMMA)) break;
                }
            }
            uint end = self.tok.end;
            if (!self.expect(RPAREN, "expected ')'")) return false;
            self.close_decl(n, end);
            return true;
        case "@slot":
            uint n = self.decl_node(SLOT_DECL, start);
            if (self.tok_is("default"))
            {
                self.ast.at(n).flags |= F_DEFAULT;
                self.close_decl(n, self.tok.end);
                self.advance();
                return true;
            }
            Span name;
            if (!self.ident(&name, "expected 'default' or a slot name")) return false;
            self.ast.at(n).name = name;
            self.close_decl(n, name.start + name.len);
            return true;
        default:
            return false;
    }
}

fn bool Parser.import_decl(&self, uint start)
{
    if (self.tok_is("plugin") && !self.nl_stop())
    {
        uint n = self.decl_node(IMPORT_PLUGIN, start);
        self.advance();
        Span name;
        if (!self.qname(&name)) return false;
        self.ast.at(n).name = name;
        uint end = name.start + name.len;
        if (self.tok.kind != EOF && !self.tok.nl_before)
        {
            // HEX64 may start with a digit, so it is scanned as one raw word.
            uint p = self.tok.start;
            uint q = p;
            while (q < self.len && is_ident_char(self.src[q])) q++;
            bool ok = q - p == 64;
            for (uint i = p; ok && i < q; i++) ok = is_hex(self.src[i]);
            if (!ok)
            {
                self.error(SYNTAX, p, q > p ? q : p + 1, "expected a 64-hex-digit plugin hash");
                return false;
            }
            self.ast.at(n).name2 = { p, q - p };
            end = q;
            self.count();
            self.code_at(q);
        }
        self.close_decl(n, end);
        return true;
    }
    uint n = self.decl_node(IMPORT, start);
    if (self.tok.kind != STRING)
    {
        self.error_tok("expected an import path string");
        return false;
    }
    self.ast.at(n).text = self.decode_string(self.tok);
    uint end = self.tok.end;
    self.advance();
    if (self.tok_is("as") && !self.nl_stop())
    {
        self.advance();
        Span as_name;
        if (!self.ident(&as_name, "expected an as_name name")) return false;
        self.ast.at(n).name2 = as_name;
        end = as_name.start + as_name.len;
    }
    self.close_decl(n, end);
    return true;
}

fn bool Parser.record_decl(&self, uint start)
{
    uint n = self.decl_node(RECORD, start);
    Span name;
    if (!self.ident(&name, "expected a record name")) return false;
    self.ast.at(n).name = name;
    if (!self.expect(LBRACE, "expected '{'")) return false;
    self.group_depth++;
    while (!self.fatal && self.tok.kind != RBRACE && self.tok.kind != EOF)
    {
        uint field = self.ast.add(FIELD, self.tok.start, self.tok.start);
        self.ast.append(n, field);
        Span fname;
        bool ok = self.ident(&fname, "expected a field name");
        if (ok)
        {
            self.ast.at(field).name = fname;
            ok = self.expect(COLON, "expected ':'") && self.type(field);
        }
        if (ok)
        {
            self.ast.at(field).end = self.ast.at(self.ast.at(field).last).end;
            if (self.accept(SEMI)) continue;
            if (self.tok.kind == RBRACE) break;
            self.error_tok("expected ';' or '}'");
        }
        // Field-level resync: next ';' or '}' (a new declaration line also ends the record).
        while (!self.fatal && self.tok.kind != SEMI && self.tok.kind != RBRACE && self.tok.kind != EOF)
        {
            if (self.tok.kind == AT_IDENT && self.tok.nl_before) break;
            self.advance();
        }
        if (self.tok.kind == AT_IDENT || self.tok.kind == EOF) break;
        if (self.tok.kind == SEMI) self.advance();
    }
    self.group_depth--;
    uint end = self.tok.end;
    if (!self.expect(RBRACE, "expected '}' to close the record")) return self.tok.kind == AT_IDENT;
    self.close_decl(n, end);
    return true;
}

<* Parses a type and appends a TYPE node to `parent`. *>
fn bool Parser.type(&self, uint parent)
{
    if (self.tok.kind != IDENT || self.nl_stop())
    {
        self.error_tok("expected a type");
        return false;
    }
    uint start = self.tok.start;
    uint n = self.ast.add(TYPE, start, self.tok.end);
    self.ast.append(parent, n);
    String w = self.tok_text();
    switch (w)
    {
        case "bool": self.ast.at(n).type_kind = BOOL;
        case "i64": self.ast.at(n).type_kind = I64;
        case "f64": self.ast.at(n).type_kind = F64;
        case "string": self.ast.at(n).type_kind = STRING;
        case "handle": self.ast.at(n).type_kind = HANDLE;
        case "list": self.ast.at(n).type_kind = LIST;
        case "model": self.ast.at(n).type_kind = MODEL;
        default:
            if (is_reserved(w))
            {
                self.error(RESERVED_WORD, self.tok.start, self.tok.end, "");
                return false;
            }
            self.check_name(self.tok.start, self.tok.end);
            self.ast.at(n).type_kind = NAMED;
            self.ast.at(n).name = { self.tok.start, self.tok.end - self.tok.start };
    }
    self.advance();
    TypeKind kind = self.ast.at(n).type_kind;
    if (kind == HANDLE || kind == LIST || kind == MODEL)
    {
        if (!self.expect(LT, "expected '<'")) return false;
        Span arg;
        if (!self.ident(&arg, "expected a type argument")) return false;
        self.ast.at(n).name2 = arg;
        self.ast.at(n).end = self.tok.end;
        if (!self.expect(GT, "expected '>'")) return false;
    }
    if (self.tok.kind == QUESTION && !self.nl_stop())
    {
        self.ast.at(n).flags |= F_OPTIONAL;
        self.ast.at(n).end = self.tok.end;
        self.advance();
    }
    return true;
}

// ---------------------------------------------------------------------------------------------------------------
// Handlers (`on:` attribute values). Caps: 32 statements, nesting 4 (framework-language.md §Grammar, Handlers).

fn bool Parser.stmt_end(&self, bool in_block) @inline
{
    Tok k = self.tok.kind;
    return k == EOF || k == STRING || (in_block && k == RBRACE);
}

fn void Parser.stmt_recover(&self)
{
    while (!self.fatal)
    {
        Tok k = self.tok.kind;
        if (k == SEMI || k == RBRACE || k == STRING || k == EOF) return;
        self.advance();
    }
}

fn void Parser.stmt_list(&self, uint list, bool in_block)
{
    while (!self.fatal)
    {
        if (self.stmt_end(in_block)) return;
        if (!self.stmt(list)) self.stmt_recover();
        if (self.accept(SEMI)) continue;
        if (self.stmt_end(in_block)) return;
        self.error_tok("expected ';' between statements");
        if (self.tok.kind == RBRACE)
        {
            self.advance();
        }
        else
        {
            self.stmt_recover();
        }
    }
}

fn bool Parser.stmt(&self, uint list)
{
    self.stmt_count++;
    if (self.stmt_count > MAX_HANDLER_STMTS && !self.stmt_cap_reported)
    {
        self.stmt_cap_reported = true;
        self.error(TOO_MANY_STMTS, self.tok.start, self.tok.end, "");
    }
    uint start = self.tok.start;
    if (self.tok.kind != IDENT)
    {
        self.error_tok("expected a statement");
        if (self.tok.kind == RBRACE) self.advance();
        return false;
    }
    if (self.tok_is("if"))
    {
        uint n = self.ast.add(STMT_IF, start, start);
        self.ast.append(list, n);
        self.advance();
        if (!self.expect(LPAREN, "expected '(' after if")) return false;
        self.group_depth++;
        uint cond = self.expr();
        self.group_depth--;
        self.ast.append(n, cond);
        if (!self.expect(RPAREN, "expected ')'")) return false;
        if (!self.stmt_block(n)) return false;
        if (self.tok_is("else"))
        {
            self.advance();
            if (!self.stmt_block(n)) return false;
        }
        self.ast.at(n).end = self.ast.at(self.ast.at(n).last).end;
        return true;
    }
    if (self.tok_is("emit"))
    {
        uint n = self.ast.add(EMIT, start, start);
        self.ast.append(list, n);
        self.advance();
        Span name;
        if (!self.ident(&name, "expected an event name after emit")) return false;
        self.ast.at(n).name = name;
        if (!self.expect(LPAREN, "expected '(' after the event name")) return false;
        self.group_depth++;
        if (self.tok.kind != RPAREN)
        {
            while (!self.fatal)
            {
                self.ast.append(n, self.expr());
                if (!self.accept(COMMA)) break;
            }
        }
        self.group_depth--;
        self.ast.at(n).end = self.tok.end;
        return self.expect(RPAREN, "expected ')' after arguments");
    }
    Span name;
    if (!self.ident(&name, "expected a statement")) return false;
    if (self.tok.kind == ASSIGN)
    {
        uint n = self.ast.add(ASSIGN, start, start);
        self.ast.at(n).name = name;
        self.ast.append(list, n);
        self.advance();
        uint value = self.expr();
        self.ast.append(n, value);
        self.ast.at(n).end = self.ast.at(value).end;
        return true;
    }
    uint n = self.ast.add(EMIT, start, name.start + name.len);
    self.ast.at(n).name = name;
    self.ast.at(n).flags |= F_BARE;
    self.ast.append(list, n);
    return true;
}

fn bool Parser.stmt_block(&self, uint parent)
{
    uint open = self.tok.start;
    if (!self.expect(LBRACE, "expected '{'")) return false;
    if (self.stmt_nesting >= MAX_HANDLER_NESTING)
    {
        self.error(STMT_TOO_DEEP, open, open + 1, "");
        // Skip the balanced block without recursing.
        uint depth = 1;
        while (!self.fatal && depth)
        {
            Tok k = self.tok.kind;
            if (k == EOF || k == STRING) return false;
            if (k == LBRACE) depth++;
            if (k == RBRACE) depth--;
            self.advance();
        }
        return true;
    }
    uint block = self.ast.add(STMTS, open, open);
    self.ast.append(parent, block);
    self.stmt_nesting++;
    uint saved = self.group_depth;
    self.group_depth++;
    self.stmt_list(block, true);
    self.group_depth = saved;
    self.stmt_nesting--;
    self.ast.at(block).end = self.tok.kind == RBRACE ? self.tok.end : self.prev_end;
    return self.expect(RBRACE, "expected '}'");
}
