// Ptah framework compiler: builtin function names and arity (FW-C2).
// Spec: docs/architecture/framework-language.md §Expression language (builtins, F3) + §Clarifications C1/C5-C7, H8.
// Overload resolution (which vocab BUILTIN_* id or conversion op a call lowers to) lives in expr_check.c3.
module fw::compiler::lang;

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
// Format spec (framework-language.md §Expression language; H7; framework-bundle.md S-d + BI3 step-3 notes). Grammar
// (whole string, <= 5 bytes): `d` | `,d` | `x` | `X` | `0` N `d` | `.` N `f` | `.` N `%`; N = 1-2 decimal digits
// without a leading zero (`0` alone allowed for `.Nf` / `.N%`), N <= 64; `0Nd` needs N >= 1. Same accept set as
// fw::bundle::parse_fmt_spec (BI3), which the verifier and VM use.
// TODO(H8): swap this local parser for fw::bundle::parse_fmt_spec once fw/bi3 merges (one call site:
// parse_num_spec). Local names differ from the bundle's (FmtSpec / FmtKind) so both modules can build together.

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

const uint MAX_SPEC_BYTES = 5;

fn bool NumSpec.is_float(self) @inline => self.kind == FIXED || self.kind == PERCENT;

fn NumSpec? parse_num_spec(String spec)
{
    if (spec.len == 0 || spec.len > MAX_SPEC_BYTES) return NO_SUCH~;
    switch (spec)
    {
        case "d": return { DEC, 0 };
        case ",d": return { GROUP, 0 };
        case "x": return { HEX, 0 };
        case "X": return { HEX_UPPER, 0 };
    }
    if (spec.len < 3) return NO_SUCH~;
    SpecKind kind;
    switch
    {
        case spec[0] == '0' && spec[^1] == 'd': kind = ZERO;
        case spec[0] == '.' && spec[^1] == 'f': kind = FIXED;
        case spec[0] == '.' && spec[^1] == '%': kind = PERCENT;
        default: return NO_SUCH~;
    }
    String digits = spec[1:spec.len - 2];
    if (digits.len > 2 || (digits.len == 2 && digits[0] == '0')) return NO_SUCH~;
    uint n = 0;
    foreach (c : digits)
    {
        if (c < '0' || c > '9') return NO_SUCH~;
        n = n * 10 + (c - '0');
    }
    if (n > MAX_FORMAT_WIDTH || (kind == ZERO && n == 0)) return NO_SUCH~;
    return { kind, n };
}