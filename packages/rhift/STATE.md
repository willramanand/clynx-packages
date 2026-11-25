# Rhift status

AUTORUN: target G1, started 2026-11-25

## NOW
- Completed **G1.3 Shaders** (cold reviewer PASS after fixes): `shaders/triangle.slang` -> DXIL `sm_6_0` + SPIR-V `1.6` (`spirv-val` vulkan1.3 clean, byte-identical regen), TOCTOU-safe verified tool snapshot in `tools/compile-shaders.py`, `tests/test_compile_shaders.py` (9/9), `rhift_shaders` (`@build::embed` + `ShaderBlob`).
- Gate green Win + Linux (WSL), dev & release.

## NEXT
- **G1.4 D3D12 triangle**: `docs/architecture/rhift-design.md` §9 (L1173-1175); `ROADMAP.md` G1.4; `reference/c3/tests/gpu/golden/triangle.pam`; `reference/c3/tests/c/gpu/golden.c` (L83-92).
- Gate: D3D12 device (WARP + real GPU), queue, fence, root sig, PSO, small safe command-list wrapper (D-C363), offscreen render + readback matching `triangle.pam` (tolerance 0, WARP + hw), D3D12 debug layer 0 errors/warnings, HWND flip swapchain window demo builds + runs.

## User review
- None yet.

## Friction
- Count: 7 (`docs/crux-friction.md`: F-001..F-003 `minor`, F-004..F-007 `ugly`).
