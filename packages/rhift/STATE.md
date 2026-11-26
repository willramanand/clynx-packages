# Rhift status

## NOW
- **G2.1 COMPLETE**: Core `rhift` static-dispatch HAL (`Backend`, `Instance<B>`, `Device<B>`, `DeviceCore<B>: Share`, `Queue<B>: Transfer`, timeline `Serial`/`Submission`, capability tokens, serial+pin+kind `RetireQueue`).
- **G2.2 COMPLETE**: `Swapchain<B>`, linear `FrameImage<B>`, linear ref enum `Acquired<B>`, `Queue.present`/`skip`, `FrameImage.abandon`, resize / `0x0` / `occluded` / `out_of_date` / `suboptimal`, drop-order safety verified across Null, D3D12 (WARP + HW), Vulkan 1.3 (Win32 + Linux Xvfb xcb) with 0 debug messages.
- **G2.3 COMPLETE**: `OffsetAllocator` (coalescing, alignment, ABA & split OOM guards), linear `Buffer`/`Texture`/`TextureView` (R-G27 parent pinning)/`Sampler`/`GraphicsPipeline`/`ComputePipeline`, refcounted safe `CommandPool<B>`/`CommandList<B>`/`CommandBatch<B>`/`RenderPass<B>`/`ComputePass<B>`, D-C363 COM retention, Vulkan persistent mapping + sync2 + dynamic rendering + negative-height viewport, generic `render_golden_triangle<B>` matching `triangle.pam` (tolerance=0, 0 debug messages) across Null, D3D12 (WARP + HW), and Vulkan 1.3 (Win32 + Linux llvmpipe).

## NEXT
- **G2.4**: `rhift::graph` render graph (`std::memory::Arena` / `ArenaList`), R8 `std::jobs::scope` parallel command-list recording, <= 5% CPU overhead benchmark vs raw twin + S3 compile-time/size budget.
- **G3** -> **G4** (C11 ABI `include/rhift.h` via RF2 `[lib]` + C++20 RAII wrapper `include/rhift.hpp`).

## Friction
- Open Crux friction entries: `F-029` (COM anon-union taint), `F-030` (assoc types on generic struct fields/methods), `F-031` (Flags static methods/literals via type alias), `F-032` (`bind-c --com` swallows positive HRESULT status codes), `F-033` (ICE passing struct containing `c union` by value), `F-034` (cross-package `Struct { .. }` lowers defaulted enum fields to `0xFFFFFFFF`).
