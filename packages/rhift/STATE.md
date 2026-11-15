# Rhift status

Current: M0. 0.1 feasibility merged (daddd8f): pure C3 → C ABI link, D3D12 WARP, Vulkan 1.3 all green;
M0-OC1 decided = direct C3 + generated bindings (no C shims). Evidence: `docs/architecture/m0-foundation.md` §Impl notes 0.1.
Runner: `pwsh -NoProfile -File probes/feasibility/run.ps1` (5/5).
Next: 0.2 repo build + gate (m0-foundation.md §Step 0.2 + ROADMAP 0.2 sub-items: SDK pins → dependencies.json,
dbghelp import, /EXPORT re-export, C3-host link test). Builder in worktree.
User review open: dbghelp.dll load-time import vs B5; static host re-exports rhift_get_api; CI software Vulkan (M0-OC4).
Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
stdx: `C:/repos/stdx` tag `0.2.0-pre.1` = `e85c4ee5`; never edit stdx/Ptah from here.
Constraint: max one subagent at a time (serial builder → reviewer → verifier).
