# Rhift status

## NOW
- **G1–G4 COMPLETE** (all gates green on Windows + WSL Linux in both dev and `--release`, 0 GPU debug/validation messages):
  - **G2 Core**: static-dispatch `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), `Instance<B>`/`Device<B>`/`DeviceCore<B>: Share`/`Queue<B>: Transfer`, timelines, `Swapchain<B>` + linear `FrameImage<B>`, `OffsetAllocator`, linear resources + R-G27 pinning, safe `CommandPool`/`CommandList`/`RenderPass`/`ComputePass`, `rhift::graph::FrameGraph` (`ArenaList` closures, RAW culling, transient aliasing), R8 `std::jobs::scope` parallel recording.
  - **G3 Parity & Vortex Demo**: hash-locked Slang DXIL/SPIR-V pipeline + HAL pre-driver container validation, 6-scenario C3 parity suite (`tests/parity_suite.cx`), T1 Vortex 3D sample (`samples/vortex_demo`, 2.67 ms/frame Vulkan HW, 5.13 ms/frame D3D12 HW in `--release`).
  - **G4 C11 ABI, C++20/23 Wrapper & Hardening**: `capi/` RF2 shared library (`rhift.dll`/`librhift.so` + generated `capi/include/rhift.h`, 44 `export C fn rhift_*`), header-only `capi/include/rhift.hpp` (`-std=c++20` & `-std=c++23 -fno-exceptions -Wall -Wextra -Werror`), C11/C++20/C++23 host tests + golden triangle, 1e6 C ABI fuzzer (`capi/tests/fuzz_capi.c`), core property/shader fuzzer (`tests/hardening_fuzz.cx`), and `--deny-panic-from` reachability gate (`tools/check-capi-panic.py` + audited platform allowlists).

## NEXT
- Awaiting user review & approval to push `master` (and Crux team follow-up on open friction items).

## Friction
- Open Crux friction (`docs/crux-friction.md`): `F-029`..`F-040`.
