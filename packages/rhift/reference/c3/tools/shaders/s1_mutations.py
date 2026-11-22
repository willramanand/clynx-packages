"""RQ-13 S1 security table walk (H.2c item 1): every mitigation row names tests that exist, and one mutation of
the mitigating code turns its named test red.

Run: python -I tools/shaders/s1_mutations.py  (exit 0 = every row checked; prints a markdown table)

Never edits the checkout: copies tools/shaders + tests/shaders + dependencies.json into a temp tree (tests find
ROOT from __file__, so the copy is self-contained), applies one mutation at a time there, runs only the named test.
A row is red only if the test ran (not skipped) and reported FAIL / ERROR for that test; an import error or a
skip is not red. The unmutated copy must pass every named test first. A mutation whose text no longer occurs
exactly once is a script error (the code moved: update the row), never a silent pass.
"""
from __future__ import annotations

import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / 'docs' / 'architecture' / 'rq13-shader-tool.md'
FETCH = 'tools/shaders/rhift_shaders/fetch.py'
TC = 'tools/shaders/rhift_shaders/toolchain.py'

# (row, file, old text, new text, test). One mutation per S1 table row (rq13-shader-tool.md §S1 security review).
ROWS = [
    ('own empty download dir; cache only as sole verified entry', FETCH,
     '[p.name for p in folder.iterdir()] == [archive.name]', 'archive.name in [p.name for p in folder.iterdir()]',
     'test_valid_cache_with_stray_file_is_wiped'),
    ('https only, each redirect hop', FETCH,
     "if not newurl.startswith('https://'):", 'if False:', 'test_redirect_hop_to_http_refused_before_follow'),
    ('stream capped at pinned size', FETCH,
     '            if written > size:', '            if False:', 'test_download_stream_longer_than_pin_rejected'),
    ('size + sha256 before parsing', FETCH,
     "if digest.hexdigest() != dep['sha256']:", 'if False:', 'test_tampered_archive_rejected'),
    ('every entry name validated', TC,
     "or path.startswith('/') or ':' in path:", "or path.startswith('/'):", 'test_each_unsafe_name_rejected'),
    ('symlink entry red', FETCH, 'if is_symlink(info):', 'if False:', 'test_symlink_entry_rejected'),
    ('duplicates red (case-folded)', FETCH,
     "key = path.rstrip('/').casefold()", "key = path.rstrip('/')", 'test_case_duplicate_rejected'),
    ('allowlist extract', FETCH,
     "return any(path == item or (item.endswith('/') and path.startswith(item)) for item in notices)",
     'return True', 'test_happy_path_allowlist_only'),
    ('per-file sha256', FETCH, 'if digest != bins[path]:', 'if False:', 'test_tampered_binary_rejected'),
    ('caps (streamed, lying header)', FETCH,
     '            if written > limit:', '            if False:', 'test_stream_longer_than_declared_size_capped'),
    ('corrupt zip data -> FetchError', FETCH,
     'zipfile.LargeZipFile, zlib.error, EOFError', 'zipfile.LargeZipFile, EOFError',
     'test_corrupt_archive_data_is_fetch_error'),
    ('staging renamed last; .old restored', FETCH,
     '                old.rename(dest)', '                pass', 'test_swap_fails_on_staging_rename_restores_dest'),
    ('verify-tools red on extra file', TC,
     'extra = sorted(files - expected)', 'extra = []', 'test_planted_extra_file_is_red'),
    ('no op through a link at any component', TC,
     '        if is_link(current):', '        if current == target and is_link(current):',
     'test_junction_at_any_parent_never_followed_by_fetch'),
    ('pins validated (https url)', TC,
     "or not dep['url'].startswith('https://'):", ':', 'test_bad_pins_rejected'),
]


def run_test(tree: Path, test: str) -> tuple[str, str]:
    """('ok' | 'red' | 'skip' | 'none', output) for one test name in the copied tests/shaders."""
    tests = tree / 'tests' / 'shaders'
    result = subprocess.run([sys.executable, '-I', '-m', 'unittest', 'discover', '-v', '-s', str(tests), '-t',
                             str(tests), '-k', test], capture_output=True, text=True, timeout=600)
    out = result.stdout + result.stderr
    ran = re.search(r'(?m)^Ran (\d+) tests? in ', out)
    if not ran or int(ran.group(1)) == 0:
        return 'none', out
    if re.search(rf'(?m)^{re.escape(test)} .*\.\.\. skipped', out):
        return 'skip', out
    if re.search(rf'(?m)^(FAIL|ERROR): {re.escape(test)} ', out):
        return ('red' if result.returncode else 'none'), out
    if result.returncode == 0 and re.search(r'(?m)^OK', out):
        return 'ok', out
    return 'none', out


def doc_tests() -> list[str]:
    """Every backticked test_* name in the §S1 table (`..._shorter_...` style abbreviations skipped)."""
    text = DOC.read_text(encoding='utf-8')
    start = text.index('### S1 security review')
    end = text.find('\n### ', start + 1)
    table = text[start:end if end >= 0 else len(text)]  # the S1 section only (H.2c verify tables follow)
    return sorted(set(re.findall(r'`(test_\w+)`', table)))


def main() -> int:
    source = (ROOT / 'tests' / 'shaders' / 'test_fetch.py').read_text(encoding='utf-8')
    missing = [name for name in doc_tests() if f'def {name}(' not in source]
    for cls in ('VerifyTools', 'Pins', 'Cli'):
        if f'class {cls}(' not in source:
            missing.append(cls)
    print(f'S1 table names: {len(doc_tests())} tests + VerifyTools / Pins / Cli; missing {missing}')
    failures = list(missing)
    with tempfile.TemporaryDirectory() as temp:
        tree = Path(temp)
        for rel in ('tools/shaders', 'tests/shaders'):
            shutil.copytree(ROOT / rel, tree / rel, ignore=shutil.ignore_patterns('__pycache__'))
        shutil.copy2(ROOT / 'dependencies.json', tree / 'dependencies.json')
        print('| Row | Test | Mutation | Unmutated | Mutated |')
        print('|---|---|---|---|---|')
        for row, rel, old, new, test in ROWS:
            path = tree / rel
            text = path.read_text(encoding='utf-8')
            if text.count(old) != 1:
                failures.append(f'{row}: mutation text occurs {text.count(old)} times in {rel}')
                continue
            base, _ = run_test(tree, test)
            path.write_text(text.replace(old, new), encoding='utf-8', newline='')
            try:
                mutated, out = run_test(tree, test)
            finally:
                path.write_text(text, encoding='utf-8', newline='')
            print(f'| {row} | `{test}` | `{old.strip()}` -> `{new.strip()}` | {base} | {mutated} |')
            if base != 'ok' or mutated != 'red':
                failures.append(f'{row}: unmutated {base}, mutated {mutated}')
                if mutated != 'red':
                    print(out[-2000:])
    if failures:
        print('FAIL S1 walk:\n  ' + '\n  '.join(failures))
        return 1
    print(f'PASS S1 walk: {len(ROWS)} rows, each test green unmutated and red mutated')
    return 0


if __name__ == '__main__':
    sys.exit(main())
