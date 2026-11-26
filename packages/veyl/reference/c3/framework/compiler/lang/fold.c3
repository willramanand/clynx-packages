// Ptah framework compiler: constant folder + total value semantics (FW-C2).
// Spec: docs/architecture/framework-language.md §Expression language (totality D3, formatting B2/H7, D14) and
// framework-bundle.md §ISA (the VM must compute the same values; FW-D cross-checks against this folder).
// Security: folded strings are capped at 1 MiB (UI2503, checked before any copy) and each fold root has a 16 MiB
// scratch budget (UI2503) — both before allocation, so untrusted source cannot grow compiler memory without bound.
// Time: every folded operation is linear in its operand bytes (contains = KMP, not the naive O(n·m) search), and
// operand bytes are bounded by the budget, so a fold root costs O(16 MiB) work.
module fw::compiler::lang;
import std::io;
import std::math;
import std::collections::list;
import std::core::dstring;
import fw::bundle::vocab;

const usz MAX_FOLD_STRING = 1024 * 1024;          // = runtime string cap (framework-bundle.md caps table)
const usz FOLD_BUDGET = 16 * 1024 * 1024;         // impl: peak scratch bytes per fold root (arena + contains table)

<* Linear-time substring test (Knuth-Morris-Pratt): at most 2·(hay.len + needle.len) byte compares, counted in
   `steps`. `table` is caller scratch, resized to needle.len entries. An empty needle is contained in every string. *>
fn bool find_bytes(String hay, String needle, List{uint}* table, usz* steps)
{
    usz m = needle.len;
    if (m == 0) return true;
    if (m > hay.len) return false;
    table.clear();
    table.push(0);
    uint k = 0;
    for (usz i = 1; i < m; i++)
    {
        while (k && needle[i] != needle[k])
        {
            k = (*table)[(sz)(k - 1)];
            (*steps)++;
        }
        (*steps)++;
        if (needle[i] == needle[k]) k++;
        table.push(k);
    }
    k = 0;
    foreach (c : hay)
    {
        while (k && c != needle[k])
        {
            k = (*table)[(sz)(k - 1)];
            (*steps)++;
        }
        (*steps)++;
        if (c == needle[k] && ++k == m) return true;
    }
    return false;
}

// ---------------------------------------------------------------------------------------------------------------
// Pure formatting helpers (shared with tests; no allocation beyond the output DString).

<* Unicode scalar count of valid UTF-8 (D14). *>
fn long utf8_len(String s)
{
    long n = 0;
    foreach (c : s) if ((c & 0xC0) != 0x80) n++;
    return n;
}

fn usz utf8_decode(String s, usz at, uint* cp)
{
    char c = s[at];
    if (c < 0x80)
    {
        *cp = c;
        return 1;
    }
    usz len = c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : 2;
    if (at + len > s.len) len = s.len - at;
    uint v = c & (len == 2 ? 0x1F : len == 3 ? 0x0F : 0x07);
    for (usz i = 1; i < len; i++) v = (v << 6) | (s[at + i] & 0x3F);
    *cp = v;
    return len;
}

<* Unicode White_Space property (PropList.txt). *>
fn bool is_white_space(uint cp)
{
    switch
    {
        case cp >= 0x09 && cp <= 0x0D: return true;
        case cp == 0x20 || cp == 0x85 || cp == 0xA0 || cp == 0x1680: return true;
        case cp >= 0x2000 && cp <= 0x200A: return true;
        case cp == 0x2028 || cp == 0x2029 || cp == 0x202F || cp == 0x205F || cp == 0x3000: return true;
        default: return false;
    }
}

<* `trim`: strips leading and trailing Unicode White_Space (H7). *>
fn String trim_white_space(String s)
{
    usz a = 0;
    while (a < s.len)
    {
        uint cp;
        usz l = utf8_decode(s, a, &cp);
        if (!is_white_space(cp)) break;
        a += l;
    }
    usz b = s.len;
    while (b > a)
    {
        usz st = b - 1;
        while (st > a && (s[st] & 0xC0) == 0x80) st--;
        uint cp;
        utf8_decode(s, st, &cp);
        if (!is_white_space(cp)) break;
        b = st;
    }
    return s[a:b - a];
}

fn void append_digits(DString* out, ulong v)
{
    char[24] t;
    uint n = 0;
    do
    {
        t[n++] = (char)('0' + v % 10);
        v /= 10;
    } while (v);
    while (n) out.append_char(t[--n]);
}

<* i64 formatting: `d`, `,d` (sign before the groups), `0Nd` (width includes the sign), `x`/`X` (two's complement). *>
fn void fmt_i(DString* out, long v, NumSpec spec)
{
    if (spec.kind == HEX || spec.kind == HEX_UPPER)
    {
        ulong u = (ulong)v;
        String hex = spec.kind == HEX ? "0123456789abcdef" : "0123456789ABCDEF";
        char[16] t;
        uint n = 0;
        do
        {
            t[n++] = hex[u & 15];
            u >>= 4;
        } while (u);
        while (n) out.append_char(t[--n]);
        return;
    }
    bool neg = v < 0;
    ulong mag = neg ? ~(ulong)v + 1 : (ulong)v;
    char[24] t;
    uint n = 0;
    do
    {
        t[n++] = (char)('0' + mag % 10);
        mag /= 10;
    } while (mag);
    if (neg) out.append_char('-');
    switch (spec.kind)
    {
        case GROUP:
            while (n)
            {
                out.append_char(t[--n]);
                if (n && n % 3 == 0) out.append_char(',');
            }
            return;
        case ZERO:
            uint used = n + (neg ? 1 : 0);
            for (uint i = used; i < spec.n; i++) out.append_char('0');
        default:
            break;
    }
    while (n) out.append_char(t[--n]);
}

fn void str_i(DString* out, long v) => fmt_i(out, v, { DEC, 0 });

<* Fractional binary digits of finite `x` (= fractional decimal digits of its exact expansion). *>
fn uint frac_bits(double x)
{
    ulong b = bitcast(x, ulong) & 0x7FFF_FFFF_FFFF_FFFF;
    if (!b) return 0;
    long e = (long)(b >> 52);
    ulong m = b & ((1UL << 52) - 1);
    if (e == 0)
    {
        e = -1074;
    }
    else
    {
        m |= 1UL << 52;
        e -= 1075;
    }
    while (m && !(m & 1))
    {
        m >>= 1;
        e++;
    }
    return e < 0 ? (uint)-e : 0;
}

<* f64 formatting `.Nf` / `.N%`: exact decimal expansion of the binary value (std `%.Pf` with P >= fractional bits,
   verified exact by the H9 probe), then rounding at digit N with ties away from zero (H7). `.N%` shifts the point by
   two digits without a multiplication. A result that rounds to zero prints without a sign (impl: no "-0.00"). *>
fn void fmt_f(DString* out, double x, NumSpec spec)
{
    uint shift = spec.kind == PERCENT ? 2 : 0;
    uint p = spec.n + shift + 1;
    uint fb = frac_bits(x);
    if (fb > p) p = fb;
    char[16] fbuf;
    String f = (String)io::bprintf(&fbuf, "%%.%df", p)!!;
    DString raw;
    raw.init(mem);
    defer raw.free();
    raw.appendf(f, x);
    String r = raw.str_view();
    bool neg = r.len && r[0] == '-';
    if (neg) r = r[1..];
    sz dot = (sz)r.len;
    foreach (i, c : r)
    {
        if (c == '.')
        {
            dot = i;
            break;
        }
    }
    List{char} d;
    d.init(mem);
    defer d.free();
    d.push('0');                               // carry room
    foreach (c : r) if (c != '.') d.push(c);
    sz point = 1 + dot + shift;
    sz keep = point + spec.n;
    if (keep < d.len() && d[keep] >= '5')
    {
        sz i = keep;
        while (i > 0)
        {
            i--;
            if (d[i] == '9')
            {
                d[i] = '0';
                continue;
            }
            d[i] = d[i] + 1;
            break;
        }
    }
    sz first = 0;
    while (first + 1 < point && d[first] == '0') first++;
    bool zero = true;
    for (sz i = first; i < keep; i++)
    {
        if (d[i] != '0') zero = false;
    }
    if (neg && !zero) out.append_char('-');
    for (sz i = first; i < point; i++) out.append_char(d[i]);
    if (spec.n)
    {
        out.append_char('.');
        for (sz i = point; i < keep; i++) out.append_char(d[i]);
    }
    if (spec.kind == PERCENT) out.append_char('%');
}

// Shortest round-trip digits (H9): for p = 0..16 take std `%.pe` (correctly rounded per the H9 probe); the nearest
// p+1 digit decimal or its neighbour on the other side of x must parse back to x; the first p that works is shortest.
struct Digits
{
    char[20] d;
    int k;          // digit count
    int e10;        // x = d[0].d[1..k-1] x 10^e10
}

const String[*] E_FORMATS = { "%.0e", "%.1e", "%.2e", "%.3e", "%.4e", "%.5e", "%.6e", "%.7e", "%.8e", "%.9e",
                              "%.10e", "%.11e", "%.12e", "%.13e", "%.14e", "%.15e", "%.16e" };

fn Digits parse_e(String s)
{
    Digits g;
    usz i = 0;
    while (i < s.len && s[i] != 'e' && s[i] != 'E')
    {
        if (s[i] >= '0' && s[i] <= '9') g.d[g.k++] = s[i];
        i++;
    }
    i++;
    bool neg = false;
    if (i < s.len && (s[i] == '-' || s[i] == '+'))
    {
        neg = s[i] == '-';
        i++;
    }
    int e = 0;
    while (i < s.len) e = e * 10 + (s[i++] - '0');
    g.e10 = neg ? -e : e;
    return g;
}

fn bool Digits.round_trips(&self, double x)
{
    char[48] buf;
    usz n = 0;
    buf[n++] = self.d[0];
    if (self.k > 1)
    {
        buf[n++] = '.';
        for (int i = 1; i < self.k; i++) buf[n++] = self.d[i];
    }
    buf[n++] = 'e';
    int e = self.e10;
    if (e < 0)
    {
        buf[n++] = '-';
        e = -e;
    }
    char[8] t;
    int m = 0;
    do
    {
        t[m++] = (char)('0' + e % 10);
        e /= 10;
    } while (e);
    while (m) buf[n++] = t[--m];
    double? y = ((String)buf[:n]).to_double();
    if (catch err = y) return false;
    return bitcast(y, ulong) == bitcast(x, ulong);
}

fn void Digits.inc(&self)
{
    int i = self.k - 1;
    while (i >= 0 && self.d[i] == '9')
    {
        self.d[i] = '0';
        i--;
    }
    if (i >= 0)
    {
        self.d[i]++;
        return;
    }
    self.d[0] = '1';
    for (int j = 1; j < self.k; j++) self.d[j] = '0';
    self.e10++;
}

fn void Digits.dec(&self)
{
    int i = self.k - 1;
    while (i >= 0 && self.d[i] == '0')
    {
        self.d[i] = '9';
        i--;
    }
    if (i < 0) return;      // all zero: not reachable for x > 0
    self.d[i]--;
    if (self.d[0] != '0') return;
    for (int j = 0; j + 1 < self.k; j++) self.d[j] = self.d[j + 1];
    self.d[self.k - 1] = '9';
    self.e10--;
}

<* Shortest digits of finite x > 0, trailing zeros stripped. *>
fn Digits shortest_digits(double x)
{
    char[64] buf;
    for (int p = 0; p < 17; p++)
    {
        String s = (String)io::bprintf(&buf, E_FORMATS[p], x)!!;
        Digits g = parse_e(s);
        Digits pick;
        bool found = false;
        if (g.round_trips(x))
        {
            pick = g;
            found = true;
        }
        else
        {
            Digits up = g;
            up.inc();
            Digits dn = g;
            dn.dec();
            if (up.round_trips(x))
            {
                pick = up;
                found = true;
            }
            else if (dn.round_trips(x))
            {
                pick = dn;
                found = true;
            }
        }
        if (found)
        {
            while (pick.k > 1 && pick.d[pick.k - 1] == '0') pick.k--;
            return pick;
        }
    }
    unreachable("17 significant digits always round-trip");
}

<* `str(f64)` / bare f64 interpolation: shortest round-trip, ECMAScript Number::toString layout (B2). *>
fn void str_f(DString* out, double x)
{
    if (x == 0.0)
    {
        out.append_char('0');
        return;
    }
    if (x < 0)
    {
        out.append_char('-');
        x = -x;
    }
    Digits g = shortest_digits(x);
    int k = g.k;
    int n = g.e10 + 1;
    if (k <= n && n <= 21)
    {
        for (int i = 0; i < k; i++) out.append_char(g.d[i]);
        for (int i = k; i < n; i++) out.append_char('0');
    }
    else if (0 < n && n <= 21)
    {
        for (int i = 0; i < n; i++) out.append_char(g.d[i]);
        out.append_char('.');
        for (int i = n; i < k; i++) out.append_char(g.d[i]);
    }
    else if (-6 < n && n <= 0)
    {
        out.append_string("0.");
        for (int i = n; i < 0; i++) out.append_char('0');
        for (int i = 0; i < k; i++) out.append_char(g.d[i]);
    }
    else
    {
        out.append_char(g.d[0]);
        if (k > 1)
        {
            out.append_char('.');
            for (int i = 1; i < k; i++) out.append_char(g.d[i]);
        }
        int e = n - 1;
        out.append_char('e');
        out.append_char(e < 0 ? '-' : '+');
        append_digits(out, (ulong)(e < 0 ? -e : e));
    }
}

<* Float literal text (underscores removed) -> value; false when it does not parse to a finite value (H3: UI1014). *>
fn bool parse_float_literal(String text, double* out)
{
    char[64] small;
    DString big;
    String s;
    usz n = 0;
    foreach (c : text) if (c != '_') n++;
    if (n <= small.len)
    {
        usz j = 0;
        foreach (c : text) if (c != '_') small[j++] = c;
        s = (String)small[:n];
    }
    else
    {
        big.init(mem);
        foreach (c : text) if (c != '_') big.append_char(c);
        s = big.str_view();
    }
    defer if (n > small.len) big.free();
    double? v = s.to_double();
    if (catch err = v) return false;
    if (!is_finite(v)) return false;
    *out = v;
    return true;
}

fn bool is_finite(double x) @inline => (bitcast(x, ulong) & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000;

// ---------------------------------------------------------------------------------------------------------------
// Total arithmetic (D3). Each fallback is counted; the first reason names the UI2502 note.

<* One folded value. Strings live in Folder.arena[s, s + len). `none` marks an absent optional. *>
struct Value
{
    TyKind kind;
    bool none;
    bool b;
    long i;
    double f;
    uint s;
    uint len;
}

struct Folder
{
    List{char} arena;
    List{uint} kmp;      // contains() scratch; counted against FOLD_BUDGET while in use
    usz steps;           // contains() byte compares in this fold root (linear-time proof)
    DString tmp;
    uint fallbacks;
    String reason;
    bool failed;
    String fail_note;
    uint fail_node;
    DiagCode fail_code;  // UI2503 (size / budget) unless a depth guard set EXPR_TOO_DEEP
}

fn void Folder.init(&self, Allocator a)
{
    self.arena.init(a);
    self.kmp.init(a);
    self.tmp.init(a);
    self.reset();
}

fn void Folder.free(&self)
{
    self.arena.free();
    self.kmp.free();
    self.tmp.free();
}

fn void Folder.reset(&self)
{
    self.arena.clear();
    self.kmp.clear();
    self.steps = 0;
    self.fallbacks = 0;
    self.reason = "";
    self.failed = false;
    self.fail_note = "";
    self.fail_node = 0;
    self.fail_code = FOLDED_STRING_TOO_LONG;
}

fn void Folder.fallback(&self, String why)
{
    self.fallbacks++;
    if (!self.reason.len) self.reason = why;
}

fn String Folder.view(&self, Value v) => v.len ? (String)self.arena.array_view()[v.s:v.len] : "";

fn bool Folder.fail(&self, uint node, String note)
{
    if (!self.failed)
    {
        self.failed = true;
        self.fail_node = node;
        self.fail_note = note;
    }
    return false;
}

<* Room for `n` more bytes in one string of total length `n`: checks the 1 MiB string cap and the per-root budget
   before anything is copied. *>
fn bool Folder.room(&self, uint node, usz n)
{
    if (self.failed) return false;
    if (n > MAX_FOLD_STRING) return self.fail(node, "");
    if ((usz)self.arena.len() + n > FOLD_BUDGET) return self.fail(node, "constant folding scratch budget (16 MiB) exceeded");
    self.arena.reserve((sz)n);
    return true;
}

<* contains(hay, needle) in linear time. The KMP table (4 bytes per needle byte) counts against the per-root budget
   together with the arena, so peak scratch stays <= FOLD_BUDGET. *>
fn bool Folder.contains(&self, uint node, Value hay, Value needle)
{
    if (self.failed) return false;
    if (needle.len && needle.len <= hay.len && (usz)self.arena.len() + (usz)needle.len * 4 > FOLD_BUDGET)
    {
        return self.fail(node, "constant folding scratch budget (16 MiB) exceeded");
    }
    return find_bytes(self.view(hay), self.view(needle), &self.kmp, &self.steps);
}

fn Value Folder.string(&self, uint node, String s)
{
    if (!self.room(node, s.len)) return { .kind = STRING };
    uint at = (uint)self.arena.len();
    foreach (c : s) self.arena.push(c);
    return { .kind = STRING, .s = at, .len = (uint)s.len };
}

fn Value Folder.concat(&self, uint node, Value a, Value b)
{
    usz n = (usz)a.len + b.len;
    if (!self.room(node, n)) return { .kind = STRING };
    uint at = (uint)self.arena.len();
    for (uint i = 0; i < a.len; i++) self.arena.push(self.arena[(sz)(a.s + i)]);
    for (uint i = 0; i < b.len; i++) self.arena.push(self.arena[(sz)(b.s + i)]);
    return { .kind = STRING, .s = at, .len = (uint)n };
}

<* Copies Folder.tmp into the arena. *>
fn Value Folder.from_tmp(&self, uint node) => self.string(node, self.tmp.str_view());

fn long Folder.add_i(&self, long a, long b)
{
    if (b > 0 && a > long::max - b) return self.sat(long::max);
    if (b < 0 && a < long::min - b) return self.sat(long::min);
    return a + b;
}

fn long Folder.sub_i(&self, long a, long b)
{
    if (b < 0 && a > long::max + b) return self.sat(long::max);
    if (b > 0 && a < long::min + b) return self.sat(long::min);
    return a - b;
}

fn long Folder.mul_i(&self, long a, long b)
{
    int128 r = (int128)a * (int128)b;
    if (r > (int128)long::max) return self.sat(long::max);
    if (r < (int128)long::min) return self.sat(long::min);
    return (long)r;
}

fn long Folder.div_i(&self, long a, long b)
{
    if (b == 0)
    {
        self.fallback("division by zero gives 0");
        return 0;
    }
    if (a == long::min && b == -1) return self.sat(long::max);
    return a / b;
}

fn long Folder.mod_i(&self, long a, long b)
{
    if (b == 0)
    {
        self.fallback("remainder by zero gives 0");
        return 0;
    }
    if (b == -1) return 0;
    return a % b;
}

fn long Folder.neg_i(&self, long a) => a == long::min ? self.sat(long::max) : -a;
fn long Folder.abs_i(&self, long a) => a == long::min ? self.sat(long::max) : (a < 0 ? -a : a);

fn long Folder.sat(&self, long v)
{
    self.fallback("i64 overflow saturates");
    return v;
}

fn double Folder.fin(&self, double r)
{
    if (is_finite(r)) return r;
    self.fallback("non-finite f64 result gives 0.0");
    return 0.0;
}

fn double Folder.mod_f(&self, double a, double b)
{
    if (b == 0.0) return self.fin(double::nan);
    return self.fin(a % b);
}

<* `i64(f)`: truncates toward zero, saturates (fallback), NaN -> 0 (fallback). *>
fn long Folder.f2i(&self, double x)
{
    if (x != x)
    {
        self.fallback("i64() of NaN gives 0");
        return 0;
    }
    if (x >= 9223372036854775808.0) return self.sat(long::max);
    if (x < -9223372036854775808.0) return self.sat(long::min);
    return (long)x;
}

<* `round`: half away from zero (B2). x - trunc(x) is exact for every finite double. *>
fn double round_half_away(double x)
{
    double t = math::trunc(x);
    double d = x - t;
    if (d >= 0.5) return t + 1.0;
    if (d <= -0.5) return t - 1.0;
    return t;
}

// ---------------------------------------------------------------------------------------------------------------
// Checker side: closed-subtree marking, fold roots, evaluation. A node folds when no slot / row / event read is
// below it (NI_CLOSED) and its type is a plain scalar; the largest such subtrees are the fold roots. Each root gets a
// fresh scratch arena (Folder.reset), so one root's strings never count toward another's budget.

<* Marks NI_CLOSED bottom-up; true when `n` reads nothing at runtime. *>
fn bool Checker.closed(&self, uint n, uint depth)
{
    if (!n) return false;
    if (depth > MAX_AST_DEPTH)
    {
        self.too_deep(n, "checker depth guard (256): fold");
        return false;
    }
    Node* x = self.node(n);
    bool c;
    switch (x.kind)
    {
        case LIT_BOOL:
        case LIT_NONE:
        case LIT_INT:
        case LIT_FLOAT:
        case LIT_STRING:
            c = true;
        case IDENT:
        case EVENT_REF:
            c = false;
        case MEMBER:
        case OPT_MEMBER:
            self.closed(x.first, depth + 1);
            c = false;            // no record literals: a member read is always a runtime read
        case PAREN:
        case UNARY:
        case BINARY:
        case TERNARY:
        case CALL:
            c = true;
            for (uint k = x.first; k; k = self.node(k).next)
            {
                if (!self.closed(k, depth + 1)) c = false;
            }
        default:
            c = false;
    }
    if (c) self.flag(n, NI_CLOSED);
    return c;
}

fn bool Checker.is_fmt_call(&self, uint n) @inline
{
    NodeInfo* i = self.info(n);
    return self.node(n).kind == CALL && i.sym == CONV && (i.index == Conv.FMT_I.ordinal || i.index == Conv.FMT_F.ordinal);
}

<* Folds the largest closed plain-scalar subtrees of expression `n`. *>
fn void Checker.fold_top(&self, uint n)
{
    if (!n) return;
    self.closed(n, 0);
    self.fold_rec(n, 0);
}

fn void Checker.fold_rec(&self, uint n, uint depth)
{
    if (!n || depth > MAX_AST_DEPTH || self.stop()) return;
    NodeInfo* i = self.info(n);
    if ((i.flags & NI_CLOSED) && i.ty.foldable())
    {
        self.fold_root(n);
        return;
    }
    Node* x = self.node(n);
    if (self.is_fmt_call(n))
    {
        self.fold_rec(x.first, depth + 1);     // the spec argument is an operand of the opcode, not a value
        return;
    }
    for (uint k = x.first; k; k = self.node(k).next) self.fold_rec(k, depth + 1);
}

fn void Checker.fold_stmts(&self, uint list)
{
    if (!list) return;
    for (uint s = self.node(list).first; s && !self.stop(); s = self.node(s).next)
    {
        Node* x = self.node(s);
        switch (x.kind)
        {
            case ASSIGN:
            case EMIT:
                for (uint a = x.first; a; a = self.node(a).next) self.fold_top(a);
            case STMT_IF:
                self.fold_top(x.first);
                for (uint k = x.first ? self.node(x.first).next : 0; k; k = self.node(k).next) self.fold_stmts(k);
            default:
                break;
        }
    }
}

<* Interpolation run: a part whose expression is closed folds with its conversion (cost 1); others fold inside. *>
fn void Checker.fold_run(&self, uint first, uint last)
{
    for (uint p = first; p && !self.stop(); p = self.node(p).next)
    {
        Node* x = self.node(p);
        if (x.kind == INTERP && x.first)
        {
            uint e = x.first;
            if (self.closed(e, 0) && self.info(e).ty.foldable())
            {
                self.begin_fold();
                Value v = self.eval(e, 0);
                v = self.convert_part(p, v);
                self.end_fold(p, v);
            }
            else
            {
                self.fold_rec(e, 0);
            }
        }
        if (p == last) break;
    }
}

fn Value Checker.convert_part(&self, uint p, Value v)
{
    NodeInfo* i = self.info(p);
    if (self.folder.failed || i.sym != CONV) return v;
    switch (i.index)
    {
        case Conv.FMT_I.ordinal:
        case Conv.FMT_F.ordinal:
            return self.format(p, v, self.ast.text_of(p));
        default:
            return self.stringify(p, v, (Conv)i.index);
    }
}

fn void Checker.begin_fold(&self) => self.folder.reset();

fn void Checker.end_fold(&self, uint n, Value v)
{
    Folder* f = &self.folder;
    self.out.fold_steps += f.steps;
    if (f.failed)
    {
        Node* x = self.node(f.fail_node);
        self.diags.add(f.fail_code, x.start, x.end, f.fail_note);
        return;
    }
    if (f.fallbacks)
    {
        Node* x = self.node(n);
        self.diags.add_warning(CONSTANT_FALLBACK, x.start, x.end, f.reason);
        self.out.units.get_ref(self.cur_unit).fallbacks += f.fallbacks;
    }
    NodeInfo* i = self.info(n);
    i.flags |= NI_FOLDED;
    i.konst = self.store_const(v);
}

fn void Checker.fold_root(&self, uint n)
{
    self.begin_fold();
    Value v = self.eval(n, 0);
    self.end_fold(n, v);
}

<* Optional DEFAULT roots (`none`, `c ? 1 : none`) keep a runtime type but still need their constant. *>
fn void Checker.fold_default_optional(&self, CodeUnit* cu)
{
    NodeInfo* i = self.info(cu.node);
    if (!(i.flags & NI_CLOSED) || (i.flags & NI_FOLDED) || !i.ty.optional) return;
    self.begin_fold();
    Value v = self.eval(cu.node, 0);
    if (self.folder.failed)
    {
        self.end_fold(cu.node, v);
        return;
    }
    cu.folded = true;
    cu.value = self.make_const(v);
}

fn ConstVal Checker.make_const(&self, Value v)
{
    ConstVal c = { .kind = v.kind, .none = v.none, .b = v.b, .i = v.i, .f = v.f };
    if (v.kind == STRING && !v.none)
    {
        String s = self.folder.view(v);
        usz n = s.len;
        if (n > PREVIEW_BYTES)
        {
            n = PREVIEW_BYTES;
            while (n > 0 && (s[n] & 0xC0) == 0x80) n--;
        }
        c.s_start = (uint)self.out.previews.len();
        c.s_len = (uint)n;
        c.s_full = v.len;
        for (usz k = 0; k < n; k++) self.out.previews.push(s[k]);
    }
    return c;
}

fn uint Checker.store_const(&self, Value v)
{
    self.out.consts.push(self.make_const(v));
    return (uint)self.out.consts.len() - 1;
}

const Value V_POISON = { .kind = POISON };

fn Value v_bool(bool b) @inline => { .kind = BOOL, .b = b };
fn Value v_i64(long i) @inline => { .kind = I64, .i = i };
fn Value v_f64(double f) @inline => { .kind = F64, .f = f };

fn bool Checker.values_equal(&self, Value a, Value b)
{
    if (a.none || b.none) return a.none && b.none;
    switch (a.kind)
    {
        case BOOL: return a.b == b.b;
        case I64: return a.i == b.i;
        case F64: return a.f == b.f;
        case STRING: return self.folder.view(a) == self.folder.view(b);
        default: return false;
    }
}

fn Value Checker.stringify(&self, uint n, Value v, Conv conv)
{
    Folder* f = &self.folder;
    switch (conv)
    {
        case STR_B: return f.string(n, v.b ? "true" : "false");
        case STR_S: return v;
        case STR_I:
            f.tmp.clear();
            str_i(&f.tmp, v.i);
            return f.from_tmp(n);
        case STR_F:
            f.tmp.clear();
            str_f(&f.tmp, v.f);
            return f.from_tmp(n);
        default:
            return V_POISON;
    }
}

fn Value Checker.format(&self, uint n, Value v, String spec_text)
{
    Folder* f = &self.folder;
    NumSpec? spec = parse_num_spec(spec_text);
    if (catch err = spec) return V_POISON;
    f.tmp.clear();
    if (spec.is_float())
    {
        fmt_f(&f.tmp, v.f, spec);
    }
    else
    {
        fmt_i(&f.tmp, v.i, spec);
    }
    return f.from_tmp(n);
}

<* Evaluates a closed, checked expression with the VM's total semantics (D3, B2, H7). *>
fn Value Checker.eval(&self, uint n, uint depth)
{
    Folder* f = &self.folder;
    if (!n || f.failed) return V_POISON;
    if (depth > MAX_AST_DEPTH)
    {
        f.fail_code = EXPR_TOO_DEEP;
        f.fail(n, "checker depth guard (256): eval");
        return V_POISON;
    }
    Node* x = self.node(n);
    NodeInfo* i = self.info(n);
    switch (x.kind)
    {
        case LIT_BOOL:
            return v_bool(x.ival != 0);
        case LIT_INT:
            if (i.flags & NI_ADAPT) return v_f64((double)x.ival);
            return v_i64(x.ival);
        case LIT_FLOAT:
            double d;
            if (!parse_float_literal(self.name(n), &d)) return V_POISON;
            return v_f64(d);
        case LIT_STRING:
            return f.string(n, self.ast.text_of(n));
        case LIT_NONE:
            return { .kind = i.ty.kind, .none = true };
        case PAREN:
            return self.eval(x.first, depth + 1);
        case UNARY:
            Value a = self.eval(x.first, depth + 1);
            if (x.op == Op.NOT) return v_bool(!a.b);
            if (a.kind == F64) return v_f64(-a.f);
            return v_i64(f.neg_i(a.i));
        case BINARY:
            return self.eval_binary(n, depth);
        case TERNARY:
            uint t = self.node(x.first).next;
            Value c = self.eval(x.first, depth + 1);
            return self.eval(c.b ? t : self.node(t).next, depth + 1);
        case CALL:
            return self.eval_call(n, depth);
        default:
            return V_POISON;
    }
}

fn Value Checker.eval_binary(&self, uint n, uint depth)
{
    Folder* f = &self.folder;
    Node* x = self.node(n);
    uint l = x.first;
    uint r = self.node(l).next;
    switch (x.op)
    {
        case AND:
            Value a = self.eval(l, depth + 1);
            if (!a.b) return v_bool(false);
            return v_bool(self.eval(r, depth + 1).b);
        case OR:
            Value a = self.eval(l, depth + 1);
            if (a.b) return v_bool(true);
            return v_bool(self.eval(r, depth + 1).b);
        case COALESCE:
            Value a = self.eval(l, depth + 1);
            if (!a.none) return a;
            return self.eval(r, depth + 1);
        default:
            break;
    }
    Value a = self.eval(l, depth + 1);
    Value b = self.eval(r, depth + 1);
    if (f.failed) return V_POISON;
    TyKind k = a.none ? b.kind : a.kind;
    switch (x.op)
    {
        case EQ: return v_bool(self.values_equal(a, b));
        case NE: return v_bool(!self.values_equal(a, b));
        case LT: return v_bool(k == F64 ? a.f < b.f : a.i < b.i);
        case LE: return v_bool(k == F64 ? a.f <= b.f : a.i <= b.i);
        case GT: return v_bool(k == F64 ? a.f > b.f : a.i > b.i);
        case GE: return v_bool(k == F64 ? a.f >= b.f : a.i >= b.i);
        case ADD:
            if (k == STRING) return f.concat(n, a, b);
            if (k == F64) return v_f64(f.fin(a.f + b.f));
            return v_i64(f.add_i(a.i, b.i));
        case SUB:
            if (k == F64) return v_f64(f.fin(a.f - b.f));
            return v_i64(f.sub_i(a.i, b.i));
        case MUL:
            if (k == F64) return v_f64(f.fin(a.f * b.f));
            return v_i64(f.mul_i(a.i, b.i));
        case DIV:
            if (k == F64) return v_f64(f.fin(a.f / b.f));
            return v_i64(f.div_i(a.i, b.i));
        case MOD:
            if (k == F64) return v_f64(f.mod_f(a.f, b.f));
            return v_i64(f.mod_i(a.i, b.i));
        default:
            return V_POISON;
    }
}

fn Value Checker.eval_call(&self, uint n, uint depth)
{
    Folder* f = &self.folder;
    Node* x = self.node(n);
    NodeInfo* info = self.info(n);
    Value[3] v;
    uint k = 0;
    if (self.is_fmt_call(n))
    {
        Value a = self.eval(x.first, depth + 1);
        if (f.failed) return V_POISON;
        return self.format(n, a, self.ast.text_of(self.node(x.first).next));
    }
    for (uint c = x.first; c && k < 3; c = self.node(c).next) v[k++] = self.eval(c, depth + 1);
    if (f.failed) return V_POISON;
    if (info.sym == CONV)
    {
        switch ((Conv)info.index)
        {
            case I2F: return v_f64((double)v[0].i);
            case F2I: return v_i64(f.f2i(v[0].f));
            case HAS: return v_bool(!v[0].none);
            default: return self.stringify(n, v[0], (Conv)info.index);
        }
    }
    switch (info.index)
    {
        case vocab::BUILTIN_MIN_I: return v_i64(v[0].i < v[1].i ? v[0].i : v[1].i);
        case vocab::BUILTIN_MAX_I: return v_i64(v[0].i > v[1].i ? v[0].i : v[1].i);
        case vocab::BUILTIN_MIN_F: return v_f64(v[0].f < v[1].f ? v[0].f : v[1].f);
        case vocab::BUILTIN_MAX_F: return v_f64(v[0].f > v[1].f ? v[0].f : v[1].f);
        case vocab::BUILTIN_CLAMP_I:
            long m = v[0].i > v[1].i ? v[0].i : v[1].i;           // clamp = min(max(x, lo), hi) (B2)
            return v_i64(m < v[2].i ? m : v[2].i);
        case vocab::BUILTIN_CLAMP_F:
            double m = v[0].f > v[1].f ? v[0].f : v[1].f;
            return v_f64(m < v[2].f ? m : v[2].f);
        case vocab::BUILTIN_ABS_I: return v_i64(f.abs_i(v[0].i));
        case vocab::BUILTIN_ABS_F: return v_f64(v[0].f < 0 ? -v[0].f : v[0].f == 0 ? 0.0 : v[0].f);
        case vocab::BUILTIN_ROUND_F: return v_f64(round_half_away(v[0].f));
        case vocab::BUILTIN_FLOOR_F: return v_f64(math::floor(v[0].f));
        case vocab::BUILTIN_CEIL_F: return v_f64(math::ceil(v[0].f));
        case vocab::BUILTIN_LEN_S: return v_i64(utf8_len(f.view(v[0])));
        case vocab::BUILTIN_EMPTY_S: return v_bool(v[0].len == 0);
        case vocab::BUILTIN_TRIM:
            String s = f.view(v[0]);
            String t = trim_white_space(s);
            return { .kind = STRING, .s = v[0].s + (uint)(t.ptr - s.ptr), .len = (uint)t.len };
        case vocab::BUILTIN_CONTAINS:
            bool b = f.contains(n, v[0], v[1]);
            if (f.failed) return V_POISON;
            return v_bool(b);
        case vocab::BUILTIN_STARTS_WITH: return v_bool(f.view(v[0]).starts_with(f.view(v[1])));
        case vocab::BUILTIN_ENDS_WITH: return v_bool(f.view(v[0]).ends_with(f.view(v[1])));
        case vocab::BUILTIN_PLURAL: return v[0].i == 1 ? v[1] : v[2];
        default: return V_POISON;
    }
}
