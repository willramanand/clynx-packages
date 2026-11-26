# Rhift status

## NOW
- **G1–G4 + Bind Groups & Compute COMPLETE** (all gates green on Windows + WSL Linux in dev & `--release`, 0 GPU debug/validation messages):
  - **G2 Core + Bind Groups**: `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), timelines, `Swapchain<B>` + `FrameImage<B>`, `OffsetAllocator`, linear resources + R-G27 pinning (views + bind groups), `BindGroupLayout`/`BindGroup` (UBO/storage/sampled texture/sampler), `copy_buffer_to_texture`, safe `CommandPool`/`CommandList`/`RenderPass`/`ComputePass`, `FrameGraph`, `std::jobs::scope` parallel recording.
  - **G3 Parity & Vortex Demo**: hash-locked Slang DXIL/SPIR-V pipeline (`triangle`, `mesh`, `textured_quad`, `compute_fill`), 6-scenario C3 parity suite, `tests/bind_groups_compute.cx`, `samples/vortex_demo`.
  - **G4 C11 ABI & C++20/23 Wrapper**: `capi/` RF2 shared library + `capi/include/rhift.h` + `capi/include/rhift.hpp`, C11/C++20/C++23 tests, 1e6 C ABI fuzzer, core property/shader fuzzer, `--deny-panic-from` gate.

## NEXT
- Step 3 (`step/frame-ring-heaps-multiqueue`): `FrameRing<B>`, `UploadRing`, `GpuHeap` placed/sub-allocated resources, dedicated compute/copy multi-queue sync, and safe mapped `WriteSlice`.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-040`.
