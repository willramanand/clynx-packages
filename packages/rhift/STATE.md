# Rhift status

## NOW
- **G1–G4 + Bind Groups, Compute, FrameRing/Heaps/Multi-Queue, Labels/Queries/Indirect/MSAA/Cache COMPLETE** (all gates green on Windows + WSL Linux in dev & `--release`, 0 GPU debug/validation messages):
  - **Core & HAL**: `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), timelines, dedicated multi-queue sync (`copy -> compute -> copy`), `Swapchain<B>` + `FrameImage<B>`, `OffsetAllocator`, `GpuHeap` placed resources + R-G27 pinning, `FrameRing<B>` + `UploadRing` + affine `WriteSlice<T>`, `BindGroupLayout`/`BindGroup`, `copy_buffer_to_texture`, debug labels, timestamp `QueryPool`, indirect draw/indexed/dispatch, 4x MSAA + resolve, SHA-256 verified on-disk `PipelineCache`, `FrameGraph`.
  - **G3 Parity & Demos**: hash-locked Slang DXIL/SPIR-V pipeline (`triangle`, `mesh`, `textured_quad`, `compute_fill`), 6-scenario parity suite, `tests/bind_groups_compute.cx`, `tests/frame_ring_heaps.cx`, `tests/extras_and_cache.cx`, `samples/vortex_demo`.
  - **G4 C11 ABI & C++20/23 Wrapper**: `capi/` RF2 shared library + `capi/include/rhift.h` + `capi/include/rhift.hpp`, C11/C++20/C++23 tests, 1e6 C ABI fuzzer, core property/shader fuzzer, `--deny-panic-from` gate.

## NEXT
- Step 5 (`step/surfaces-and-capi-swapchain`): Win32 DirectComposition premultiplied-alpha swapchain + frame-latency waitable handle, Linux Wayland surface, and C ABI + C++20/23 RAII swapchain, bind-group, and compute exports.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-041`.
