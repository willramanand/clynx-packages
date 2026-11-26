# Rhift status

## NOW
- **G2.1 COMPLETE**: Core `rhift` static-dispatch HAL (`Backend`, `Instance<B>`, `Device<B>`, `DeviceCore<B>: Share`, `Queue<B>: Transfer`, timeline `Serial`/`Submission`, capability tokens, serial+pin+kind `RetireQueue`).
- **G2.2 COMPLETE** (`step/g2-2-swapchain` merged): `Swapchain<B>`, linear `FrameImage<B>`, linear ref enum `Acquired<B>`, `Queue.present`/`skip`, `FrameImage.abandon` held-image backstop, resize / `0x0` minimized / `occluded` / `out_of_date` / `suboptimal`, drop-order safety (`AtomicShared` device state) verified across **Null**, **D3D12 (WARP + RTX 5090)**, and **Vulkan 1.3 (Win32 RTX 5090 + Linux Xvfb xcb llvmpipe)** with 0 debug/validation messages.

## NEXT
- **G2.3**: Resources (`OffsetAllocator`, buffers/textures/views/samplers, bind groups, pipelines, safe `CommandList`/`Pass`, D-C363 retention, root-`rhift` golden triangle matching `triangle.pam` tolerance 0).
- **G2.4**: `rhift::graph` render graph, R8 jobs recording, <= 5% CPU overhead vs raw twin.
- **G3** -> **G4** (C11 ABI `include/rhift.h` via RF2 `[lib]` + C++20 RAII wrapper `include/rhift.hpp`).

## Friction
- Open Crux friction entries: `F-029` (COM anon-union taint), `F-030` (assoc types on generic struct fields/methods), `F-031` (Flags static methods/literals via type alias), `F-032` (`bind-c --com` swallows positive HRESULT status codes like `DXGI_STATUS_OCCLUDED`).
