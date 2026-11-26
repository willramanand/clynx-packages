# Ptah status (handoff 2026-11-15, paused: no agents running)
Lanes: max 2 sub-agents (AGENTS.md). Briefs cite docs/builder-checklist.md; written-down steps -> builder-sonnet.
Done this session (pushed): A11Y-N N1 (a11y-dump/1); ROADMAP E6 polish perf + size (P0-P5); RHI moved to separate
project "Rhift" for Ptah + ProjectVortex (E-RHI-REQ draft docs/architecture/rhi-requirements.md incl. RQ-13 Slang
toolchain; E-RHI1/1b now non-gate; Vortex adopts Rhift, user 2026-11-15).
Next (resume both lanes):
- Lane A 1.5H3 step 1 DONE on branch perf/15h3 (wt C:/repos/ptah-wt/15h3, head ad18688, unmerged). Next: reviewer
  high (renderer) on `git diff master...perf/15h3` -> merge -> step 2 stable buffer (builder-sonnet).
  Lead call for review: one phase reran 13% > 10% (dx12 boxes1000 paint ~0.15 ms); frame totals <= 4.9%.
  Default: accept (sub-ms phase), record in results JSON note. Harness = 25 sampled frames (doc: 5), P-core pin, waits
  CPU < 12%. Step 7 must rerun baseline in its own quiet session.
  New finding -> follow-up item: 8192 boxes add ~1.1 GB private (~135 KB/node), not Scene; owner unknown. Labels
  ~173 MiB heap/frame (2.7 MiB/label), above doc's 1 MiB estimate.
  gates-for-diff doesn't map tools/check-scene-capacity.ps1 / docs/scene-capacity-results.json -> full check.ps1.
- Lane B A11Y-N3 WIP on branch a11y/n3 (wt C:/repos/ptah-wt/a11y-n3, head d1f8d70). Source compiles; focused run
  panics INVALID_ELEMENT at tests/unit/accessibility_builtins.c3:120 (`scene(f,click)!!` in activation fixture;
  suspect absolute button chain or occluding overlay). Left: fix fixture, run remaining sections (scroll, window
  ClickMode, native), red proofs for each guard, merge-tree + check.ps1 + full runner, squash WIP bodies.
  Helpers (untracked): wt .wip/focused.ps1 (-Fast; run under with-gate-lock), .wip/rep.py (EOL-safe replace; src
  CRLF, new tests LF). Resume = fresh builder with this list (old agent context gone).
  Then N4 rows. N2 waits for 1.5H3 (tree.c3).
Serial after 1.5H3 (share stable_buffer/tree/storage/cache): 1.5H2 (node-storage.md), GAP-S (api-gaps-w15.md
2-5), 2A (text-style-cascade.md; check W1.5B prerequisite first). E-SB-A SB1-3/5-6 (SB1 touches renderer.c3,
SB3 process_memory.c -> not beside 1.5H3). After E1: E-A1 (+ os-shell R-3).
Open (user): rename rhi-requirements.md -> rhift-requirements.md? (offered, no answer).
Follow-up (non-blocking): changed tools/check-<x>.ps1 should map to running <x> itself (now only unittest+layers).
Gates: tools/check.ps1, check-framework(-bundle).ps1 -Fast, gen-fw-vocab.py --check, check-layers.py,
`python -m unittest discover -s tests/tools` (no -I), check-shaders.ps1, roadmap-progress.py --check.
`python -I tools/gates-for-diff.py [--base REF] --run` picks + runs gates; it locks itself -> never wrap it in
with-gate-lock (nested lock deadlocks). Other heavy gates via tools/with-gate-lock.ps1 -Run '<cmd>'. Lock waits
7-30 min when both lanes busy; don't wrap locked runs in short timeouts.
Push after each merge with green gates.
Gotchas: unlink the .local junction before `git worktree remove`; autocrlf -> eol=lf for byte-compared files
(tests/goldens/** already eol=lf); EOL-only diffs after a merge -> `git checkout --`, never --renormalize.
