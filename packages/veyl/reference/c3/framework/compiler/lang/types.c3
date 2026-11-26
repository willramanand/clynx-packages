// Ptah framework compiler: value types, declaration tables and checker output (FW-C2).
// Spec: docs/architecture/framework-language.md §Expression language, §Clarifications (H1-H9, C1-C11);
// record of choices: docs/architecture/framework-compiler.md §Implementation notes — FW-C2.
// Framework layer (R1, D22): std + fw modules only, never an engine module.
module fw::compiler::lang;
import std::collections::list;
import std::core::dstring;

excuse { NO_SUCH }

enum TyKind : char (String label)
{
    POISON  { "<error>" },     // an error was reported below; uses stay silent
    UNKNOWN { "<unknown>" },   // child-component event argument: typed in FW-C3; uses stay silent (H1)
    NONE    { "none" },        // `none` before a context gives it a type
    BOOL    { "bool" },
    I64     { "i64" },
    F64     { "f64" },
    STRING  { "string" },
    HANDLE  { "handle" },
    RECORD  { "" },
    LIST    { "list" },
    MODEL   { "model" },
}

<* One value type. `ref` = record index (RECORD / LIST / MODEL) or handle kind index (HANDLE), else 0. *>
struct Ty
{
    TyKind kind;
    bool optional;
    uint ref;
}

macro Ty ty_of(TyKind kind) => { .kind = kind };
const Ty TY_POISON = { .kind = POISON };
const Ty TY_UNKNOWN = { .kind = UNKNOWN };
const Ty TY_BOOL = { .kind = BOOL };
const Ty TY_I64 = { .kind = I64 };
const Ty TY_F64 = { .kind = F64 };
const Ty TY_STRING = { .kind = STRING };

fn bool Ty.silent(self) @inline => self.kind == POISON || self.kind == UNKNOWN;
fn bool Ty.eq(self, Ty o) @inline => self.kind == o.kind && self.optional == o.optional && self.ref == o.ref;
fn bool Ty.same_base(self, Ty o) @inline => self.kind == o.kind && self.ref == o.ref;
fn Ty Ty.base(self) @inline => { self.kind, false, self.ref };
fn Ty Ty.opt(self) @inline => { self.kind, true, self.ref };
fn bool Ty.is_scalar(self) @inline => self.kind == BOOL || self.kind == I64 || self.kind == F64 || self.kind == STRING;
fn bool Ty.is_numeric(self) @inline => self.kind == I64 || self.kind == F64;
fn bool Ty.is_list(self) @inline => self.kind == LIST || self.kind == MODEL;
<* Constant-foldable result: plain bool / i64 / f64 / string (optionals and handles stay runtime values). *>
fn bool Ty.foldable(self) @inline => !self.optional && self.is_scalar();

// ---------------------------------------------------------------------------------------------------------------
// Declaration tables. Names are slices of the source (file declarations) or of the Env (injected records); both
// must outlive the Checked result.

enum SlotKind : char (String label)
{
    PROP    { "prop" },
    STATE   { "state" },
    DERIVED { "derived" },
}

struct RecordInfo
{
    String name;
    uint node;            // RECORD node; 0 for injected records
    uint first;           // into Types.fields
    uint count;
}

struct FieldInfo
{
    String name;
    uint node;
    Ty ty;
}

struct SlotInfo
{
    String name;
    uint node;
    SlotKind kind;
    Ty ty;
}

struct EventInfo
{
    String name;
    uint node;
    uint first;           // into Types.params
    uint count;
}

struct ParamInfo
{
    String name;
    uint node;
    Ty ty;
}

struct Types
{
    List{RecordInfo} records;
    List{FieldInfo} fields;
    List{SlotInfo} slots;
    List{EventInfo} events;
    List{ParamInfo} params;
    List{String} handle_kinds;
}

fn void Types.init(&self, Allocator a)
{
    self.records.init(a);
    self.fields.init(a);
    self.slots.init(a);
    self.events.init(a);
    self.params.init(a);
    self.handle_kinds.init(a);
}

fn void Types.free(&self)
{
    self.records.free();
    self.fields.free();
    self.slots.free();
    self.events.free();
    self.params.free();
    self.handle_kinds.free();
}

fn uint? Types.find_record(&self, String name)
{
    foreach (i, r : self.records) if (r.name == name) return (uint)i;
    return NO_SUCH~;
}

fn uint? Types.find_field(&self, uint record, String name)
{
    RecordInfo* r = self.records.get_ref(record);
    for (uint i = 0; i < r.count; i++)
    {
        if (self.fields[(sz)(r.first + i)].name == name) return i;
    }
    return NO_SUCH~;
}

fn uint? Types.find_slot(&self, String name)
{
    foreach (i, s : self.slots) if (s.name == name) return (uint)i;
    return NO_SUCH~;
}

fn uint? Types.find_event(&self, String name)
{
    foreach (i, e : self.events) if (e.name == name) return (uint)i;
    return NO_SUCH~;
}

fn uint Types.intern_kind(&self, String kind)
{
    foreach (i, k : self.handle_kinds) if (k == kind) return (uint)i;
    self.handle_kinds.push(kind);
    return (uint)self.handle_kinds.len() - 1;
}

fn void Types.render(&self, Ty t, NoteBuf* out)
{
    switch (t.kind)
    {
        case RECORD:
            out.append(t.ref < self.records.len() ? self.records[t.ref].name : "?");
        case HANDLE:
            out.append("handle<");
            out.append(t.ref < self.handle_kinds.len() ? self.handle_kinds[t.ref] : "?");
            out.append(">");
        case LIST:
        case MODEL:
            out.append(t.kind.label);
            out.append("<");
            out.append(t.ref < self.records.len() ? self.records[t.ref].name : "?");
            out.append(">");
        default:
            out.append(t.kind.label);
    }
    if (t.optional) out.append("?");
}

// ---------------------------------------------------------------------------------------------------------------
// Injected environment (H5): imported records + child-component event argument hook, until FW-C6 resolves imports.

struct EnvField
{
    String name;
    TyKind kind;          // BOOL / I64 / F64 / STRING / HANDLE
    bool optional;
    String handle_kind;   // HANDLE only
}

struct EnvRecord
{
    String name;
    EnvField[] fields;
}

<* Child-component event argument lookup: true + type + argument index when known, false = UNKNOWN (no diagnostic). *>
alias EventArgHook = fn bool(void* ctx, String tag, String event, String arg, EnvField* out, uint* index);

struct Env
{
    EnvRecord[] records;
    String[] handle_kinds;     // plugin handle kinds beyond `image` / `icon`
    EventArgHook event_arg;
    void* ctx;
}

// ---------------------------------------------------------------------------------------------------------------
// Bounded text buffer for notes and dumps (no allocation; text past the capacity is dropped).

struct NoteBuf
{
    char[320] data;
    uint len;
}

fn void NoteBuf.append(&self, String s)
{
    foreach (c : s)
    {
        if (self.len >= self.data.len) return;
        self.data[self.len++] = c;
    }
}

fn void NoteBuf.append_uint(&self, ulong v)
{
    char[24] tmp;
    uint n = 0;
    do
    {
        tmp[n++] = (char)('0' + v % 10);
        v /= 10;
    } while (v);
    while (n) self.append(((String)tmp[--n:1]));
}

fn String NoteBuf.str(&self) => (String)self.data[:self.len];

// ---------------------------------------------------------------------------------------------------------------
// Checker output: per-node side tables (an AST node has no type slot) + one record per code unit.

enum SymKind : char (String label)
{
    NONE    { "" },
    SLOT    { "slot" },
    ROW     { "row" },
    ARG     { "arg" },
    FIELD   { "field" },
    BUILTIN { "builtin" },   // index = vocab::BUILTIN_* (lowered through CALL)
    CONV    { "conv" },      // index = Conv ordinal (lowered to its own opcode)
}

enum Conv : char (String label)
{
    I2F   { "i2f" },
    F2I   { "f2i" },
    STR_B { "str_b" },
    STR_I { "str_i" },
    STR_F { "str_f" },
    STR_S { "str_s" },       // identity, costs 0
    HAS   { "has" },
    FMT_I { "fmt_i" },
    FMT_F { "fmt_f" },
}

const ushort NI_CLOSED = 1;     // no slot / row / event read below (constant subtree)
const ushort NI_FOLDED = 2;     // replaced by its constant value (cost 1)
const ushort NI_WRAP = 4;       // implicit T -> T? lift after this node (C2; cost 1)
const ushort NI_ADAPT = 8;      // integer literal typed f64 (D27)

struct NodeInfo
{
    Ty ty;
    SymKind sym;
    ushort flags;
    uint index;
    uint konst;           // NI_FOLDED: index into Checked.consts
}

enum CodeKind : char (String label)
{
    DEFAULT { "default" },
    DERIVED { "derived" },
    ATTR    { "attr" },
    TEXT    { "text" },
    CLASS   { "class" },
    STYLE   { "style" },
    IF      { "if" },
    HANDLER { "handler" },
}

<* Folded constant of a code unit (strings: preview of at most PREVIEW_BYTES in Checked.previews + full length). *>
struct ConstVal
{
    TyKind kind;
    bool none;            // absent optional (DEFAULT roots only)
    bool b;
    long i;
    double f;
    uint s_start;
    uint s_len;
    uint s_full;
}

const uint PREVIEW_BYTES = 48;

<* One code unit (DESC): an expression, an interpolation run (`first`..`last` children of `node`) or a handler. *>
struct CodeUnit
{
    uint node;
    uint first;
    uint last;
    CodeKind kind;
    Ty ty;
    uint instrs;
    uint max_stack;
    bool folded;
    bool poisoned;        // an error inside: no fold, no cost check
    uint fallbacks;
    ConstVal value;
}

// Owns its lists; borrows the Ast + Env names. Release with free().
struct Checked
{
    Types types;
    List{NodeInfo} info;
    List{CodeUnit} units;
    List{ConstVal} consts;
    List{char} previews;
    bool ran;             // false when the parse had a fatal error (checker skipped)
    usz fold_steps;       // contains() byte compares over all fold roots (linear-time proof in tests)
}

fn void Checked.init(&self, Allocator a)
{
    self.types.init(a);
    self.info.init(a);
    self.units.init(a);
    self.consts.init(a);
    self.previews.init(a);
    self.ran = false;
    self.fold_steps = 0;
}

fn void Checked.free(&self)
{
    self.types.free();
    self.info.free();
    self.units.free();
    self.consts.free();
    self.previews.free();
}

fn NodeInfo* Checked.at(&self, uint node) @inline => self.info.get_ref(node);
