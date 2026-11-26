// Ptah framework compiler: code-mode lexer for `.uix` declarations, expressions and handlers (FW-C1).
// Markup (template text, tags, attribute strings) is scanned byte-wise by the parser, which positions this lexer at
// each code region. The lexer never reports diagnostics: a malformed token carries its code in `err` and the parser
// reports it only when it consumes the token (U2 re-reads a lookahead string as a closing quote, so lexing must stay
// side-effect free). Every index is checked against `src.len`.
module fw::compiler::lang;

enum Tok : char (String label)
{
    EOF       { "end of input" },
    ERROR     { "invalid token" },
    IDENT     { "identifier" },
    AT_IDENT  { "'@' keyword" },
    AT        { "'@'" },
    INT       { "integer" },
    FLOAT     { "number" },
    STRING    { "string" },
    LPAREN    { "'('" },
    RPAREN    { "')'" },
    LBRACE    { "'{'" },
    RBRACE    { "'}'" },
    LT        { "'<'" },
    GT        { "'>'" },
    LE        { "'<='" },
    GE        { "'>='" },
    EQ        { "'=='" },
    NE        { "'!='" },
    ASSIGN    { "'='" },
    BANG      { "'!'" },
    ANDAND    { "'&&'" },
    OROR      { "'||'" },
    QUESTION  { "'?'" },
    QQ        { "'??'" },
    QDOT      { "'?.'" },
    DOT       { "'.'" },
    COMMA     { "','" },
    SEMI      { "';'" },
    COLON     { "':'" },
    PLUS      { "'+'" },
    MINUS     { "'-'" },
    STAR      { "'*'" },
    SLASH     { "'/'" },
    PERCENT   { "'%'" },
}

struct Token
{
    Tok kind;
    bool nl_before;     // a newline occurred in the trivia before this token
    bool has_err;
    DiagCode err;
    uint start;
    uint end;
}

struct Lexer
{
    String src;
    uint len;          // src.len, <= MAX_FILE_BYTES (checked by parse())
    uint pos;
}

fn bool is_ident_start(char c) @inline => (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_';
fn bool is_ident_char(char c) @inline => is_ident_start(c) || (c >= '0' && c <= '9');
fn bool is_digit(char c) @inline => c >= '0' && c <= '9';
fn bool is_hex(char c) @inline => is_digit(c) || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
fn bool is_space(char c) @inline => c == ' ' || c == '\t' || c == '\n' || c == '\r';

fn char Lexer.peek(&self, uint ahead = 0) @inline
{
    uint p = self.pos + ahead;
    return p < self.len ? self.src[p] : 0;
}

fn bool Lexer.at_end(&self) @inline => self.pos >= self.len;

<* Skips whitespace and comments; returns false and sets `bad` on an unterminated block comment. *>
fn bool Lexer.skip_trivia(&self, bool* nl, uint* bad)
{
    while (!self.at_end())
    {
        char c = self.src[self.pos];
        if (c == '\n')
        {
            *nl = true;
            self.pos++;
            continue;
        }
        if (c == ' ' || c == '\t' || c == '\r')
        {
            self.pos++;
            continue;
        }
        if (c == '/' && self.peek(1) == '/')
        {
            while (!self.at_end() && self.src[self.pos] != '\n') self.pos++;
            continue;
        }
        if (c == '/' && self.peek(1) == '*')
        {
            uint open = self.pos;
            self.pos += 2;
            while (true)
            {
                if (self.at_end())
                {
                    *bad = open;
                    return false;
                }
                if (self.src[self.pos] == '*' && self.peek(1) == '/')
                {
                    self.pos += 2;
                    break;
                }
                if (self.src[self.pos] == '\n') *nl = true;
                self.pos++;
            }
            continue;
        }
        break;
    }
    return true;
}

fn Token Lexer.make(&self, Tok kind, uint start, bool nl) @inline
{
    return { .kind = kind, .nl_before = nl, .start = start, .end = self.pos };
}

fn Token Lexer.fail(&self, DiagCode code, uint start, bool nl) @inline
{
    return { .kind = ERROR, .nl_before = nl, .has_err = true, .err = code, .start = start, .end = self.pos };
}

fn Token Lexer.next(&self)
{
    bool nl = false;
    uint bad = 0;
    if (!self.skip_trivia(&nl, &bad))
    {
        return { .kind = ERROR, .nl_before = nl, .has_err = true, .err = UNTERMINATED_COMMENT, .start = bad,
                 .end = self.pos };
    }
    uint start = self.pos;
    if (self.at_end()) return self.make(EOF, start, true);
    char c = self.src[self.pos];
    if (is_ident_start(c))
    {
        while (!self.at_end() && is_ident_char(self.src[self.pos])) self.pos++;
        return self.make(IDENT, start, nl);
    }
    if (is_digit(c)) return self.number(start, nl);
    if (c == '"') return self.string(start, nl);
    self.pos++;
    char n = self.peek();
    switch (c)
    {
        case '@':
            if (is_ident_start(n))
            {
                while (!self.at_end() && is_ident_char(self.src[self.pos])) self.pos++;
                return self.make(AT_IDENT, start, nl);
            }
            return self.make(AT, start, nl);
        case '(': return self.make(LPAREN, start, nl);
        case ')': return self.make(RPAREN, start, nl);
        case '{': return self.make(LBRACE, start, nl);
        case '}': return self.make(RBRACE, start, nl);
        case ',': return self.make(COMMA, start, nl);
        case ';': return self.make(SEMI, start, nl);
        case ':': return self.make(COLON, start, nl);
        case '+': return self.make(PLUS, start, nl);
        case '-': return self.make(MINUS, start, nl);
        case '*': return self.make(STAR, start, nl);
        case '/': return self.make(SLASH, start, nl);
        case '%': return self.make(PERCENT, start, nl);
        case '.': return self.make(DOT, start, nl);
        case '<':
            if (n == '=') { self.pos++; return self.make(LE, start, nl); }
            return self.make(LT, start, nl);
        case '>':
            if (n == '=') { self.pos++; return self.make(GE, start, nl); }
            return self.make(GT, start, nl);
        case '=':
            if (n == '=') { self.pos++; return self.make(EQ, start, nl); }
            return self.make(ASSIGN, start, nl);
        case '!':
            if (n == '=') { self.pos++; return self.make(NE, start, nl); }
            return self.make(BANG, start, nl);
        case '&':
            if (n == '&') { self.pos++; return self.make(ANDAND, start, nl); }
            return self.fail(UNEXPECTED_CHAR, start, nl);
        case '|':
            if (n == '|') { self.pos++; return self.make(OROR, start, nl); }
            return self.fail(UNEXPECTED_CHAR, start, nl);
        case '?':
            if (n == '?') { self.pos++; return self.make(QQ, start, nl); }
            if (n == '.' && is_ident_start(self.peek(1))) { self.pos++; return self.make(QDOT, start, nl); }
            return self.make(QUESTION, start, nl);
        default:
            // Consume the rest of a multi-byte UTF-8 sequence so one stray character is one error.
            while (!self.at_end() && (self.src[self.pos] & 0xC0) == 0x80) self.pos++;
            return self.fail(UNEXPECTED_CHAR, start, nl);
    }
}

<* `42`, `0x2A`, `1_000`, `1.5`, `1e-3`. A letter glued to a number makes the whole run invalid. *>
fn Token Lexer.number(&self, uint start, bool nl)
{
    bool ok = true;
    bool is_float = false;
    if (self.peek() == '0' && (self.peek(1) == 'x' || self.peek(1) == 'X'))
    {
        self.pos += 2;
        ok = self.digits(true);
    }
    else
    {
        ok = self.digits(false);
        if (self.peek() == '.' && is_digit(self.peek(1)))
        {
            is_float = true;
            self.pos++;
            if (!self.digits(false)) ok = false;
        }
        if (self.peek() == 'e' || self.peek() == 'E')
        {
            char s = self.peek(1);
            uint skip = (s == '+' || s == '-') ? 2 : 1;
            if (is_digit(self.peek(skip)))
            {
                is_float = true;
                self.pos += skip;
                if (!self.digits(false)) ok = false;
            }
        }
    }
    if (!self.at_end() && is_ident_char(self.src[self.pos]))
    {
        ok = false;
        while (!self.at_end() && is_ident_char(self.src[self.pos])) self.pos++;
    }
    if (!ok) return self.fail(INVALID_NUMBER, start, nl);
    return self.make(is_float ? FLOAT : INT, start, nl);
}

<* Digit run with single underscores between digits. Returns false on an empty run or misplaced underscore. *>
fn bool Lexer.digits(&self, bool hex)
{
    uint count = 0;
    bool ok = true;
    bool last_underscore = false;
    while (!self.at_end())
    {
        char c = self.src[self.pos];
        if (c == '_')
        {
            if (!count || last_underscore) ok = false;
            last_underscore = true;
            self.pos++;
            continue;
        }
        if (!(hex ? is_hex(c) : is_digit(c))) break;
        last_underscore = false;
        count++;
        self.pos++;
    }
    return ok && count && !last_underscore;
}

<* `"…"`; escapes are validated by the parser on decode. A newline or EOF before the closing quote = UI1011. *>
fn Token Lexer.string(&self, uint start, bool nl)
{
    self.pos++;
    while (!self.at_end())
    {
        char c = self.src[self.pos];
        if (c == '"')
        {
            self.pos++;
            return self.make(STRING, start, nl);
        }
        if (c == '\n') break;
        if (c == '\\' && self.pos + 1 < self.len && self.src[self.pos + 1] != '\n')
        {
            self.pos += 2;
            continue;
        }
        self.pos++;
    }
    Token t = self.make(STRING, start, nl);
    t.has_err = true;
    t.err = UNTERMINATED_STRING;
    return t;
}
