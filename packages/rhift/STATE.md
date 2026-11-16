# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings, 0.2c Linux, M1 1.1P, 1.2P, VK-1.1, VK-1.1b, VK-1.2, 1.5a P, VK-1.5a, 1.7P, VK-1.7, 1.8P+1.9P, 1.11P goldens, 1.10P present + demo (`tools/demo.ps1`), VK-1.8 (triangle + goldens on both backends), VK-1.10 Vulkan present (`tools/demo.ps1 -Backend vulkan`), 1.7b bind groups (textured golden, 4 goldens) → prototype V done (gate 20/20 ~40 s incl. WSL suite + WARP GPU; `-Hardware` = RTX 5090; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: none. Next: H.0 defaults + 2.4 pre-freeze ABI decision list for user (sources: ROADMAP "Deferred to H", m1 impl notes "open calls taken", m3-t1.md B1-B12, m4-t2.md F-items + reconciliation). No ABI change before user decides. M4 allocator = OffsetAllocator C3 port, option b (m4-t2.md 4.5). Then V done → H.0 + 2.4 decision list (user). M3/M4 planned: docs/architecture/m3-t1.md, m4-t2.md (reconciliation section in m4). Merge note: rhift.h conflicts → re-run tools/bindings/abi.py. Builders stay in own worktree.
Next lanes: after user decisions → H Hardening steps per ROADMAP H, then M2 (incl. 2.4). 2nd lane free (S5 on demand).

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
