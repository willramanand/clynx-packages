# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings, 0.2c Linux, M1 1.1P, 1.2P, VK-1.1, VK-1.1b, VK-1.2, 1.5a P, VK-1.5a, 1.7P, VK-1.7, 1.8P+1.9P, 1.11P goldens, 1.10P present + demo (`tools/demo.ps1`), VK-1.8 (triangle + goldens on both backends), VK-1.10 Vulkan present (`tools/demo.ps1 -Backend vulkan`), 1.7b bind groups (textured golden, 4 goldens) → prototype V done (gate 20/20 ~40 s incl. WSL suite + WARP GPU; `-Hardware` = RTX 5090; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: H.1 fixes per docs/architecture/h1-review.md: lane C Vulkan (h1c, C7/C8 deferred), lane B D3D12 (h1b). Merged: lane A (A5 deferred), lane D (gate 24 steps, floors in tools/floors.json). Queued after A merges: lane B D3D12 (B1-B8) (C7/B4 touch core swapchain lock). Then fresh verifier on fixes. Merged: 2.4h, 2.4g, H0b, 2.4a, 2.4b, 2.4c, 2.4d, 2.4e, 2.4f, Linux layer fix, H0c, H0d, H0e, H0f. User morning: H0d demo commands (h0 doc "H0d P"). Plan: docs/architecture/h0-defaults-and-2.4-abi.md "Steps" (D1-D8 defaults accepted 2026-11-16). Order 2.4a-h → H0b-e → H.1-H.3.
Next: H.1 fixes, then H.2, H.3. User 2026-11-16: take sensible ABI defaults (judge by host DX), no stop before H.1; park only real blockers. 2nd lane free (S5 on demand).

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
