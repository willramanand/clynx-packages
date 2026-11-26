# Rhift status

## NOW
- **G1–G4 + Bind Groups, Compute, FrameRing, UploadRing, Placed Heaps & Multi-Queue COMPLETE** (all gates green on Windows + WSL Linux in dev & `--release`, 0 GPU debug/validation messages):
  - **Core & HAL**: `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), timelines, dedicated multi-queue sync (`copy -> compute -> copy`), `Swapchain<B>` + `FrameImage<B>`, `OffsetAllocator`, `GpuHeap` placed/sub-allocated buffers & textures + R-G27 pinning, `FrameRing<B>` + `UploadRing` + affine `WriteSlice<T: Plain>` (`split_at` parallel job fill), `BindGroupLayout`/`BindGroup`, `copy_buffer_to_texture`, safe `CommandPool`/`CommandList`/`RenderPass`/`ComputePass`, `FrameGraph`.
  - **G3 Parity & Demos**: hash-locked Slang DXIL/SPIR-V pipeline (`triangle`, `mesh`, `textured_quad`, `compute_fill`), 6-scenario C3 parity suite, `tests/bind_groups_compute.cx`, `tests/frame_ring_heaps.cx`, `samples/vortex_demo`.
  - **G4 C11 ABI & C++20/23 Wrapper**: `capi/` RF2 shared library + `capi/include/rhift.h` + `capi/include/rhift.hpp`, C11/C++20/C++23 tests, 1e6 C ABI fuzzer, core property/shader fuzzer, `--deny-panic-from` gate.

## NEXT
- Step 4 (`step/labels-queries-indirect-msaa-cache`): debug labels, timestamp `QueryPool`, indirect draw/dispatch, MSAA + resolve, and verified on-disk `PipelineCache`.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-040`.
