# Rhift status

## NOW
- **G2 COMPLETE** (`G2.1`–`G2.4` merged on `master`): static-dispatch `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), `Instance<B>`/`Device<B>`/`DeviceCore<B>: Share`/`Queue<B>: Transfer`, timelines, `Swapchain<B>` + linear `FrameImage<B>`, `OffsetAllocator`, linear resources + R-G27 pinning, safe `CommandPool`/`CommandList`/`RenderPass`/`ComputePass`, `rhift::graph::FrameGraph` (`ArenaList` closures, RAW culling, transient aliasing), R8 `std::jobs::scope` parallel recording.
- **G3 COMPLETE** (merged on `master`, Windows + WSL Linux dev & `--release` gates green with 0 debug/validation messages):
  - **Shader pipeline + HAL trust boundary**: `shaders/mesh.slang` (DXIL sm_6_0 + SPIR-V 1.6 hash-locked, byte-identical regen); full pre-driver DXBC header/part-table and SPIR-V framing validation aligned across `d3d12.cx`, `vulkan.cx`, `shaders`, and `compile-shaders.py`.
  - **C3 parity suite (`tests/parity_suite.cx`)**: 6 scenarios (clear golden, u16+u32 vertex/index + `d32_float` depth occlusion, CW/CCW culling parity, 5 blend ops + write mask, scissor + `LoadOp.load` + `vertex_offset`/`first_index` + multi-list `CommandBatch`, sub-range buffer copy + negative validation), tolerance=0, 0 debug messages across Null, D3D12 (WARP + RTX 5090), Vulkan 1.3 (Win32 + Linux llvmpipe).
  - **T1 Vortex sample (`samples/vortex_demo`)**: 3D rotating cube + floor depth occlusion + alpha-blended HUD via 3-pass `FrameGraph` + `std::math::linalg` + `std::jobs::scope` + hidden-window swapchain smoke; `--release` 100-frame multi-pass: 2.67 ms/frame Vulkan HW, 5.13 ms/frame D3D12 HW (456 KB binary).

## NEXT
- **G4**: C11 ABI (`include/rhift.h` via RF2 `[lib]`) + modern C++20 RAII wrapper (`include/rhift.hpp`), C11/C++20/C++23 host tests on Windows + Linux, fuzz/hardening & close-out.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-036`.
