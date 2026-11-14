# Ptah status (handoff 2026-11-13)
Lanes: max 2 sub-agents (AGENTS.md). Briefs cite docs/builder-checklist.md; written-down steps -> builder-sonnet.
Done: E-R rename on master (tools/rename-ptah.py; --check residual 0). Merged: fw/c1, fw/bi2, rhi/r11, os-shell doc, 1.5H (c7ab54f), fw/bi3 (3965479), fw/c2 (82777ca).
In flight (output: %TEMP%/claude/919e84c9d78bdf7d/a61c0310-11e6-4eb0-bbb4-e8237aac0962/tasks/<id>.output):
- E-SB-L4a sb/l4a (wt C:/repos/gpui-c3-wt/l4a): built, gates green, A/B -29.6 MiB GPU (probe), bound 32768 (doc
  said 16384; 256-window need 27649). Reviewer running. After merge: map src/render/wgpu/** -> descriptor_heap in
  gates-for-diff (tools/speed lane).
- Tooling-speed tools/speed @ bc9b85c (wt C:/repos/gpui-c3-wt/speed): review FAIL (blocker: cargo mutex key
  per path spelling, junction bypasses lock; gate-map gaps). Builder a887ec043d8bc204a fixing -> fresh verifier. It covers:
(a) tools/gates-for-diff.py: changed paths -> gate list. framework/** -> bundle+vocab+layers; src/,native/ ->
check.ps1; docs only -> roadmap-progress --check + diff --check. Print the commands; --run executes them.
(b) Gate scripts print a summary line + failures only (-Verbose for the full output).
(c) Shared cargo target: tools/build/*.ps1 set CARGO_TARGET_DIR=.local/cargo-target/<crate> on the workspace path
(today it is <wt>/build/<crate>-native, so each worktree rebuilds crates.io deps). Keep the captured-source path as is.
Risk: two worktrees can overwrite each other's DLL in the shared dir. Copy the outputs while holding cargo's lock,
or share only deps. Measure the cold vs warm rebuild time first.
Push after each merge with green gates.
Next after: E-A1 (+ os-shell R-3 host-loop hooks), E-SB-A, R1.2 (Slang migration incl. texel type).
Gates: tools/check.ps1, check-framework(-bundle).ps1 -Fast, gen-fw-vocab.py --check, check-layers.py,
`python -m unittest discover -s tests/tools` (no -I), check-shaders.ps1, roadmap-progress.py --check.
Heavy gates via tools/with-gate-lock.ps1 -Run '<cmd>'.
Later: rename folder to C:/repos/ptah + copy memory dir when no lanes are running. Cleanup: gpui-c3-wt/0a, 0c dirs.
Gotchas: unlink the .local junction before `git worktree remove`; autocrlf -> eol=lf for byte-compared files;
EOL-only diffs after a merge -> `git checkout --`, never --renormalize.
