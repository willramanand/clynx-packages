# Rhift status

Current: M0 started 2026-11-15. Repo + docs committed. No code yet.
Next: 0.1 feasibility slice (`docs/architecture/m0-foundation.md` §Step 0.1). Builder in worktree.
Fail of any 0.1 probe → stop, ask user (C shims vs direct C3, M0-OC1).
Toolchain: `$env:C3C='C:/workspace/veyra-reset-inputs/c3/c3c.exe'` (0.8.5_1); PATH c3c 0.7.10 = wrong.
stdx: `C:/repos/stdx` tag `0.2.0-pre.1` = `e85c4ee5`; never edit stdx/Ptah from here.
Constraint: max one subagent at a time (serial builder → reviewer → verifier).
