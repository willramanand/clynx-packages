# Rhift

Shared GPU RHI (D3D12 + Vulkan 1.3) over a C ABI for Ptah + ProjectVortex. Implementation C3, no stdlib (`--use-stdlib=no`).
Planning: `ROADMAP.md` + `STATE.md`. Requirements: `docs/architecture/rhift-requirements.md`.

- Compiler: `tools/c3c.ps1` (pinned 0.8.5_1; PATH `c3c` is 0.7.10, never use it).
- No `std::` / `stdx::` in `src/`; OS code only via the PAL (`rhift::pal`; OS modules in `src/pal/<os>/`). Gate-checked.
- kernel32 externs generated (`tools/bindings/win32.py`, cl-checked vs SDK); no `extern fn` outside `src/pal/`.
- Never edit `C:/repos/stdx` or `C:/repos/ptah`.
- Bindings (D3D12/DXGI/DComp/Vulkan) generated from hash-pinned inputs, never hand-written vtable slots.
- Gate: `pwsh -NoProfile -File tools/check.ps1`; shaders `tools/check-shaders.ps1`.
- Prototype first (user 2026-11-15): per step, builder merges on gate green + basic tests; no reviewer/verifier,
  no red-proof/mutant rounds. Thorough review + testing = ROADMAP "H Hardening" after prototype works.
  Keep anyway: never delete/write outside repo, user data safe.
- Push to GitHub `willramanand/rhift` (private, MIT) after every merged step (user 2026-11-15). No CI yet.
