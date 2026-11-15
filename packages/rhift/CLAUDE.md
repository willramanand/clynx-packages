# Rhift

Shared GPU RHI (D3D12 + Vulkan 1.3) over a C ABI for Ptah + ProjectVortex. Implementation C3 on stdx.
Planning: `ROADMAP.md` + `STATE.md`. Requirements: `docs/architecture/rhift-requirements.md`.

- Compiler: `tools/c3c.ps1` (pinned 0.8.5_1; PATH `c3c` is 0.7.10, never use it).
- stdx: pinned commit in `dependencies.json`; only `try_*` / fault-returning calls on ABI paths; no `mem::lifetime`.
- Never edit `C:/repos/stdx` or `C:/repos/ptah`; stdx gaps → ROADMAP "stdx triggers".
- Bindings (D3D12/DXGI/DComp/Vulkan) generated from hash-pinned inputs, never hand-written vtable slots.
- Gate: `pwsh -NoProfile -File tools/check.ps1` (clean clone: `tools/fetch-deps.ps1` first).
- Prototype first (user 2026-11-15): per step, builder merges on gate green + basic tests; no reviewer/verifier,
  no red-proof/mutant rounds. Thorough review + testing = ROADMAP "H Hardening" after prototype works.
  Keep anyway: never delete/write outside repo, user data safe.
