# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings, 0.2c Linux, M1 1.1P, 1.2P, VK-1.1, VK-1.1b, VK-1.2, 1.5a P, VK-1.5a, 1.7P, VK-1.7, 1.8P+1.9P, 1.11P goldens, VK-1.8 (triangle + goldens on both backends) (gate 20/20 ~40 s incl. WSL suite + WARP GPU; `-Hardware` = RTX 5090; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: lane A M1 1.10P presentation (C:/repos/rhift-wt/m1-110); lane B idle → VK-1.10 present after 1.10 merges. Then H.0 defaults pass (user decides). Merge note: rhift.h conflicts → re-run tools/bindings/abi.py. Builders must stay in own worktree (VK-1.5a builder leaked edits into main checkout; stash kept).
Next lanes: M1 per `docs/architecture/m1-d3d12-t0.md` build order: 1.1 → 1.2 → 1.5a → 1.7 → 1.8+1.9 → 1.11 → 1.10 → 1.7b; 2nd lane free (S5 on demand)

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
