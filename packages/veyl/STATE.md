# Ptah status (handoff 2026-11-13)
Lanes: max 2 sub-agents (AGENTS.md). Briefs cite docs/builder-checklist.md; written-down steps -> builder-sonnet.
Done: E-R rename on master (tools/rename-ptah.py; --check residual 0). Merged: fw/c1, fw/bi2, rhi/r11, os-shell doc, 1.5H (c7ab54f).
In flight (output: %TEMP%/claude/919e84c9d78bdf7d/a61c0310-11e6-4eb0-bbb4-e8237aac0962/tasks/<id>.output):
- FW-C2 fw/c2 @ fbedb8a built (gates green, 15/16 red proofs). Review FAIL (4 should + 3 nits: contains O(n·m) fold, >/>= red test,
  2 normative doc lines, fail-closed depth guard, fuzz dump). Builder a109df77860b84c79 fixing -> then fresh verifier. Must match the
  normative cost list in framework-language.md §Clarifications (BI3 edits it) -> merge-tree that doc vs fw/bi3.
- 1.5H wt C:/repos/gpui-c3-wt/15h @ b2ff0a6: master 618ac5a merged (retained.rs conflict -> ours, ABI v5). First
  gate run failed only on stale pre-rename credential check (fixed by the merge); gates rerunning. After merge: tick 1.5H in ROADMAP.
- BI3 fw/bi3 @ a8d0e43 (wt C:/repos/gpui-c3-wt/bi3): security verifier ad5f54ae7f3834a05 running (session 2). Checks: rerun tests/tools (265, builder skipped it); check fuzz hashes match checked vs unchecked builds (they
  changed due to the want_* perturbation); confirm red proofs for UI5140/5149/5154 + CodeBuilder overflow.
Next free slot (after the BI3 verifier): builder-sonnet "tooling speed" slice. It covers:
(a) tools/gates-for-diff.py: changed paths -> gate list. framework/** -> bundle+vocab+layers; src/,native/ ->
check.ps1; docs only -> roadmap-progress --check + diff --check. Print the commands; --run executes them.
(b) Gate scripts print a summary line + failures only (-Verbose for the full output).
(c) Shared cargo target: tools/build/*.ps1 set CARGO_TARGET_DIR=.local/cargo-target/<crate> on the workspace path
(today it is <wt>/build/<crate>-native, so each worktree rebuilds crates.io deps). Keep the captured-source path as is.
Risk: two worktrees can overwrite each other's DLL in the shared dir. Copy the outputs while holding cargo's lock,
or share only deps. Measure the cold vs warm rebuild time first.
Merge order: bi3 -> fwc2. Push after each merge with green gates.
Next after: E-SB-L4a, E-A1 (+ os-shell R-3 host-loop hooks), E-SB-A, R1.2 (Slang migration incl. texel type).
Gates: tools/check.ps1, check-framework(-bundle).ps1 -Fast, gen-fw-vocab.py --check, check-layers.py,
`python -m unittest discover -s tests/tools` (no -I), check-shaders.ps1, roadmap-progress.py --check.
Heavy gates via tools/with-gate-lock.ps1 -Run '<cmd>'.
Later: rename folder to C:/repos/ptah + copy memory dir when no lanes are running. Cleanup: gpui-c3-wt/0a, 0c dirs.
Gotchas: unlink the .local junction before `git worktree remove`; autocrlf -> eol=lf for byte-compared files;
EOL-only diffs after a merge -> `git checkout --`, never --renormalize.
