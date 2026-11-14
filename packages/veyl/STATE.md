# Ptah status (handoff 2026-11-14, clean stop: no lanes running)
Lanes: max 2 sub-agents (AGENTS.md). Briefs cite docs/builder-checklist.md; written-down steps -> builder-sonnet.
Done: E-R rename. Merged + pushed: fw/c1, fw/bi2, rhi/r11, os-shell doc, 1.5H, fw/bi3, fw/c2, sb/l4a, tools/speed
(+fix/gfd-cli-test), docs/steps (nested step boxes, `Steps d/n` label; grammar in two-track-plan.md §Progress).
Rule: nest an item's steps (two-space `  - [ ] ID`) when its first step merges; item ticks when all steps done.
Next (user 2026-11-14: both lanes on E1 / G-F items):
- Lane A: 1.5H3 Scene capacity (scene-capacity.md §Steps 1-7; step 2 lifts stable_buffer since 1.5H2 not done).
  Builder (Opus), new wt gpui-c3-wt/15h3 branch perf/15h3 + .local junction; reviewer high (renderer).
- Lane B: A11Y-N hooks (accessibility.md NOW 1-4; §File map: only a tree.c3 N2 commit hook overlaps 1.5H3).
- Serial after 1.5H3 (share stable_buffer/tree/storage/cache): 1.5H2 (node-storage.md), GAP-S (api-gaps-w15.md
  2-5), 2A (text-style-cascade.md; check W1.5B prerequisite first). E-SB-A SB1-3/5-6 (SB1 touches renderer.c3,
  SB3 process_memory.c -> not beside 1.5H3).
- After E1: E-A1 (+ os-shell R-3), R1.2.
Follow-up (non-blocking): changed tools/check-<x>.ps1 should map to running <x> itself (now only unittest+layers).
Gates: tools/check.ps1, check-framework(-bundle).ps1 -Fast, gen-fw-vocab.py --check, check-layers.py,
`python -m unittest discover -s tests/tools` (no -I), check-shaders.ps1, roadmap-progress.py --check.
`python tools/gates-for-diff.py` picks gates for a diff. Heavy gates via tools/with-gate-lock.ps1 -Run '<cmd>'.
Push after each merge with green gates.
Later: rename folder to C:/repos/ptah + copy memory dir when no lanes are running (now possible).
Cleanup: gpui-c3-wt/0a, 0c, speed dirs (empty, unregistered; speed gave Permission denied).
Gotchas: unlink the .local junction before `git worktree remove`; autocrlf -> eol=lf for byte-compared files;
EOL-only diffs after a merge -> `git checkout --`, never --renormalize.
