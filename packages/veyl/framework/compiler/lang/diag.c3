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

struct Diag
{
    DiagCode code;
    Severity severity;
    uint start;
    uint end;
    String note;          // static text only (never owned)
    bool has_related;
    uint related_start;
    uint related_end;
}

// Owns its list; release with free().
struct Diags
{
    List{Diag} items;
    bool capped;
    uint limit;           // MAX_DIAGS; tests lower it to reach every stop-at-cap path
}

fn void Diags.init(&self, Allocator allocator)
{
    self.items.init(allocator);
    self.capped = false;
    self.limit = MAX_DIAGS;
}

fn void Diags.free(&self)
{
    self.items.free();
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
    foreach (d : self.items)
    {
        LineCol a = map.line_col(d.start);
        LineCol b = map.line_col(d.end);
        out.appendf("UI%d %d:%d-%d:%d %s%s", d.code.number, a.line, a.col, b.line, b.col,
                    d.severity == WARNING ? "warning: " : "", d.code.message);
        if (d.note.len) out.appendf(": %s", d.note);
        if (d.has_related)
        {
            LineCol ra = map.line_col(d.related_start);
            LineCol rb = map.line_col(d.related_end);
            out.appendf(" (related %d:%d-%d:%d)", ra.line, ra.col, rb.line, rb.col);
        }
        out.append_char('\n');
    }
}
