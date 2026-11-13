"""Render a fixed-scope planning estimate; never infer full API qualification."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def report():
    ledger = json.loads((ROOT/'docs/port-progress.json').read_text(encoding='utf-8'))
    domains = ledger['domains']
    milestones = [m for d in domains for m in d['milestones']]
    if len(milestones) != 100 or len({m['id'] for m in milestones}) != 100:
        raise ValueError('Baseline must retain 100 unique scored milestones; version scope changes explicitly')
    for m in milestones:
        if m['earned'] and not m['evidence']:
            raise ValueError(f"Missing evidence: {m['id']}")
        for evidence in m['evidence']:
            if not (ROOT/evidence).is_file():
                raise ValueError(f'Missing evidence file: {evidence}')
    earned = sum(m['earned'] for m in milestones)
    windows = [m for d in domains if d['id'] not in ('MAC', 'LINUX') for m in d['milestones']]
    windows_earned = sum(m['earned'] for m in windows)
    lines = ['# GPUI core progress estimate', '',
             f"Baseline {ledger['baseline_version']}, {ledger['as_of']}.", '',
             f'**Overall estimate: {earned}%** ({earned}/100 capability milestones).',
             f'**Windows-core estimate: {windows_earned/len(windows)*100:.0f}%** ({windows_earned}/{len(windows)} milestones).', '',
             'These are planning estimates from a fixed scope-grouped checklist, not audited',
             'exported-symbol coverage, engineering-hours completion or release readiness.',
             'The weights are a reporting convention. Full completion still requires the',
             'transitive API/scope closure audit and all required execution/qualification.', '',
             'The future C API/bundle compiler/VM/QuickJS/backdrop-blur product work is tracked',
             'separately and does not inflate this GPUI-port percentage.', '',
             '| Capability area | Earned / planned |', '|---|---|']
    for d in domains:
        lines.append(f"| {d['name']} | {sum(m['earned'] for m in d['milestones'])} / {len(d['milestones'])} |")
    lines += ['', ledger['qualification'], '',
              'Details and evidence: [ledger](port-progress.json). Latest product scope:',
              '[product direction](product-direction.md). Baseline changes require an explicit',
              'version/rescore; completion must not be manufactured by dropping missing work.', '']
    (ROOT/'docs/port-progress.md').write_text('\n'.join(lines), encoding='utf-8', newline='\n')
    return earned, windows_earned, len(windows)


if __name__ == '__main__':
    overall, earned, total = report()
    print('Ledger status: ' + json.loads((ROOT/'docs/port-progress.json').read_text(encoding='utf-8'))['status'])
    print(f'GPUI core planning estimate: {overall}% overall; {earned/total*100:.0f}% Windows ({earned}/{total}); qualification pending')
