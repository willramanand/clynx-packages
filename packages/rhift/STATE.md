# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity. 0.2c Linux = 2nd lane after 0.3.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core (gate 14/14; C11 host 118 checks static + DLL), S1-S3 (shader fetch, compile + lock, reflection → layouts; `tools/check-shaders.ps1` 124 tests).
In flight: S4 (C:/repos/rhift-wt/s4), 0.4 bindings (C:/repos/rhift-wt/m0-04).
Next lanes: M0 → 0.4, then 0.2c, then M1 1.1; S → S4 host code
(`docs/architecture/rq13-shader-tool.md` §S4).
Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
