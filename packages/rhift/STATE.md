# Rhift status

## NOW
- **G2 COMPLETE** (`G2.1`–`G2.4` merged on `master`, Windows + WSL Linux dev & `--release` gates green with 0 debug/validation messages):
  - **G2.1–G2.3**: Static-dispatch `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), `Instance<B>`/`Device<B>`/`DeviceCore<B>: Share`/`Queue<B>: Transfer`, timelines, `Swapchain<B>` + linear `FrameImage<B>`, `OffsetAllocator`, linear resources (`Buffer`, `Texture`, `TextureView` with R-G27 parent pinning, `Sampler`, `GraphicsPipeline`, `ComputePipeline`), refcounted safe `CommandPool<B>`/`CommandList<B>`/`RenderPass<B>`/`ComputePass<B>`, golden triangle (tolerance=0).
  - **G2.4**: `rhift::graph::FrameGraph` (`std::memory::Arena` + `ArenaList` borrowing pass closures, validation, RAW dead-pass culling, `OffsetAllocator` transient aliasing, real-GPU transient golden triangle, same-state write barriers) + R8 `std::jobs::scope` parallel recording.
  - **S3 `--release` metrics**: 7 root test binaries built & ran in 12.98 s; Windows `--release` sizes: `smoke.exe` 115 KB, `golden_triangle.exe` 370 KB (raw twin `rhift_triangle.exe` 305 KB), `graph_and_jobs.exe` 461 KB.

## NEXT
- **G3**: C3 parity scenarios & goldens (`tests/parity_suite.cx`), `--release` CPU overhead benchmark (<= 5% vs raw twin), T1 Vortex-shaped multi-pass sample (`samples/vortex_demo/`).
- **G4**: C11 ABI (`include/rhift.h` via RF2 `[lib]`) + modern C++20 RAII wrapper (`include/rhift.hpp`), C11/C++20/C++23 host tests, fuzz/hardening & close-out.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029` (COM anon-union taint), `F-030` (assoc types on generic structs), `F-031` (Flags static methods/literals via alias), `F-032` (`bind-c --com` swallows positive HRESULT), `F-033` (ICE passing struct w/ `c union` by value), `F-034` (`Struct { .. }` lowers defaulted enum fields to `0xFFFFFFFF`), `F-035` (generic fn ptr types unimplemented), `F-036` (`ArenaList` mangling collision across distinct `&Fn` types).
