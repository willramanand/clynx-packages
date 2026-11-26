// Ptah framework compiler: `.uix` AST arena + stable text dump (FW-C1).
// Nodes live in one list and link by index (0 = none; node 0 is the FILE root and never a child).
// Every node carries its source byte range [start, end). Decoded text lives in one byte arena.
module fw::compiler::lang;
import std::collections::list;
import std::core::dstring;

enum NodeKind : char (String label)
{
    FILE          { "file" },
    PRAGMA        { "pragma" },
    COMPONENT     { "component" },
    IMPORT        { "import" },
    IMPORT_PLUGIN { "import-plugin" },
    RECORD        { "record" },
    FIELD         { "field" },
    PROP          { "prop" },
    STATE         { "state" },
    DERIVED       { "derived" },
    EVENT_DECL    { "event" },
    PARAM         { "param" },
    SLOT_DECL     { "slot" },
    TYPE          { "type" },
    ELEMENT       { "element" },
    ATTR          { "attr" },
    ATTR_CLASS    { "class-toggle" },
    ATTR_STYLE    { "style-binding" },
    ATTR_ON       { "on" },
    ATTR_BIND     { "bind" },
    TEXT          { "text" },
    INTERP        { "interp" },
    IF            { "if" },
    BLOCK         { "block" },
    FOREACH       { "foreach" },
    STYLE         { "style" },
    STMTS         { "stmts" },
    ASSIGN        { "assign" },
    STMT_IF       { "stmt-if" },
    EMIT          { "emit" },
    LIT_BOOL      { "bool" },
    LIT_NONE      { "none" },
    LIT_INT       { "int" },
    LIT_FLOAT     { "float" },
    LIT_STRING    { "string" },
    IDENT         { "ident" },
    EVENT_REF     { "event-ref" },
    MEMBER        { "member" },
    OPT_MEMBER    { "opt-member" },
    CALL          { "call" },
    PAREN         { "paren" },
    UNARY         { "unary" },
    BINARY        { "binary" },
    TERNARY       { "ternary" },
    ERROR         { "error" },
}

enum TypeKind : char (String label)
{
    BOOL   { "bool" },
    I64    { "i64" },
    F64    { "f64" },
    STRING { "string" },
    NAMED  { "" },
    HANDLE { "handle" },
    LIST   { "list" },
    MODEL  { "model" },
}

enum AttrValue : char (String label)
{
    VALUELESS { "valueless" },
    STATIC    { "static" },
    EXPR      { "expr" },
    INTERP    { "interp" },
}

enum Op : char (String label)
{
    NONE     { "" },
    COALESCE { "??" },
    OR       { "||" },
    AND      { "&&" },
    EQ       { "==" },
    NE       { "!=" },
    LT       { "<" },
    LE       { "<=" },
    GT       { ">" },
    GE       { ">=" },
    ADD      { "+" },
    SUB      { "-" },
    MUL      { "*" },
    DIV      { "/" },
    MOD      { "%" },
    NOT      { "!" },
    NEG      { "-" },
}

enum BindPolicy : char (String label)
{
    DEFAULT { "" },
    QUEUE   { "queue" },
    REJECT  { "reject" },
}

const char F_OPTIONAL = 1;      // TYPE: `T?`
const char F_SELF_CLOSING = 2;  // ELEMENT: `/>`
const char F_BARE = 4;          // EMIT: bare `ID` statement
const char F_DEFAULT = 8;       // SLOT_DECL: `@slot default`
const char F_HAS_FMT = 16;      // INTERP: `@(expr : spec)`

struct Span
{
    uint start;
    uint len;
}

struct Node
{
    NodeKind kind;
    char flags;
    Op op;
    TypeKind type_kind;
    AttrValue attr_value;
    BindPolicy bind;
    ushort height;      // expression tree height (leaf = 1); 0 for non-expressions
    uint start;
    uint end;
    uint first;
    uint last;
    uint next;
    Span name;          // source range (names, tags, identifiers)
    Span name2;         // source range (secondary name: alias, unit, foreach source, type argument, hash)
    Span text;          // decoded bytes in Ast.strings (text, string literals, static values, import paths, format spec)
    long ival;          // integer literal value; pragma major
    long ival2;         // pragma minor
}

// Owns nodes + decoded strings; borrows `source` (caller keeps it alive while the Ast is used). Release with free().
struct Ast
{
    String source;
    List{Node} nodes;
    List{char} strings;
    uint token_count;
}

fn void Ast.init(&self, Allocator allocator, String source)
{
    self.source = source;
    self.nodes.init(allocator);
    self.strings.init(allocator);
    self.token_count = 0;
}

fn void Ast.free(&self)
{
    self.nodes.free();
    self.strings.free();
}

fn Node* Ast.at(&self, uint index) => self.nodes.get_ref(index);

fn String Ast.name_of(&self, uint index)
{
    Node* n = self.nodes.get_ref(index);
    return self.source[n.name.start:n.name.len];
}

fn String Ast.name2_of(&self, uint index)
{
    Node* n = self.nodes.get_ref(index);
    return self.source[n.name2.start:n.name2.len];
}

fn String Ast.text_of(&self, uint index)
{
    Node* n = self.nodes.get_ref(index);
    if (!n.text.len) return "";
    return (String)self.strings.array_view()[n.text.start:n.text.len];
}

fn uint Ast.add(&self, NodeKind kind, uint start, uint end)
{
    uint index = (uint)self.nodes.len();
    self.nodes.push({ .kind = kind, .start = start, .end = end });
    return index;
}

fn void Ast.append(&self, uint parent, uint child)
{
    Node* p = self.nodes.get_ref(parent);
    if (p.last)
    {
        self.nodes.get_ref(p.last).next = child;
    }
    else
    {
        p.first = child;
    }
    p.last = child;
}

fn uint Ast.child_count(&self, uint parent)
{
    uint n = 0;
    for (uint c = self.nodes.get_ref(parent).first; c; c = self.nodes.get_ref(c).next) n++;
    return n;
}

// AST depth bound: template levels (64, two nodes each for @if/@foreach + block) + attribute + handler nesting
// (4 x stmt-if/stmts) + expression height (64) stays under this; recursive walks stop here defensively.
const uint MAX_AST_DEPTH = 256;

<* Widens each node's range to cover its children. Error recovery and fatal stops leave some nodes closed early
   (end = start); afterwards every child lies inside its parent. Same depth bound as dump(). *>
fn void Ast.fix_extents(&self, uint n, uint depth)
{
    if (depth > MAX_AST_DEPTH) return;
    for (uint c = self.nodes[n].first; c; c = self.nodes[c].next)
    {
        self.fix_extents(c, depth + 1);
        Node* p = self.nodes.get_ref(n);
        Node* k = self.nodes.get_ref(c);
        if (k.start < p.start) p.start = k.start;
        if (k.end > p.end) p.end = k.end;
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Dump. One line per node: `<label> <details> @start..end`, children indented by two spaces.
// Recursion depth = AST depth, bounded by the template (64) + expression (64) + handler (4) caps.

fn void Ast.dump(&self, DString* out)
{
    if (!self.nodes.len()) return;
    self.dump_node(out, 0, 0);
}

fn void dump_quoted(DString* out, String s)
{
    out.append_char('"');
    foreach (c : s)
    {
        switch (c)
        {
            case '"': out.append_string("\\\"");
            case '\\': out.append_string("\\\\");
            case '\n': out.append_string("\\n");
            case '\t': out.append_string("\\t");
            case '\r': out.append_string("\\r");
            default:
                if (c < 0x20 || c == 0x7f)
                {
                    out.appendf("\\x%02x", c);
                }
                else
                {
                    out.append_char(c);
                }
        }
    }
    out.append_char('"');
}

fn void Ast.dump_type(&self, DString* out, uint index)
{
    Node* n = self.at(index);
    switch (n.type_kind)
    {
        case NAMED: out.append_string(self.name_of(index));
        case HANDLE:
        case LIST:
        case MODEL:
            out.append_string(n.type_kind.label);
            out.append_char('<');
            out.append_string(self.name2_of(index));
            out.append_char('>');
        default: out.append_string(n.type_kind.label);
    }
    if (n.flags & F_OPTIONAL) out.append_char('?');
}

fn void Ast.dump_node(&self, DString* out, uint index, uint indent)
{
    if (indent > MAX_AST_DEPTH) return;
    Node* n = self.at(index);
    out.append_char_repeat(' ', (sz)indent * 2);
    out.append_string(n.kind.label);
    switch (n.kind)
    {
        case PRAGMA: out.appendf(" %d.%d", n.ival, n.ival2);
        case COMPONENT:
        case RECORD:
        case FIELD:
        case PARAM:
        case PROP:
        case STATE:
        case DERIVED:
        case EVENT_DECL:
        case IDENT:
        case MEMBER:
        case OPT_MEMBER:
        case CALL:
        case ASSIGN:
        case ATTR_CLASS:
        case ATTR_ON:
        case ELEMENT:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            if (n.kind == ELEMENT && (n.flags & F_SELF_CLOSING)) out.append_string(" /");
            if ((n.kind == PROP || n.kind == STATE) && n.bind != DEFAULT)
            {
                out.append_string(" bind=");
                out.append_string(n.bind.label);
            }
        case EMIT:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            if (n.flags & F_BARE) out.append_string(" bare");
        case IMPORT:
            out.append_char(' ');
            dump_quoted(out, self.text_of(index));
            if (n.name2.len)
            {
                out.append_string(" as ");
                out.append_string(self.name2_of(index));
            }
        case IMPORT_PLUGIN:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            if (n.name2.len)
            {
                out.append_char(' ');
                out.append_string(self.name2_of(index));
            }
        case SLOT_DECL:
            out.append_char(' ');
            out.append_string(n.flags & F_DEFAULT ? "default" : self.name_of(index));
        case TYPE:
            out.append_char(' ');
            self.dump_type(out, index);
        case ATTR:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            out.append_char(' ');
            out.append_string(n.attr_value.label);
            if (n.attr_value == STATIC)
            {
                out.append_char(' ');
                dump_quoted(out, self.text_of(index));
            }
        case ATTR_STYLE:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            if (n.name2.len)
            {
                out.append_char('.');
                out.append_string(self.name2_of(index));
            }
        case ATTR_BIND:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            out.append_string(" -> ");
            out.append_string(self.name2_of(index));
        case TEXT:
        case LIT_STRING:
            out.append_char(' ');
            dump_quoted(out, self.text_of(index));
        case INTERP:
            if (n.flags & F_HAS_FMT)
            {
                out.append_string(" fmt=");
                dump_quoted(out, self.text_of(index));
            }
        case FOREACH:
            out.append_char(' ');
            out.append_string(self.name_of(index));
            out.append_string(" in ");
            out.append_string(self.name2_of(index));
        case LIT_BOOL: out.append_string(n.ival ? " true" : " false");
        case LIT_INT: out.appendf(" %d", n.ival);
        case LIT_FLOAT:
            out.append_char(' ');
            out.append_string(self.name_of(index));
        case UNARY:
        case BINARY:
            out.append_char(' ');
            out.append_string(n.op.label);
        default:
            break;
    }
    out.appendf(" @%d..%d\n", n.start, n.end);
    for (uint c = n.first; c; c = self.at(c).next) self.dump_node(out, c, indent + 1);
}
