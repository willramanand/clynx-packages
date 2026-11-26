// Interpolation / fmt() spec strings (framework-language.md §Expression language, H7; framework-bundle.md S-d).
// Pure parser shared by the bundle verifier (FMT_I / FMT_F operands), the VM and the FW-C2 `fmt()` check.
// Framework layer (R1): no imports beyond fw::bundle.
module fw::bundle;

excuse { BAD_FMT_SPEC }

const usz FMT_SPEC_MAX_BYTES = 5;   // S-d: longer spec strings are rejected before parsing
const char FMT_SPEC_MAX_N = 64;     // N in `0Nd`, `.Nf`, `.N%`

<*
 Spec kinds. i64: `d` decimal, `,d` grouped decimal, `0Nd` zero-padded to width N (sign counts), `x` / `X` hex
 (two's complement for negatives). f64: `.Nf` fixed N decimals, `.N%` value × 100 with N decimals and `%`.
*>
enum FmtKind : char
{
	DEC,
	GROUP,
	PAD,
	HEX_LOWER,
	HEX_UPPER,
	FIXED,
	PERCENT,
}

struct FmtSpec
{
	FmtKind kind;
	char n;   // PAD width (1..64), FIXED / PERCENT decimals (0..64); 0 otherwise
}

fn bool FmtSpec.for_i64(&self) => self.kind == DEC || self.kind == GROUP || self.kind == PAD ||
	self.kind == HEX_LOWER || self.kind == HEX_UPPER;
fn bool FmtSpec.for_f64(&self) => self.kind == FIXED || self.kind == PERCENT;

<*
 Parse one spec string. Grammar (whole string, ASCII, ≤ 5 bytes): `d` | `,d` | `x` | `X` | `0` N `d` | `.` N `f` |
 `.` N `%`. N = decimal without leading zeros (`0` alone allowed for `.Nf` / `.N%`), ≤ 64; PAD needs N ≥ 1.
 Empty string, anything else, or more than 5 bytes → BAD_FMT_SPEC. Never reads past `s`.
*>
fn FmtSpec? parse_fmt_spec(String s)
{
	if (s.len == 0 || s.len > FMT_SPEC_MAX_BYTES) return BAD_FMT_SPEC~;
	switch
	{
		case s == "d": return { .kind = DEC };
		case s == ",d": return { .kind = GROUP };
		case s == "x": return { .kind = HEX_LOWER };
		case s == "X": return { .kind = HEX_UPPER };
	}
	if (s.len < 3) return BAD_FMT_SPEC~;
	char last = s[^1];
	String digits = s[1:s.len - 2];
	if (s[0] == '0' && last == 'd')
	{
		char n = fmt_spec_number(digits)!;
		if (n == 0) return BAD_FMT_SPEC~;
		return { .kind = PAD, .n = n };
	}
	if (s[0] == '.' && (last == 'f' || last == '%'))
	{
		char n = fmt_spec_number(digits)!;
		return { .kind = last == 'f' ? FIXED : PERCENT, .n = n };
	}
	return BAD_FMT_SPEC~;
}

<* 1-2 ASCII digits, no leading zero unless the number is 0, value ≤ 64. *>
fn char? fmt_spec_number(String digits) @private
{
	if (digits.len == 0 || digits.len > 2) return BAD_FMT_SPEC~;
	uint v = 0;
	foreach (c : digits)
	{
		if (c < '0' || c > '9') return BAD_FMT_SPEC~;
		v = v * 10 + (uint)(c - '0');
	}
	if (digits.len == 2 && digits[0] == '0') return BAD_FMT_SPEC~;
	if (v > FMT_SPEC_MAX_N) return BAD_FMT_SPEC~;
	return (char)v;
}
