# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings, 0.2c Linux, M1 1.1P, 1.2P, VK-1.1, VK-1.1b, VK-1.2, 1.5a P, VK-1.5a, 1.7P, VK-1.7, 1.8P+1.9P, 1.11P goldens, 1.10P present + demo (`tools/demo.ps1`), VK-1.8 (triangle + goldens on both backends), VK-1.10 Vulkan present (`tools/demo.ps1 -Backend vulkan`), 1.7b bind groups (textured golden, 4 goldens) → prototype V done (gate 20/20 ~40 s incl. WSL suite + WARP GPU; `-Hardware` = RTX 5090; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: H.3 per docs/architecture/h3-plan.md (substeps a-n, lanes A core+fuzz / B backends+tools, OC1-OC12 defaults). W1: lane A H.3a fuzz model gen (round 6 fixes); lane B H.3j Vulkan driver values (verifier), then H.3k (+ contain.ps1 DOS reserved names, verifier S1/N1). H.3i merged 1e11106 (verifier PASS). H.3h merged c70c23a (DK1 + SDK header snapshot, privdir pins). H.2 closed 62b1e80.
Done: H.1 (all lanes A-D + A5 merged, verifier PASS each; h1-review.md). 2.4a-h, H0b-f merged. User morning: H0d demo commands (h0 doc "H0d P").
Next: H.3 (0.5 fuzz harness 1e6 iter on NONE + security review: ABI input, pipeline cache, shader fetch, DK1 + header-swap TOCTOU, driver-value guards, ROADMAP "Deferred to H.3"); then M2 starting 2.0 present-stall research. User 2026-11-16: sensible ABI defaults (host DX), park only real blockers; hardening long by design.

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
