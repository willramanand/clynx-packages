# Rhift status

## NOW
- **G2 COMPLETE** (`G2.1`–`G2.4` merged on `master`): static-dispatch `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), `Instance<B>`/`Device<B>`/`DeviceCore<B>: Share`/`Queue<B>: Transfer`, timelines, `Swapchain<B>` + linear `FrameImage<B>`, `OffsetAllocator`, linear resources + R-G27 pinning, safe `CommandPool`/`CommandList`/`RenderPass`/`ComputePass`, `rhift::graph::FrameGraph` (`ArenaList` closures, RAW culling, transient aliasing), R8 `std::jobs::scope` parallel recording.
- **G3 COMPLETE** (merged on `master`): hash-locked Slang DXIL/SPIR-V pipeline + HAL pre-driver container validation, 6-scenario C3 parity suite (`tests/parity_suite.cx`), T1 Vortex 3D sample (`samples/vortex_demo`, 2.67 ms/frame Vulkan HW, 5.13 ms/frame D3D12 HW in `--release`).
- **G4 C11 ABI & C++20 RAII Wrapper COMPLETE** (merged on `master`, Windows + WSL Linux dev & `--release` green):
  - `capi/` (`rhift_capi` RF2 `[lib] kind = "shared"`): exports `rhift.dll`/`librhift.so` + compiler-generated `capi/include/rhift.h` (38 `export C fn rhift_*`, distinct 8-byte generational handles with per-device ownership & non-aliasing tables, size-first descriptors, 0 leaked Vulkan types).
  - `capi/include/rhift.hpp`: header-only modern C++20/C++23 RAII wrapper (`-fno-exceptions -Wall -Wextra -Werror`, move-only RAII, `Expected<T>`, designated-initializer descriptors, `std::span`).
  - `capi/tests/{test_c11.c,test_cpp.cpp}`: negative/isolation/edge-case tests + golden triangle (tolerance=0, 0 debug messages) across C11, C++20, and C++23 on Windows (D3D12 WARP + Vulkan) and Linux (Vulkan llvmpipe).

## NEXT
- **G4 Hardening & Final Close-out**: C ABI & core fuzz/property tests, `--deny-panic-from` reachability gate, Cold Security Reviewer + Cold Final Verifier, `ROADMAP.md` & `STATE.md` close-out.

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-039`.
