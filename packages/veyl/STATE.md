# Ptah status (handoff 2026-11-13)
Lanes: max 2 sub-agents (AGENTS.md). Briefs cite docs/builder-checklist.md; written-down steps -> builder-sonnet.
Done: E-R rename on master (tools/rename-ptah.py; --check residual 0). Merged: fw/c1, fw/bi2, rhi/r11, os-shell doc, 1.5H (c7ab54f), fw/bi3 (3965479), fw/c2 (82777ca), sb/l4a, tools/speed (+fix/gfd-cli-test).
In flight (output: %TEMP%/claude/919e84c9d78bdf7d/a61c0310-11e6-4eb0-bbb4-e8237aac0962/tasks/<id>.output):
  Follow-up (non-blocking): changed tools/check-<x>.ps1 should map to running <x> itself (now only unittest+layers).
Push after each merge with green gates.
User 2026-11-14: (1) nested step boxes + (2) both lanes on E1 (G-F) items next.
In flight: builder-sonnet a25bbbe0d70270fd8 "roadmap steps" (wt C:/repos/gpui-c3-wt/steps, branch docs/steps): roadmap-progress.py counts indented `  - [ ] ID` lines as a
separate `Steps d/t` label (not in Engine/G-F/Framework totals); header line gains it; tests/tools test + red proof.
ROADMAP: nest steps under items with a merged step (ID = item prefix + step): FW-C C1-C8 (framework-language.md
§Steps 1-8; C1 C2 done), FW-BI BI1-BI8 (framework-bundle.md:313; 1-3 done), E-SB-A SB1-SB6 (SB4 done), E-RHI1
R1.1-R1.7 (gpu-rhi.md:326; R1.1 done), E-M M1-M7+M6b (engine-materials.md:204; M2 done). Header rule: nest an
item's steps when its first step merges. Step titles = doc step title, trimmed to 1 line.
E1 overlap: 1.5H2 + 1.5H3 share stable_buffer/tree/storage -> serial. GAP-S, 2A also edit tree.c3/cache. A11Y-N = tree.c3 commit hook only.
Lane A: builder a6d36faff41127a6f 1.5H3 (wt gpui-c3-wt/15h3, perf/15h3; reviewer high). Lane B: A11Y-N after steps merge. Then 1.5H2, GAP-S, 2A serial. Items: 1.5H2 NodeData slimming (node-storage.md), 1.5H3 Scene
capacity (scene-capacity.md), GAP-S state styles (api-gaps-w15.md 2-5), A11Y-N hooks (accessibility.md NOW 1-4),
2A text-style cascade, E-SB-A SB1-SB3/SB5-SB6. After E1: E-A1 (+ os-shell R-3), R1.2.
Gates: tools/check.ps1, check-framework(-bundle).ps1 -Fast, gen-fw-vocab.py --check, check-layers.py,
`python -m unittest discover -s tests/tools` (no -I), check-shaders.ps1, roadmap-progress.py --check.
Heavy gates via tools/with-gate-lock.ps1 -Run '<cmd>'.
Later: rename folder to C:/repos/ptah + copy memory dir when no lanes are running. Cleanup: gpui-c3-wt/0a, 0c dirs.
Gotchas: unlink the .local junction before `git worktree remove`; autocrlf -> eol=lf for byte-compared files;
EOL-only diffs after a merge -> `git checkout --`, never --renormalize.
