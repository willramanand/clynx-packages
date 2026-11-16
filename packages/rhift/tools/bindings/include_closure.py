"""Include closure of a compile against the pinned Vulkan SDK (H.2c): every header the compiler actually opened under
the SDK root must be a dependencies.json `vulkan_sdk.headers` pin with the pinned sha256.

The layout checks add `<SDK>/Include` to the include path, so a file planted there (e.g. `Include/stdint.h`) would
shadow a system header in the check without touching any pinned file. The compiler's own record of what it opened is
the ground truth: cl `/showIncludes` ("Note: including file: <path>") on Windows, a gcc `-MD` / `-M` dependency file
on Linux. Headers outside the SDK root (compiler / Windows SDK / libc) are not this check's business, except a
`vulkan/` or `vk_video/` header from anywhere else (a distro copy picked up for a header the SDK root lacks) -> red.
H.3h: the gates compile against a snapshot of exactly the pinned headers and run this over it (sdk_snapshot.py).

Usage: python -I include_closure.py --root <SDK root> --format msvc|make <compiler output or .d file>
Exit 0 + "include_closure: N SDK headers opened, all pinned" or a SystemExit naming each unpinned / changed file.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from gen_common import DEPS  # noqa: E402

VULKAN_DIRS = ('vulkan', 'vk_video')  # header dirs only the pinned SDK may supply
MSVC_NOTE = re.compile(r'^Note: including file:\s*(.+?)\s*$')


def parse_msvc(text):
    """cl /showIncludes lines (English cl; the gate's MSVC). Other lines (diagnostics, the source name) are skipped."""
    return [m.group(1) for line in text.splitlines() if (m := MSVC_NOTE.match(line))]


def parse_make(text):
    """gcc dependency file: `target: dep dep \\` continuation lines; `\\ ` is an escaped space."""
    body = text.replace('\\\n', ' ').replace('\\\r\n', ' ')
    out = []
    for rule in body.splitlines():
        if ':' not in rule:
            continue
        deps = rule.split(':', 1)[1]  # Linux (gcc) only: POSIX target names, no drive letters
        for tok in re.split(r'(?<!\\)\s+', deps.strip()):
            if tok:
                out.append(tok.replace('\\ ', ' '))
    return out


def norm(path):
    """Lexical (abspath, not realpath): cl / gcc report paths composed from the -I argument, and a symlink /
    junction under the SDK root that points elsewhere must still count as under the root (realpath would resolve it
    out of the check). Content is hashed through the path, links followed."""
    return os.path.normcase(os.path.abspath(path))


def closure(paths, root, pins):
    """Returns (sdk_rels_opened, problems). `pins` = {rel posix path: sha256}."""
    root_n = norm(root)
    pin_by_norm = {norm(Path(root) / rel): rel for rel in pins}
    opened, problems = [], []
    for p in dict.fromkeys(paths):
        n = norm(p)
        if n != root_n and not n.startswith(root_n.rstrip(os.sep) + os.sep):
            # H.3h: a Vulkan header the SDK root lacks would resolve to a system copy (/usr/include/vulkan) unseen.
            if os.path.basename(os.path.dirname(n)) in VULKAN_DIRS:
                problems.append(f'Vulkan header opened outside the SDK root: {p}')
            continue
        rel = pin_by_norm.get(n)
        if rel is None:
            problems.append(f'unpinned file under the SDK root opened: {p}')
            continue
        digest = hashlib.sha256(Path(p).read_bytes()).hexdigest()
        if digest != pins[rel]:
            problems.append(f'pinned file changed: {rel} sha256 {digest} (pin {pins[rel]})')
            continue
        opened.append(rel)
    return opened, problems


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', required=True, help='SDK root the compile used (VULKAN_SDK or the pinned root)')
    ap.add_argument('--format', choices=('msvc', 'make'), required=True)
    ap.add_argument('deps', help='cl /showIncludes output or gcc dependency file')
    args = ap.parse_args(argv)
    text = Path(args.deps).read_text(encoding='utf-8', errors='replace')
    paths = parse_msvc(text) if args.format == 'msvc' else parse_make(text)
    pins = {k: v for k, v in DEPS['vulkan_sdk']['headers'].items() if k.startswith('Include/')}
    opened, problems = closure(paths, args.root, pins)
    if problems:
        raise SystemExit('include_closure: ' + '; '.join(problems))
    # The compile must have gone through the SDK at all (a parser that reads nothing must not pass).
    if 'Include/vulkan/vulkan_core.h' not in opened:
        raise SystemExit(f'include_closure: vulkan_core.h not among {len(paths)} parsed includes '
                         f'(output not understood or wrong --root)')
    print(f'include_closure: {len(opened)} SDK headers opened, all pinned ({len(paths)} includes in all)')


if __name__ == '__main__':
    main()
