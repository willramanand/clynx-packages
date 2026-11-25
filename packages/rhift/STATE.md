# Rhift status

AUTORUN: target G1, started 2026-11-25

## NOW
- Completed **G1.4 D3D12 triangle** (cold reviewer + cold verifier PASS): sealed `SafeCommandList`, `RenderTargetView`, and `SafeFence` (D-C363); D3D12 offscreen golden matches `triangle.pam` (tolerance 0, 0 debug messages) on both WARP and RTX 5090 hardware; HWND flip swapchain demo runs clean on HW + WARP; `sample_common::golden` PAM compare tested.
- Gate green Win + Linux (WSL), dev & release.

## NEXT
- **G1.5 Vulkan triangle (Win + Linux)**: `docs/architecture/rhift-design.md` §9; `ROADMAP.md` G1.5; `bindings/vulkan/src/{win32,linux}.cx`; `shaders/out/triangle_{vs,ps}.spv`.
- Gate: dynamic `vulkan-1.dll` / `libvulkan.so.1` loader (no import lib), Vulkan 1.3 dynamic rendering + sync2 + `shaderDrawParameters`, negative-height viewport matching D3D12 y-up/CW winding, offscreen golden matching `triangle.pam` (tolerance 0) on Windows RTX 5090 + Linux WSL lavapipe, `VK_LAYER_KHRONOS_validation` + sync validation clean, Win32 + xcb swapchain window demo builds + runs.

## User review
- None yet.

## Friction
- Count: 10 (`docs/crux-friction.md`: F-001..F-003, F-010 `minor`; F-004..F-009 `ugly`).
