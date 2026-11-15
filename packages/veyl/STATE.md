# Ptah status (2026-11-15, lanes running)
Lanes: max 2 sub-agents (AGENTS.md). Briefs cite docs/builder-checklist.md; written-down steps -> builder-sonnet.
Done this session: A11Y-N N1 (a11y-dump/1, src/accessibility/dump.c3) merged + pushed; ROADMAP E6 polish perf +
size milestone (P0-P5) added.
Running:
- Lane A: 1.5H3 step 1 baseline (scene-capacity.md §Steps 1), wt C:/repos/ptah-wt/15h3, branch perf/15h3.
  Timing runs under gate lock; other lane runs ALL builds under lock until baseline lands.
  Next: reviewer high (renderer) -> merge -> step 2 stable buffer (builder-sonnet).
- Lane B: A11Y-N N3 builtins + element CLICK (accessibility.md §Steps NOW 3), wt C:/repos/ptah-wt/a11y-n3,
  branch a11y/n3. Next: N4 rows. N2 waits for 1.5H3 (tree.c3 owned by 1.5H3).
- Remove wt C:/repos/ptah-wt/a11y-n1 (unlink .local junction first).
Serial after 1.5H3 (share stable_buffer/tree/storage/cache): 1.5H2 (node-storage.md), GAP-S (api-gaps-w15.md
2-5), 2A (text-style-cascade.md; check W1.5B prerequisite first). E-SB-A SB1-3/5-6 (SB1 touches renderer.c3,
SB3 process_memory.c -> not beside 1.5H3). After E1: E-A1 (+ os-shell R-3).
RHI (user 2026-11-15): built in a separate repo/project (pinned dep, C ABI). Ptah only writes E-RHI-REQ
(rhi-requirements.md: requirements + C ABI contract; research slice, can run in a free lane). No R1.2+ here.
Follow-up (non-blocking): changed tools/check-<x>.ps1 should map to running <x> itself (now only unittest+layers).
Gates: tools/check.ps1, check-framework(-bundle).ps1 -Fast, gen-fw-vocab.py --check, check-layers.py,
`python -m unittest discover -s tests/tools` (no -I), check-shaders.ps1, roadmap-progress.py --check.
`python -I tools/gates-for-diff.py [--base REF] --run` picks + runs gates; it locks itself -> never wrap it in
with-gate-lock (nested lock deadlocks). Other heavy gates via tools/with-gate-lock.ps1 -Run '<cmd>'.
Push after each merge with green gates.
Gotchas: unlink the .local junction before `git worktree remove`; autocrlf -> eol=lf for byte-compared files
(tests/goldens/** already eol=lf); EOL-only diffs after a merge -> `git checkout --`, never --renormalize.
