# Rhift roadmap (Crux)

Design: `docs/architecture/rhift-design.md` (G0, accepted 2026-11-21; §2 Principle 12 Design bar, §11 U1-U10).
Archived C3 tree: `reference/c3/` (reference only, never linked or ported line by line).
Friction log: `docs/crux-friction.md`.

## G1: Direct D3D12 + Vulkan from Crux (window + triangle, Windows + Linux)

- [x] **G1.0 Repo skeleton**: Crux package `rhift` (`crux.toml`, `src/`, `tests/`, gate scripts `tools/check.ps1` and `tools/check-linux.sh`), `.gitignore` clean, C3 stays in `reference/c3/`.
- [x] **G1.1 Bindings**: `crux bind-c` → `bindings/vulkan` (+ Win32 / xcb surface headers, `vk.xml` overlay), COM mode (`--com` + overlay) → `bindings/d3d12` (bundles DXGI for shared nominal types); lock file + regen script; generated layout tests vs clang (`size_of` / `offset_of`).
- [x] **G1.2 Sample window helpers**: minimal Win32 (`WndProc`) and Linux xcb helpers in `samples/common/` (not Rhift core).
- [x] **G1.3 Shaders**: `shaders/triangle.slang` → DXIL + SPIR-V via pinned `slangc` / `dxc` / `spirv-val`, hash lock + `@embed` in Crux.
- [x] **G1.4 D3D12 triangle**: device (WARP + real GPU), queue, fence, swapchain (HWND flip), root signature, PSO, draw, present; golden PAM (tolerance 0), D3D12 debug layer clean.
- [x] **G1.5 Vulkan triangle (Win + Linux)**: instance (dylib loader), device, dynamic rendering, sync2, swapchain (Win32 / xcb), golden PAM (tolerance 0), Vulkan validation + sync validation clean.
- [x] **G1.6 G1 review**: friction folded into `docs/crux-friction.md` & `docs/architecture/rhift-design.md`; trust-boundary security review; full Win + Linux gate green.

## G2: Rhift Core in Crux

- [x] **G2.1 Core HAL & Device**: static-dispatch `hal::Backend` (`Null`, `D3D12`, `Vulkan 1.3`), `Instance<B>`, `Device<B>`, `DeviceCore<B>: Share`, `Queue<B>: Transfer`, timelines (`Submission`, `Serial`, `wait`, `wait_idle`), capability tokens (`DepthCap`, `ComputeCap`, `IndirectCountCap`), zero debug messages (`tests/device_timeline.cx`).
- [x] **G2.2 Swapchain & Frames**: `Swapchain<B>`, linear `FrameImage<B>`, `Acquired<B>`, per-device frame epochs (`frames_in_flight`/`current_epoch`/`advance_epoch`), Win32 HWND + Linux xcb presentation, resize, occlusion handling (`tests/swapchain.cx`).
- [x] **G2.3 Resources & Commands**: `OffsetAllocator` (O(1) coalescing, power-of-two alignment, ABA generation guards), linear resources (`Buffer`, `Texture`, `TextureView`, `Sampler`, `GraphicsPipeline`, `ComputePipeline`) + R-G27 parent pinning via `RetireQueue`, safe `CommandPool`/`CommandList`/`RenderPass`/`ComputePass`/`CommandBatch`, offscreen golden triangle (`tests/golden_triangle.cx`, tolerance 0).
- [x] **G2.4 Frame Graph & Jobs**: `rhift::graph::FrameGraph` (`ArenaList` borrowing closures, RAW dead-pass culling, `OffsetAllocator` transient aliasing, automatic barrier derivation) + R8 `std::jobs::scope` parallel command-list recording (`tests/graph_and_jobs.cx`, tolerance 0).

## G3: C3 Parity, Shader Validation & Vortex Sample

- [x] **G3.1 Shader pipeline & HAL trust boundary**: `shaders/mesh.slang` (DXIL sm_6_0 + SPIR-V 1.6 hash-locked, byte-identical regen); pre-driver DXBC header/part-table and SPIR-V framing validation aligned across `d3d12.cx`, `vulkan.cx`, `shaders/src/lib.cx`, and `tools/compile-shaders.py`.
- [x] **G3.2 C3 behavior & visual parity (`tests/parity_suite.cx`)**: 6 scenarios (clear golden, u16+u32 vertex/index + `d32_float` depth occlusion, CW/CCW back-face culling, 5 blend ops + write mask, scissor + `LoadOp.load` + `vertex_offset`/`first_index` + multi-list `CommandBatch`, sub-range buffer copy + negative validation), tolerance 0, 0 debug messages across Null, D3D12 (WARP + HW), Vulkan 1.3 (Win32 + Linux llvmpipe).
- [x] **G3.3 T1 Vortex-shaped 3D sample (`samples/vortex_demo`)**: 3-pass `FrameGraph` (rotating 3D cube + floor depth occlusion + alpha-blended HUD), `std::math::linalg`, `std::jobs::scope`, cross-backend D3D12 WARP vs Vulkan parity + hidden-window swapchain smoke; `--release` 100-frame multi-pass: 2.67 ms/frame Vulkan HW, 5.13 ms/frame D3D12 HW (461 KiB Win / 253 KiB Linux binary).

## G4: C11 ABI, C++20/23 RAII Wrapper & Hardening

- [x] **G4.1 C11 Shared Library ABI (`capi/`)**: RF2 `[lib] kind = "shared"` exporting `rhift.dll`/`librhift.so` + compiler-generated `capi/include/rhift.h` (44 `export C fn rhift_*`, distinct 8-byte generational handles with per-device ownership & non-aliasing tables, size-first descriptors, 0 leaked Vulkan types).
- [x] **G4.2 Modern C++20/23 RAII Wrapper (`capi/include/rhift.hpp`)**: header-only wrapper compiling cleanly in both `-std=c++20` and `-std=c++23` with `-fno-exceptions -Wall -Wextra -Werror` (move-only RAII, zero-exception `Expected<T>`, designated-initializer descriptors, bitflags, `std::span`).
- [x] **G4.3 Host Tests, 1e6 Fuzzing & `--deny-panic-from` Gate**:
  - `capi/tests/{test_c11.c,test_cpp.cpp}`: boundary, cross-device isolation, non-aliasing, mid-pass retirement, and golden triangle (tolerance 0, 0 debug messages) on Windows (D3D12 WARP + Vulkan) and Linux (Vulkan llvmpipe).
  - `capi/tests/fuzz_capi.c`: 1,000,000-iteration (1e6) deterministic C ABI fuzzer across all entrypoints (0 crashes/panics).
  - `tests/hardening_fuzz.cx`: 50,000-iter `OffsetAllocator` + 10,000-iter `RetireQueue` + 500 D3D12 + 500 Vulkan malformed shader-container fuzzing (0 debug messages).
  - `tools/check-capi-panic.py`: `cruxc check --deny-panic-from` proves all 44 `export C fn rhift_*` exports reach no unaudited panic on Windows (`capi/panic-allowlist-windows.txt`) and Linux (`capi/panic-allowlist-linux.txt`).
