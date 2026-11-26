# Rhift status

## NOW
- **G1–G4 + Bind Groups/Compute, FrameRing/Heaps/Multi-Queue, Labels/Queries/Indirect/MSAA/Cache, DComp/Waitable/Wayland, Slang Codegen, ADOPT Interop & Per-Device C ABI Locks COMPLETE** (all gates green on Windows + WSL Linux in dev & `--release`, 0 GPU debug/validation messages):
  - **Core & HAL**: `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), timelines, dedicated multi-queue sync (`copy -> compute -> copy`), `Swapchain<B>` + `FrameImage<B>` (Win32 HWND + DComp premultiplied + frame-latency waitable handle, Linux xcb + Wayland), `OffsetAllocator`, `GpuHeap` placed resources + R-G27 pinning, `FrameRing<B>` + `UploadRing` + affine `WriteSlice<T>`, `BindGroupLayout`/`BindGroup`, `copy_buffer_to_texture`, debug labels, timestamp `QueryPool`, indirect draw/indexed/dispatch, 4x MSAA + resolve, SHA-256 verified on-disk `PipelineCache`, `FrameGraph`, native handle export + `Device.adopt` / `DeviceCore.adopt_texture` interop (`tests/adopt_interop.cx`).
  - **G3 Parity & Shaders**: hash-locked Slang DXIL/SPIR-V + Crux reflection codegen (`shaders/src/gen_*.cx`, 22/22 locked), 6-scenario parity suite, `tests/bind_groups_compute.cx`, `tests/frame_ring_heaps.cx`, `tests/extras_and_cache.cx`, `samples/vortex_demo`.
  - **G4 C11 ABI & C++20/23 Wrapper**: `capi/` RF2 shared library + `capi/include/rhift.h` + `capi/include/rhift.hpp` (68 panic-free exports with per-device locking), C11 (including multi-threaded per-device concurrency) + C++20/C++23 tests, 1e6 C ABI fuzzer, core property/shader fuzzer.

## NEXT
- Step 7 (`step/validated-faulty-reject-bench-smoke`): `Validated<B>` + `Faulty<B>` HAL wrappers + leak-free OOM sweep, automated compile-fail reject tests (`tests/reject/`), CPU/compile-time/size benchmarks, fresh downstream consumer package smoke, final security/verifier pass.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-041`.
