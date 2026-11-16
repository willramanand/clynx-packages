# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity. 0.2c Linux = 2nd lane after 0.3.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings (gate 17/17; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: 0.2c Linux (C:/repos/rhift-wt/m0-02c), M1 1.1 (C:/repos/rhift-wt/m1-11).
Next lanes: M1 per `docs/architecture/m1-d3d12-t0.md` build order: 1.1 → 1.2 → 1.5a → 1.7 → 1.8+1.9 → 1.11 → 1.10 → 1.7b; S → S5 on demand (lane free for 0.2c)

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
