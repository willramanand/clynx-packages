// Ptah framework compiler: builtin function names and arity (FW-C2).
// Spec: docs/architecture/framework-language.md §Expression language (builtins, F3) + §Clarifications C1/C5-C7, H8.
// Overload resolution (which vocab BUILTIN_* id or conversion op a call lowers to) lives in expr_check.c3.
module fw::compiler::lang;
import fw::bundle;

enum Fn : char (String name, char arity)
{
    MIN         { "min", 2 },
    MAX         { "max", 2 },
    CLAMP       { "clamp", 3 },
    ABS         { "abs", 1 },
    ROUND       { "round", 1 },
    FLOOR       { "floor", 1 },
    CEIL        { "ceil", 1 },
    LEN         { "len", 1 },
    EMPTY       { "empty", 1 },
    TRIM        { "trim", 1 },
    CONTAINS    { "contains", 2 },
    STARTS_WITH { "starts_with", 2 },
    ENDS_WITH   { "ends_with", 2 },
    HAS         { "has", 1 },
    FMT         { "fmt", 2 },
    PLURAL      { "plural", 3 },
    TO_F64      { "f64", 1 },
    TO_I64      { "i64", 1 },
    STR         { "str", 1 },
}

fn Fn? find_fn(String name)
{
    for (int i = 0; i <= (int)Fn.STR; i++)   // STR = last
    {
        Fn f = (Fn)i;
        if (f.name == name) return f;
    }
    return NO_SUCH~;
}

// ---------------------------------------------------------------------------------------------------------------
// Format spec (framework-language.md §Expression language; H7, H8; framework-bundle.md S-d). The grammar and accept
// set are BI3's fw::bundle::parse_fmt_spec (shared with the verifier and VM); parse_num_spec only maps its result to
// the local kinds the formatter switches on.

enum SpecKind : char
{
    DEC,        // d
    GROUP,      // ,d
    ZERO,       // 0Nd
    HEX,        // x
    HEX_UPPER,  // X
    FIXED,      // .Nf
    PERCENT,    // .N%
}

struct NumSpec
{
    SpecKind kind;
    uint n;
}

fn bool NumSpec.is_float(self) @inline => self.kind == FIXED || self.kind == PERCENT;

fn NumSpec? parse_num_spec(String spec)
{
    bundle::FmtSpec? s = bundle::parse_fmt_spec(spec);
    if (catch s) return NO_SUCH~;
    switch (s.kind)
    {
        case DEC: return { DEC, 0 };
        case GROUP: return { GROUP, 0 };
        case PAD: return { ZERO, s.n };
        case HEX_LOWER: return { HEX, 0 };
        case HEX_UPPER: return { HEX_UPPER, 0 };
        case FIXED: return { FIXED, s.n };
        case PERCENT: return { PERCENT, s.n };
    }
}
