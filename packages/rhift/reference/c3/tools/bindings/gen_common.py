"""Shared helpers for the Rhift binding generators (tools/bindings/{d3d12,vulkan,abi}.py).

Inputs are hash-pinned in dependencies.json; outputs are written (default) or compared byte-for-byte (--check).
Imported by sibling scripts run with `python -I` (they put this directory on sys.path themselves and disable
bytecode writes, so no __pycache__ lands in the tree).
"""
import argparse
import ast
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEPS = json.loads((ROOT / 'dependencies.json').read_text(encoding='utf-8'))

# C3 0.8.5 reserved words (identifiers that cannot name a member / parameter / variable).
C3_KEYWORDS = {
    'alias', 'any', 'asm', 'assert', 'attrdef', 'bfloat', 'bitstruct', 'bool', 'break', 'case', 'catch', 'char',
    'const', 'continue', 'default', 'defer', 'do', 'double', 'else', 'enum', 'extern', 'false', 'faultdef',
    'float', 'float128', 'float16', 'fn', 'for', 'foreach', 'foreach_r', 'ichar', 'if', 'import', 'inline', 'int',
    'int128', 'interface', 'iptr', 'isz', 'long', 'macro', 'module', 'nextcase', 'null', 'return', 'short', 'static',
    'struct', 'switch', 'tlocal', 'true', 'try', 'typedef', 'typeid', 'uint', 'uint128', 'ulong', 'union', 'uptr',
    'ushort', 'usz', 'var', 'void', 'while', 'lengthof',
}


def read_pinned(base, files, what):
    """Read every pinned file under `base`; raise on a missing file or a sha256 mismatch. Returns {rel: bytes}."""
    out = {}
    for rel, digest in files.items():
        path = Path(base) / rel
        if not path.is_file():
            raise SystemExit(f'{what}: pinned input missing: {path}')
        raw = path.read_bytes()
        actual = hashlib.sha256(raw).hexdigest()
        if actual != digest:
            raise SystemExit(f'{what}: pinned input identity changed: {rel} sha256 {actual} (pin {digest})')
        out[rel] = raw
    return out


def c3_ident(name, where):
    """A C3 value identifier (member / param): reserved words get a trailing underscore; `_11` -> `m_11` (C3 needs a
    letter before any digit)."""
    if re.fullmatch(r'_+\d\w*', name):
        name = 'm' + name
    if not re.fullmatch(r'[a-z_][A-Za-z0-9_]*', name):
        raise SystemExit(f'{where}: {name!r} is not a C3 value identifier')
    return name + '_' if name in C3_KEYWORDS else name


def lower_camel(name):
    """SDK PascalCase member -> C3 lowerCamel: Type -> type, RTVFormats -> rtvFormats, UAV -> uav, pDesc -> pDesc."""
    m = re.match(r'[A-Z]+', name)
    if not m:
        return name
    run = m.group(0)
    rest = name[len(run):]
    if len(run) > 1 and rest[:1].islower():
        return run[:-1].lower() + run[-1] + rest
    return run.lower() + rest


def c3_type_name(c_name):
    """SDK UPPER_SNAKE type -> C3 type name (needs a lowercase letter): D3D12_RESOURCE_DESC -> D3D12ResourceDesc."""
    head, *rest = c_name.split('_')
    if not rest:
        return c_name if re.search('[a-z]', c_name) else c_name[:1] + c_name[1:].lower()
    out = head + ''.join(w[:1] + w[1:].lower() for w in rest if w)
    if not re.search('[a-z]', out):
        out = out[:1] + out[1:].lower()
    return out


class ExprError(Exception):
    pass


def eval_c_int(expr, names, casts=()):
    """Evaluate a C integer constant expression (literals with u/l suffixes, names in `names`, | & ^ ~ << >> + - *,
    parentheses, casts to names in `casts`). Raises ExprError when anything else appears."""
    text = expr.strip()
    for c in casts:
        text = re.sub(r'\(\s*' + re.escape(c) + r'\s*\)', ' ', text)
    text = re.sub(r'\b(0[xX][0-9a-fA-F]+|\d+)[uUlL]+\b', r'\1', text)

    def ident(m):
        n = m.group(0)
        if re.fullmatch(r'0[xX][0-9a-fA-F]+|\d+', n):
            return n
        if n not in names or names[n] is None:
            raise ExprError(f'unknown name {n}')
        return f'({names[n]})'
    text = re.sub(r'\b\w+\b', ident, text)
    if re.search(r'[^0-9a-fA-FxX\s()|&^~<>+\-*]', text):
        raise ExprError(f'unsupported token in {expr!r}')
    try:
        tree = ast.parse(text, mode='eval')
    except SyntaxError as e:
        raise ExprError(f'cannot parse {expr!r}') from e

    def ev(n):
        if isinstance(n, ast.Expression):
            return ev(n.body)
        if isinstance(n, ast.Constant) and isinstance(n.value, int):
            return n.value
        if isinstance(n, ast.UnaryOp):
            v = ev(n.operand)
            if isinstance(n.op, ast.USub): return -v
            if isinstance(n.op, ast.UAdd): return v
            if isinstance(n.op, ast.Invert): return ~v
        if isinstance(n, ast.BinOp):
            a, b = ev(n.left), ev(n.right)
            ops = {ast.BitOr: lambda: a | b, ast.BitAnd: lambda: a & b, ast.BitXor: lambda: a ^ b,
                   ast.LShift: lambda: a << b, ast.RShift: lambda: a >> b, ast.Add: lambda: a + b,
                   ast.Sub: lambda: a - b, ast.Mult: lambda: a * b}
            if type(n.op) in ops:
                return ops[type(n.op)]()
        raise ExprError(f'unsupported construct in {expr!r}')
    return ev(tree)


def to_i32(v):
    """C int conversion (MSVC enum constants / HRESULTs are int): wrap to signed 32-bit."""
    v &= 0xFFFFFFFF
    return v - (1 << 32) if v & 0x80000000 else v


def c_int_literal(v):
    """C spelling of an int value; INT_MIN / LLONG_MIN written as expressions (no out-of-range literal)."""
    if v == -(1 << 31):
        return '(-2147483647 - 1)'
    if v == -(1 << 63):
        return '(-9223372036854775807LL - 1)'
    if v < 0:
        return f'({v})' if v >= -(1 << 31) else f'({v}LL)'
    return f'{v}' if v <= 0x7FFFFFFF else (f'{v}u' if v <= 0xFFFFFFFF else f'{v}ull')


def c3_int_literal(v):
    return f'0x{v:X}' if v > 9 else str(v)


def run(name, generate):
    """CLI: write outputs, or with --check compare them byte-for-byte to the committed files."""
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='fail if committed output differs')
    args = parser.parse_args()
    outputs = generate()
    for path, content in outputs.items():
        data = content.encode('utf-8')
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit(f'generated file differs: {path.relative_to(ROOT).as_posix()} '
                                 f'(run tools/bindings/{name}.py)')
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    print(f'{name} bindings {"verified" if args.check else "generated"} ({len(outputs)} files)')
