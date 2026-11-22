#!/usr/bin/env python3
"""rhift-shaders: offline shader toolchain CLI (RQ-13). Run as `python -I tools/shaders/rhift-shaders.py <cmd>`.

Commands:
  fetch         install the pinned tools (dependencies.json slang / dxc / spirv_tools) into .local/toolchain/
  verify-tools  red unless every tool dir holds exactly the pinned files with matching sha256
  compile       build a shaders.json manifest -> DXIL + SPIR-V blobs + lock beside it (--check: compare only)
Build-time only; nothing here is shipped.
"""
from __future__ import annotations

import argparse
import sys
import zipfile
import zlib
from pathlib import Path

# python -I leaves the script dir off sys.path; add only this dir (never the cwd) so the package imports.
sys.path.insert(0, str(Path(__file__).resolve().parent))

from rhift_shaders import ToolchainError  # noqa: E402
from rhift_shaders import compile as compile_mod  # noqa: E402
from rhift_shaders import fetch as fetch_mod  # noqa: E402
from rhift_shaders import toolchain as tc  # noqa: E402


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog='rhift-shaders', description=__doc__.splitlines()[0])
    parser.add_argument('--root', type=Path, default=tc.default_root(),
                        help='dir that holds .local/toolchain (default: the Rhift repo root)')
    parser.add_argument('--deps', type=Path, default=None, help='pins file (default: <root>/dependencies.json)')
    sub = parser.add_subparsers(dest='command', required=True)
    fetch_cmd = sub.add_parser('fetch', help='install the pinned shader tools')
    fetch_cmd.add_argument('--archive', action='append', default=[], metavar='NAME=PATH',
                           help='use an already downloaded archive (still size + sha256 checked)')
    fetch_cmd.add_argument('--only', action='append', choices=tc.NAMES, default=[], help='fetch only this tool')
    sub.add_parser('verify-tools', help='check installed tool dirs against the pins')
    compile_cmd = sub.add_parser('compile', help='compile a shader manifest (verifies the tools first)')
    compile_cmd.add_argument('manifest', type=Path, help='path to shaders.json')
    compile_cmd.add_argument('--check', action='store_true',
                             help='rebuild out of tree and byte-compare the outputs + lock beside the manifest')
    args = parser.parse_args(argv)
    deps = args.deps if args.deps is not None else args.root / 'dependencies.json'
    try:
        if args.command == 'fetch':
            overrides = {}
            for item in args.archive:
                name, sep, path = item.partition('=')
                if not sep or name not in tc.NAMES:
                    parser.error(f'--archive expects one of {tc.NAMES}=PATH')
                overrides[name] = Path(path)
            names = tuple(args.only) or tc.NAMES
            fetch_mod.fetch_all(args.root, tc.load_pins(deps, names), overrides)
        elif args.command == 'compile':
            if args.check:
                problems = compile_mod.check(args.manifest, args.root, deps)
                for problem in problems:
                    print(f'rhift-shaders compile --check: {problem}', file=sys.stderr)
                if problems:
                    return 1
                print(f'rhift-shaders compile --check: {args.manifest} ok')
            else:
                files = compile_mod.build(args.manifest, args.root, deps)
                compile_mod.write(args.manifest, files)
                print(f'rhift-shaders compile: wrote {len(files)} files beside {args.manifest}')
        else:
            chain = tc.verify_tools(args.root, deps)
            for name, tool in chain.tools.items():
                print(f'{name} {tool.version}: ok ({len(tool.files)} files) at {tool.dir}')
    except (ToolchainError, OSError, zipfile.BadZipFile, zlib.error, EOFError) as error:
        print(f'rhift-shaders {args.command}: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
