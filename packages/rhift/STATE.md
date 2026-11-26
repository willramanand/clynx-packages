# Rhift status

## NOW
- **All non-language-gated G1–G4 deliverables COMPLETE** (all dev & `--release` gates green on Windows + WSL Linux, 0 GPU debug/validation messages):
  - **Core & HAL**: `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`, `Validated<B>`, `Faulty<B>`), timelines, dedicated multi-queue sync (`copy -> compute -> copy`), `Swapchain<B>` + `FrameImage<B>` (Win32 HWND + DComp premultiplied + waitable latency handle, Linux xcb + Wayland), `OffsetAllocator`, `GpuHeap` placed resources + R-G27 pinning, `FrameRing<B>` + `UploadRing` + affine `WriteSlice<T>`, `BindGroupLayout`/`BindGroup`, compute pipelines/passes, `copy_buffer_to_texture`, debug labels, timestamp `QueryPool`, indirect draw/indexed/dispatch, 4x MSAA + resolve, SHA-256 verified atomic on-disk `PipelineCache`, `FrameGraph`, native handle export + `Device.adopt` / `DeviceCore.adopt_texture` interop.
  - **Shaders, Parity & Samples**: hash-locked Slang DXIL/SPIR-V + Crux reflection codegen (`shaders/src/gen_*.cx`, 22/22 locked), 6-scenario parity suite, `samples/vortex_demo`, fresh downstream `samples/consumer_smoke`, automated compile-fail reject suite (`tests/reject/*.cx`, 5/5 verified on Win + Linux), `Validated<B>`/`Faulty<B>` full OOM sweep + `device_lost` (`tests/validated_faulty.cx`).
  - **C11 ABI & C++20/23 Wrapper**: `capi/` RF2 shared library + `capi/include/rhift.h` + `capi/include/rhift.hpp` (68 panic-free exports with per-device locking), C11 (including multi-threaded concurrency) + C++20/C++23 tests, 1e6 C ABI fuzzer, core property/shader fuzzer.
  - **Benchmarks (`tools/bench.py`, `docs/architecture/rhift-design.md` §12)**: CPU recording overhead ≤ 5% across Null/Vulkan/D3D12 (+0.00% / -3.29% / +3.23% Win; +0.03% / +0.02% Linux); S3 monomorphization 1.61× compile / 1.50× size (3 backends Win, 445.5 KiB), 0.96× / 1.31× (2 backends Linux, 232.1 KiB).

## NEXT
- Compiler-gated items only (awaiting Crux toolchain updates): R9 async GPU waits, L-7 `const fn` `VertexLayout.of<T>()`, H7.4+ SIMD/`f16`.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-041`.
