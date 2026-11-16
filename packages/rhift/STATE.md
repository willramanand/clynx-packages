# Rhift status

Mode: prototype first (user 2026-11-15). Builder → gate green → merge. No reviewer/verifier until ROADMAP "H Hardening".
Order: 0.3 → M1 D3D12 triangle + golden → V Vulkan triangle → H Hardening → M2 parity.
Merged: 0.1, 0.2, 0.2b, 0.3 ABI core, 0.4 bindings, 0.2c Linux, M1 1.1P, 1.2P, VK-1.1, VK-1.1b, VK-1.2, 1.5a P, VK-1.5a, 1.7P, VK-1.7, 1.8P+1.9P, 1.11P goldens, 1.10P present + demo (`tools/demo.ps1`), VK-1.8 (triangle + goldens on both backends), VK-1.10 Vulkan present (`tools/demo.ps1 -Backend vulkan`), 1.7b bind groups (textured golden, 4 goldens) → prototype V done (gate 20/20 ~40 s incl. WSL suite + WARP GPU; `-Hardware` = RTX 5090; C11 host 118 checks static + DLL), S1-S4 (shader fetch, compile + lock, reflection → layouts, host code; `tools/check-shaders.ps1` 141 tests).
In flight: H.2 close per docs/architecture/h2-plan.md. H.2a-f all merged (H.2e verifier PASS, gate -Hardware 26/26 950 s; default gate now subset sweep, -Sweep/-Hardware full). Close work: (1) fix H.2e verifier #2 queue.c3 drain_poll non-OK/non-LOST query status -> keep polling to deadline / TIMEOUT ERROR path (never free early); (2) sweep oracle alloc_sweep.h: every live-object line "0 leaked", fail on debug-layer "deleted prior to executing" msg; (3) never-abort.md re-cite guard lines; (4) route H.2f capacity text (h2-plan H.2f notes) into rhift.h; (5) phase-end gates + security review + reviewer high; (6) roadmap edits (delete b/d rows, sub-bullets 1.3/1.12/1.14/2.1/2.2/M3/S5, new M2 2.5 HDR + 2.6 freeze checkpoint), trim h2-plan.md; tick H.2.
Done: H.1 (all lanes A-D + A5 merged, verifier PASS each; h1-review.md). 2.4a-h, H0b-f merged. User morning: H0d demo commands (h0 doc "H0d P").
Next: H.2 close (above), then H.3 (fuzz + security review), then M2. User 2026-11-16: sensible ABI defaults (host DX), park only real blockers.

Toolchain: `tools/c3c.ps1` (0.8.5_1, hash-checked). c3c bug: lib + absolute `-o` fails → build from output dir.
Lanes: max 2 builders in parallel, each own worktree under C:/repos/rhift-wt/.
