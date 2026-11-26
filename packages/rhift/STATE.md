# Rhift status

## NOW
- **G1–G4 + Bind Groups, Compute, FrameRing/Heaps/Multi-Queue, Labels/Queries/Indirect/MSAA/Cache, DComp/Waitable/Wayland & Extended C ABI COMPLETE** (all gates green on Windows + WSL Linux in dev & `--release`, 0 GPU debug/validation messages):
  - **Core & HAL**: `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), timelines, dedicated multi-queue sync (`copy -> compute -> copy`), `Swapchain<B>` + `FrameImage<B>` (Win32 HWND + DComp premultiplied + frame-latency waitable handle, Linux xcb + Wayland), `OffsetAllocator`, `GpuHeap` placed resources + R-G27 pinning, `FrameRing<B>` + `UploadRing` + affine `WriteSlice<T>`, `BindGroupLayout`/`BindGroup`, `copy_buffer_to_texture`, debug labels, timestamp `QueryPool`, indirect draw/indexed/dispatch, 4x MSAA + resolve, SHA-256 verified on-disk `PipelineCache`, `FrameGraph`.
  - **G3 Parity & Demos**: hash-locked Slang DXIL/SPIR-V pipeline (`triangle`, `mesh`, `textured_quad`, `compute_fill`), 6-scenario parity suite, `tests/bind_groups_compute.cx`, `tests/frame_ring_heaps.cx`, `tests/extras_and_cache.cx`, `samples/vortex_demo`.
  - **G4 C11 ABI & C++20/23 Wrapper**: `capi/` RF2 shared library + `capi/include/rhift.h` + `capi/include/rhift.hpp` (68 panic-free exports covering devices, resources, swapchains, bind groups, texture uploads, graphics & compute passes), C11/C++20/C++23 tests, 1e6 C ABI fuzzer, core property/shader fuzzer.

## NEXT
- Step 6 (`step/slang-codegen-adopt-capi-locks`): Slang reflection codegen (`shaders/src/gen_*.cx`), native handle export + `Device.adopt` / `Texture.adopt` interop, and per-device C ABI locks.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-041`.
