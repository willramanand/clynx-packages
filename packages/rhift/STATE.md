# Rhift status

## NOW
- **G2.1 COMPLETE** (`step/g2-1-device` merged): Core `rhift` static-dispatch HAL (`Backend`, `Instance<B>`, `Device<B>`, `DeviceCore<B>: Share`, `Queue<B>: Transfer`, timeline `Serial`/`Submission`, capability tokens, serial+pin+kind `RetireQueue`) implemented and verified across **Null**, **D3D12 (WARP + RTX 5090)**, and **Vulkan 1.3 (Win RTX 5090 + Linux llvmpipe)** with 0 debug/validation messages.
- All G1 Crux RF1 workarounds (`F-001..F-028`) retired on Crux `e5176310`; full Win + Linux dev & release gates green.

## NEXT
- **G2.2**: Swapchain & presentation (`NativeWindow`, `Swapchain<B>`, linear `FrameImage<B>`, `Acquired<B>` with held-image backstop, resize / `out_of_date` / `suboptimal` / `occluded` across Null, D3D12, Vulkan).
- **G2.3**: Resources (`OffsetAllocator`, buffers/textures/views/samplers, bind groups, pipelines, safe `CommandList`/`Pass`, root-`rhift` golden triangle parity).
- **G2.4**: `rhift::graph` render graph, R8 jobs recording, <= 5% CPU overhead vs raw twin.
- **G3** -> **G4** (C11 ABI `include/rhift.h` via RF2 `[lib]` + C++20 RAII wrapper `include/rhift.hpp`).

## Friction
- Open Crux friction entries: `F-029` (COM anon-union taint), `F-030` (assoc types on generic struct fields/methods), `F-031` (Flags static methods/literals via type alias).
