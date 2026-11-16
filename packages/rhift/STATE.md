# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings, 0.2c Linux, M1 1.1P, 1.2P, VK-1.1, VK-1.1b, VK-1.2, 1.5a P, VK-1.5a, 1.7P, VK-1.7, 1.8P+1.9P, 1.11P goldens, 1.10P present + demo (`tools/demo.ps1`), VK-1.8 (triangle + goldens on both backends), VK-1.10 Vulkan present (`tools/demo.ps1 -Backend vulkan`), 1.7b bind groups (textured golden, 4 goldens) → prototype V done (gate 20/20 ~40 s incl. WSL suite + WARP GPU; `-Hardware` = RTX 5090; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: H.2 per docs/architecture/h2-plan.md (triage + steps H.2a-f, OC1-OC11 defaults taken). Lane 2: H.2c supply chain + gate verify (wt h2c, items 1-9; item 10 nostd after A5 = now). Merged: H.2a (verifier PASS; Vulkan hw pin test → M2 2.1 since TEST_HOLD+present invalid on Vulkan; rhift.h lifetime text in h2-plan H.2a notes → H.2b). Merged H.2b (3rd verifier PASS; status block, viewport cap, clear rules, bit-31 test flags). Lane 1 next: H.2e. Merged H.2c (verifier PASS; WSLg present race = harness, fixed via win_settle; SDK include closure). Merged H.2d (verifier PASS). Merged H.2f (reviewer PASS; capacity rhift.h text in h2-plan H.2f notes -> route after H.2e merges). Lane 2 done. Lane 2 after H.2c: H.2d (after H.2a) → H.2f.
Done: H.1 (all lanes A-D + A5 merged, verifier PASS each; h1-review.md). 2.4a-h, H0b-f merged. User morning: H0d demo commands (h0 doc "H0d P").
Next: H.2 steps, then H.3 (fuzz + security review), then M2. User 2026-11-16: sensible ABI defaults (host DX), park only real blockers.

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
