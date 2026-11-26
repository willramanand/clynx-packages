// Ptah framework compiler: diagnostic registry and bounded diagnostic list (FW-C1).
// Codes live in one registry (this enum) and are never reused (framework-language.md §Type checking + diagnostics).
module fw::compiler::lang;
import std::collections::list;
import std::core::dstring;

enum Severity : char
{
    ERROR,
    WARNING,
}

// UI1xxx = syntax. UI19xx = resource caps (framework-language.md §Security review point).
enum DiagCode : char (ushort number, String message)
{
    MISSING_PRAGMA      { 1001, "missing or invalid '@ui' version pragma" },
    UNSUPPORTED_VERSION { 1002, "unsupported language version" },
    INVALID_UTF8        { 1003, "source is not valid UTF-8" },
    UNEXPECTED_CHAR     { 1010, "unexpected character" },
    UNTERMINATED_STRING { 1011, "unterminated string" },
    UNTERMINATED_COMMENT { 1012, "unterminated comment" },
    INVALID_ESCAPE      { 1013, "invalid escape sequence" },
    INVALID_NUMBER      { 1014, "invalid number literal" },
    INVALID_ENTITY      { 1015, "invalid character entity" },
    SYNTAX              { 1020, "syntax error" },
    DECL_END            { 1021, "expected end of line after declaration" },
    MISMATCHED_CLOSE    { 1022, "mismatched closing tag" },
    UNCLOSED_ELEMENT    { 1023, "unclosed element" },
    UNTERMINATED_STYLE  { 1024, "unterminated <style> block" },
    RESERVED_WORD       { 1025, "reserved word used as a name" },
    CONTENT_AFTER_STYLE { 1026, "content after </style>" },
    NESTED_STYLE        { 1027, "<style> is allowed only at top level" },
    STRAY_CLOSE         { 1028, "closing tag without an open element" },
    UNCLOSED_BLOCK      { 1029, "unclosed '{' block" },
    INVALID_FORMAT      { 1030, "invalid format spec" },
    DECL_IN_TEMPLATE    { 1031, "line looks like a declaration but is read as template content" },   // warning
    FILE_TOO_LARGE      { 1901, "file exceeds 4 MiB" },
    TOO_MANY_TOKENS     { 1902, "file exceeds 1000000 tokens" },
    TEMPLATE_TOO_DEEP   { 1903, "template nesting exceeds 64" },
    EXPR_TOO_DEEP       { 1904, "expression nesting exceeds 64" },
    TOO_MANY_ATTRS      { 1905, "element exceeds 256 attributes" },
    STRING_TOO_LONG     { 1906, "string exceeds 64 KiB" },
    TOO_MANY_STMTS      { 1907, "handler exceeds 32 statements" },
    STMT_TOO_DEEP       { 1908, "handler nesting exceeds 4" },
    FORMAT_TOO_WIDE     { 1909, "format width exceeds 64" },
    NAME_TOO_LONG       { 1910, "name exceeds 255 bytes" },
    TOO_MANY_DIAGS      { 1999, "too many diagnostics; parsing stopped" },
    // UI2xxx = types / kinds (FW-C2; registry: framework-language.md §Clarifications H2).
    TYPE_MISMATCH       { 2101, "type mismatch" },
    UNKNOWN_NAME        { 2102, "unknown name" },
    UNKNOWN_FIELD       { 2103, "unknown field" },
    OPTIONAL_AS_VALUE   { 2104, "optional value used where a plain value is required" },
    UNKNOWN_BUILTIN     { 2105, "unknown builtin or wrong argument count" },
    DEFAULT_NOT_CONST   { 2106, "default value is not a constant expression" },
    FORMAT_MISMATCH     { 2107, "format spec does not fit the value type" },
    UNKNOWN_TYPE        { 2109, "unknown type" },
    DUPLICATE_NAME      { 2110, "duplicate name" },
    UNTYPED_NONE        { 2111, "'none' needs a type context" },
    BAD_TYPE            { 2112, "type not allowed here" },
    READONLY_TARGET     { 2201, "assignment target is not an own @state slot" },
    BAD_ASSIGN_TARGET   { 2202, "bad assignment target" },
    BAD_EMIT            { 2203, "emit of an unknown event or with the wrong argument count" },
    EVENT_OUTSIDE_HANDLER { 2204, "'event' is only available inside an on: handler" },
    CODE_TOO_LARGE      { 2501, "code exceeds 4096 instructions or 64 stack values" },
    CONSTANT_FALLBACK   { 2502, "constant expression hits a totality fallback" },   // warning
    FOLDED_STRING_TOO_LONG { 2503, "constant string exceeds 1 MiB" },
    BUNDLE_CAP          { 2601, "bundle cap exceeded" },
    FOREACH_TOO_DEEP    { 3103, "@foreach nesting exceeds 8" },
}

// Caps (framework-language.md §Security review point; names marked "impl" are FW-C1 choices, see framework-compiler.md).
const uint MAX_FILE_BYTES = 4 * 1024 * 1024;
const uint MAX_TOKENS = 1_000_000;
const uint MAX_TEMPLATE_DEPTH = 64;
const uint MAX_EXPR_DEPTH = 64;
const uint MAX_ATTRS = 256;
const uint MAX_STRING_BYTES = 64 * 1024;
const uint MAX_HANDLER_STMTS = 32;
const uint MAX_HANDLER_NESTING = 4;
const uint MAX_FORMAT_WIDTH = 64;
const uint MAX_NAME_BYTES = 255;      // impl
const uint MAX_DIAGS = 100;
const uint MAX_NOTE_BYTES = 160;      // owned note text per diagnostic (H4); longer text is cut at a UTF-8 boundary

struct Diag
{
    DiagCode code;
    Severity severity;
    uint start;
    uint end;
    String note;          // static text (never owned); empty when the note is owned
    bool owned_note;      // note text lives in Diags.notes[note_start, note_start + note_len)
    uint note_start;
    uint note_len;
    bool has_related;
    uint related_start;
    uint related_end;
}

// Owns its list and the note arena (<= MAX_DIAGS x MAX_NOTE_BYTES); release with free().
struct Diags
{
    List{Diag} items;
    List{char} notes;
    bool capped;
    uint limit;           // MAX_DIAGS; tests lower it to reach every stop-at-cap path
}

fn void Diags.init(&self, Allocator allocator)
{
    self.items.init(allocator);
    self.notes.init(allocator);
    self.capped = false;
    self.limit = MAX_DIAGS;
}

fn void Diags.free(&self)
{
    self.items.free();
    self.notes.free();
}

<* Note text of `d` (static or owned). *>
fn String Diags.note_of(&self, Diag* d)
{
    if (!d.owned_note) return d.note;
    if (!d.note_len) return "";
    return (String)self.notes.array_view()[d.note_start:d.note_len];
}

<* Like add_with, but copies `text` (cut to MAX_NOTE_BYTES at a UTF-8 boundary) into the owned note arena (H4). *>
fn bool Diags.add_owned(&self, DiagCode code, Severity severity, uint start, uint end, String text)
{
    if (!self.add_with(code, severity, start, end, "")) return false;
    usz n = text.len;
    if (n > MAX_NOTE_BYTES)
    {
        n = MAX_NOTE_BYTES;
        while (n > 0 && (text[n] & 0xC0) == 0x80) n--;
    }
    Diag* d = self.items.get_ref(self.items.len() - 1);
    d.owned_note = true;
    d.note_start = (uint)self.notes.len();
    d.note_len = (uint)n;
    for (usz i = 0; i < n; i++) self.notes.push(text[i]);
    return true;
}

<* True when the parse stopped on a resource cap / invalid input (FW-C2 runs only without one). *>
fn bool Diags.has_fatal(&self)
{
    if (self.capped) return true;
    foreach (d : self.items)
    {
        switch (d.code)
        {
            case INVALID_UTF8:
            case FILE_TOO_LARGE:
            case TOO_MANY_TOKENS:
            case TEMPLATE_TOO_DEEP:
            case EXPR_TOO_DEEP:
            case TOO_MANY_ATTRS:
            case TOO_MANY_DIAGS:
                return true;
            default:
                break;
        }
    }
    return false;
}

fn sz Diags.errors(&self)
{
    sz n = 0;
    foreach (d : self.items) if (d.severity == ERROR) n++;
    return n;
}

fn sz Diags.len(&self) => self.items.len();

fn bool Diags.has(&self, DiagCode code)
{
    foreach (d : self.items) if (d.code == code) return true;
    return false;
}

fn sz Diags.count(&self, DiagCode code)
{
    sz n = 0;
    foreach (d : self.items) if (d.code == code) n++;
    return n;
}

<* Adds a diagnostic; once `limit` (MAX_DIAGS) are held, adds UI1999 and reports false (caller stops). *>
fn bool Diags.add(&self, DiagCode code, uint start, uint end, String note)
{
    return self.add_with(code, ERROR, start, end, note);
}

<* Adds a warning; counts toward MAX_DIAGS like an error. *>
fn bool Diags.add_warning(&self, DiagCode code, uint start, uint end, String note)
{
    return self.add_with(code, WARNING, start, end, note);
}

fn bool Diags.add_with(&self, DiagCode code, Severity severity, uint start, uint end, String note)
{
    if (self.capped) return false;
    if (self.items.len() >= self.limit)
    {
        self.items.push({ .code = TOO_MANY_DIAGS, .severity = ERROR, .start = start, .end = end, .note = "" });
        self.capped = true;
        return false;
    }
    self.items.push({ .code = code, .severity = severity, .start = start, .end = end, .note = note });
    return true;
}

<* One line per diagnostic: `UI1020 3:5-3:6 message: note (related 1:1-1:4)`. *>
fn void Diags.render(&self, String source, DString* out)
{
    SourceMap map;
    map.init(mem, source);
    defer map.free();
    foreach (&d : self.items)
    {
        LineCol a = map.line_col(d.start);
        LineCol b = map.line_col(d.end);
        out.appendf("UI%d %d:%d-%d:%d %s%s", d.code.number, a.line, a.col, b.line, b.col,
                    d.severity == WARNING ? "warning: " : "", d.code.message);
        String note = self.note_of(d);
        if (note.len) out.appendf(": %s", note);
        if (d.has_related)
        {
            LineCol ra = map.line_col(d.related_start);
            LineCol rb = map.line_col(d.related_end);
            out.appendf(" (related %d:%d-%d:%d)", ra.line, ra.col, rb.line, rb.col);
        }
        out.append_char('\n');
    }
}
