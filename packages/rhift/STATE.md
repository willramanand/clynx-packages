# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity. 0.2c Linux = 2nd lane after 0.3.
Merged: 0.1, 0.2, S1 (shader tool fetch; `tools/check-shaders.ps1` green, 66+ tests).
In flight: 0.2b (no-stdlib + PAL) builder finishing gate containment + isolation-scan fixes → merge on green;
then lead strips stdx refs from ROADMAP (header, 0.3, 1.3, 1.13, 1.14, stdx-triggers section).
Next lanes: M0 → 0.3 ABI core, then 0.2c; S → S2 compile + lock (running)
(`docs/architecture/rq13-shader-tool.md` §S2).
Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
