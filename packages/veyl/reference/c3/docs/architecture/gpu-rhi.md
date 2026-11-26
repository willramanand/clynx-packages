# E-RHI: own thin GPU layer (D3D12 now, Vulkan/MoltenVK next, wgpu = pixel oracle)

> **Status 2026-11-15 (user):** the RHI is now built by a separate dedicated project in its own repo, consumed by
> Ptah as a pinned dependency over a C ABI, serving both Ptah and ProjectVortex. Ptah's scope: requirements + C ABI
> contract only (E-RHI-REQ, `rhi-requirements.md`, which supersedes the policy parts here); integration plan later. R1.1 (Slang toolchain) stays merged here; R1.2-R1.7,
> R2, R3 below are reference input for the RHI project, not Ptah steps.

User decisions 2026-11-13 (ROADMAP.md:61-63,72-73,78):
- own GPU layer; wgpu becomes the pixel oracle;
- Slang offline shaders;
- keep L4a; drop the L4 MemoryHints backport + E-D wgpu-from-source (D2a/D2b);
- E-RHI1 sits in E3 and runs in parallel with 1.5P / 2.5B / E-M.

User: "once you have to start working around wgpu I feel it may be defeating its purpose."

## Problem (evidence)
- wgpu cost on this box:
  - FXC runs at every launch on naga HLSL. No DX12 pipeline cache: native feature PipelineCache is Vulkan-only
    (`.local/wgpu/include/webgpu/wgpu.h:601`). Passthrough shaders are commented out (`wgpu.h:644`).
  - Memory: MemoryHints give a 128 MiB block; the 1M-descriptor view heap is 30.5 MiB
    (`engine-startup-idle-budgets.md:245-313`).
- wgpu-dx12 HWND surface = Opaque only (`wgpu-hal-30.0.1/src/dx12/adapter.rs:1364-1365`).
  - So the D3D12-first path has no transparent backgrounds today.
  - PREMULTIPLIED in `docs/validation-window-backgrounds.md:58-59` came from AUTO, which is Vulkan on this box.
  - DComp visual mode exists only as a wgpu-native instance option (`wgpu.h:1027-1048,1168`). It is a workaround,
    not our own control.
- Surface: 58 distinct `wgpu*` entry points across 7 files in `src/` (`render/wgpu/{renderer,device_context,
  device_recovery,frame_errors,image_pages,readback}.c3`, `platform/windows/surface.c3`). 2 WGSL shaders,
  415 lines (`render/wgpu/shaders/`).
- Per-frame full-atlas upload: text 2 MiB + image 1 MiB through QueueWriteTexture (`renderer.c3:506-527`).
- Floor probes, scratch run 2026-11-13:
  - harness = copies of `tests/platform/windows/{d3d12,wgpu}_floor_probe.c` + new raw Vulkan 1.3 probe
    (dynamic rendering + sync2) + the `tools/floor_probe_log.py` schema;
  - box: RTX 5090 0x10DE:0x2B85, driver 621.14, Vulkan 1.4.357, Win11 26300;
  - 960×640 hidden, N=3 median after warm-up; FF spread large (vk 322.8/532.3/355.2) → indicative only.

| probe (1 window) | FF ms | inst/adapt/dev/config/pipe ms | private MiB | GPU local | GPU nonlocal | released priv |
|---|---:|---|---:|---:|---:|---:|
| dx12 (FXC DXBC) | 317.7 | 8.1/84.1/185.5/4.7/0.6 | 95.5 | 25.6 | 25.4 | 57.3 |
| dx12 (Slang DXIL) | 312.4 | 8.2/79.7/175.1/4.2/0.6 | 95.9 | 25.6 | 25.4 | 57.5 |
| wgpu-dx12 | 375.8 | 10.0/234.8/48.0/7.3/7.4 | 333.9 | 186.9 | 91.4 | 294.2 |
| wgpu-vk | 363.5 | 106.2/7.4/37.3/191.0/0.6 | 335.9 | 239.1 | 36.9 | 302.5 |
| vk (raw) | 355.2 | 95.7/2.5/37.7/183.1/0.4 | 143.6 | 42.4 | 36.9 | 109.9 |

- 3 windows, FF ms (private / GPU local MiB):
  - dx12 347.4 (96.2 / 35.1);
  - wgpu-dx12 372.8 (334.1 / 201.1);
  - vk 473.6 (188.0 / 79.0);
  - wgpu-vk 448.8 (381.2 / 285.3).
- Per extra window: Vulkan swapchain ~31-36 ms vs D3D12 ~2-3 ms. Idle wakes 0 for every probe.
- Vulkan on Win32:
  - supportedCompositeAlpha = OPAQUE + PRE_MULTIPLIED; premul swapchain + present OK (no visual check);
  - present_wait/present_id, swapchain_maintenance1, pipeline_binary present (vulkaninfo).
- Implicit layers: HKLM\SOFTWARE\Khronos\Vulkan\ImplicitLayers lists EVGA PrecisionX, RenderDoc, EOS (JSON missing →
  loader error), Steam overlay, Steam Fossilize.
  - At runtime only VK_LAYER_NV_optimus + VK_LAYER_NV_present load.
  - `VK_LOADER_LAYERS_DISABLE=~implicit~` leaves instance ~80 ms + swapchain ~170 ms unchanged → the cost is the
    driver/ICD.
- Reading:
  - raw D3D12 beats wgpu-dx12 by ~58 ms FF and −238 MiB private / −161 MiB GPU local;
  - D3D12 beats raw Vulkan on Windows per window + memory → **D3D12 primary on Windows; Vulkan = Linux/macOS**;
  - Slang DXIL = FXC DXBC floor (no SM6 penalty).

- Evidence files (scratch probe sources + raw results, not built by any target): `docs/architecture/gpu-rhi-evidence/`
  (`vk_floor_probe.c` → R3 starting point, `wgpu_spv_test.c` oracle SPIR-V check, `results-w{1,3}.json`).

## Approach
### 1. Layer API: `gpu::rhi` (private engine module, C3)
- Typed handles: `Buffer`, `Texture`, `View`, `Pipeline`, `Swapchain`, `QueryPool`, `Fence` (timeline), each
  `{u16 index, u16 gen}`. `Target` = {SWAPCHAIN, TEXTURE, EXTERNAL}; `pass_begin(Target, clear)`,
  `frame_submit(signal: Fence?, wait: Fence?)`. Reserved → UNSUPPORTED until used (os-shell.md R-5, R-17): Target
  EXTERNAL, texture flag EXPORTABLE, fence import/export (NT handle, fd, SYNC_FD), Device desc mode ADOPT (host device
  + queue; lost → LOST to host, no self re-create, never release host objects). Backend table signatures stay
  API-neutral (opaque handles, Ptah enums) → future host-implemented backend (os-shell.md §2c b', R-18).
  - Explicit `release`.
  - Checked lookup: stale/foreign handle → fault, kept on in optimized builds (AGENTS.md lifetime rule).
  - No GPU types in the public ABI (`config/engine-public-modules.json:3` never-list; add `gpu::rhi`).
- Deferred destruction: `release` queues on the current frame fence → freed when the fence passes. Replaces wgpu's
  implicit keep-alive.
- `Device`: adapter by LUID/high-performance (DXGI EnumAdapterByGpuPreference), one queue (direct), 2 frames in
  flight, fence per frame. Shared by windows like `device_context.c3:104-131`.
- Upload ring: one persistently mapped UPLOAD heap per device. Bump-allocated per frame; pow2 growth only at a frame
  boundary.
  - Instances read straight from the ring (vertex view).
  - Texture writes go `CopyTextureRegion` from the ring (pitch 256, placement 512 math in C3, unit-tested).
- Textures: `texture_write(tex, rect, bytes, row_pitch)`, rect/pitch/length checked in C3.
  - R1 calls it full-rect (parity with `renderer.c3:506-527`); dirty-rect = R2.4.
  - Views: sRGB RTV on UNORM flip buffers (flip model forbids _SRGB buffers); coverage UNORM view of the image atlas
    (`renderer.c3:27-63`).
- Samplers: static samplers in the shared root signature/immutable samplers (linear clamp for E-M,
  `engine-materials.md:76-111`). R1 shaders use `textureLoad` → none.
- Pipelines + layout: **one shared layout** for every pipeline, checked against reflection at build time:
  - D3D12 root signature = [0] root CBV with dynamic-offset uniform (E-M/2.5B, `blend-layers.md:85`);
    [1] SRV table t0-t3 (atlas, images, coverage, layer source); [2] root SRV t4 storage (1.5P `Curve` 40 B,
    `path-coverage.md:119-120,183`); s0 static linear clamp;
  - Vulkan = push descriptor/1 set mirror;
  - shader-visible descriptor ring 4096 entries (~128 KiB vs wgpu 30.5 MiB).
- Passes: `frame_begin → pass_begin(target, clear) → set_pipeline / set_instances / bind(slot, view) /
  draw(6, n, first) → pass_end → frame_submit → present`.
  - Barriers explicit from a fixed per-pass transition table (legacy `ResourceBarrier`, Win10-safe);
    Vulkan sync2.
- Timestamps: query heap/pool + resolve to a readback buffer, diag only (4B, V4).
- Readback: `readback(tex, rect)` → fence wait. Tests only; backs `Offscreen` (`readback.c3:28-98`).

wgpu → rhi map (all 58 entry points):

| wgpu (today) | rhi |
|---|---|
| CreateInstance, InstanceRequestAdapter, AdapterRequestDevice, DeviceGetQueue, AdapterGetInfo/HasFeature | `device_open(desc)`, `device_info` |
| InstanceCreateSurface, SurfaceGetCapabilities/Configure/Unconfigure (`surface.c3:15`, `renderer.c3:338-388`) | `swapchain_create(hwnd, fmt, alpha, latency)`, `swapchain_resize` |
| SurfaceGetCurrentTexture, SurfacePresent (`renderer.c3:589-661`) | `swapchain_acquire` / `present` → `{OK, OCCLUDED, RESIZED, LOST}` |
| DeviceCreateBuffer, QueueWriteBuffer | `ring_alloc` (per frame) / `buffer_create` |
| DeviceCreateTexture, TextureCreateView, QueueWriteTexture (`image_pages.c3:9-72`) | `texture_create`, `view_create`, `texture_write(rect)` |
| CreateShaderModule, CreateBindGroupLayout/PipelineLayout/RenderPipeline (`renderer.c3:178-296`) | `pipeline_create(PipelineId)` from generated table; shared layout |
| CreateBindGroup, RenderPassEncoderSetBindGroup | `bind(slot, view)` → descriptor ring |
| CreateCommandEncoder, BeginRenderPass, SetPipeline, SetVertexBuffer, Draw, End, Finish, QueueSubmit | `frame_*` / `pass_*` / `draw` |
| CopyTextureToBuffer, BufferMapAsync/GetConstMappedRange/Unmap (`readback.c3:49-139`) | `readback` |
| Push/PopErrorScope (`frame_errors.c3:52-63`), device-lost callback (`renderer.c3:170-174`) | HRESULT/VkResult per call; diag InfoQueue drain; `lost` flag |
| DevicePoll, InstanceProcessEvents | fence wait / none |
| all `*Release`, DeviceDestroy | `release(handle)` (deferred) |

### 2. Backend split: thin C shims, policy in C3 (default; open call A)
- D3D12/DXGI/DComp COM calls in C via `COBJMACROS`: `src/platform/windows/native/rhi_d3d12.c`, `rhi_dcomp.c`.
  - Header-typed vtables, `/W4 /WX`, same as `gpu_instance.c` in `config/targets.json:51`.
  - Flat `ptah_rhi_d3d12_*_v1` ABI over opaque pointers; no policy.
- C3 `gpu::rhi` owns: handle tables, validation, ring/pitch math, frame lifecycle, transition tables, recovery.
  Backend = fn-pointer table picked at `device_open` (D3D12 now, Vulkan C shim at E-RHI2).
- Why not COM from C3: hand-declared vtables = silent ABI drift. Each needs a layout test like
  `tests/abi/generated_wgpu.c`. A C shim gets them checked by the compiler for free.

### 3. Shaders: Slang, offline only
- Pins (build tools, never shipped):
  - slangc GitHub release v2026.22 (2026-11-10, weekly cadence;
    https://api.github.com/repos/shader-slang/slang/releases). License Apache-2.0 WITH LLVM-exception
    (https://github.com/shader-slang/slang/blob/master/LICENSE).
  - DXC v1.9.2609 `dxcompiler.dll` (package carries NCSA + MIT + Microsoft license terms "solely for use on
    Windows" — treat as both; build-time only, never shipped). Exact files, hashes: gpu-rhi-r1.1-pins.md.
  - Both get a sha256 in `dependencies.json` (pattern `:1-11`) and are fetched by `python -I tools/fetch-shader-tools.py` into
    `.local/toolchain/<name>-<ver>/`.
  - Evidence ran on slangc 2026.1 from Vulkan SDK 1.4.341.1 → R1.1 re-runs the evidence on the pin.
- DXIL needs downstream DXC (https://github.com/shader-slang/slang/blob/master/docs/user-guide/08-compiling.md).
  - Isolated run (clean PATH) without dxcompiler.dll → "failed to load downstream compiler 'dxc'". With a dirty PATH
    (Vulkan SDK Bin) slangc silently loads another dxcompiler/slang-glslang → different bytes → build-shaders.py
    runs slangc with PATH = shader dir + System32, `-dxc-path <dir>`, and checks all 5 tool hashes vs
    `dependencies.json` (recorded in the lock) before every run.
  - **No dxil.dll**: DXC has had internal validator hashing since v1.8.2502/2505
    (https://github.com/microsoft/DirectXShaderCompiler/releases).
  - D3D12 accepted Slang DXIL built without dxil.dll (Present S_OK, non-zero hash). Warning 52001 appears only when dxc fails to load (then fatal
    anyway) → `-warnings-as-errors all` is safe.
  - Profile `sm_6_0` (`ps_5_1` rejected by dxc).
- Targets: DXIL (D3D12), SPIR-V (Vulkan + wgpu oracle via `WGPUShaderSourceSPIRV`, `webgpu.h:949`).
  **WGSL output unused**:
  - dual-source emitted as `@location(1)` with no `@blend_src`/`enable` (confirmed; open PR
    https://github.com/shader-slang/slang/pull/13926);
  - vertex locations vs reflection mismatch (open PR https://github.com/shader-slang/slang/pull/13736);
  - SV_InstanceID includes base instance
    (https://github.com/shader-slang/slang/blob/master/docs/user-guide/a2-03-wgsl-target-specific.md).
- Two required fixes (evidence: naga spv-in on wgpu DX12 + Vulkan, 0 errors after both):
  - (a) `SV_VertexID` → SPIR-V `DrawParameters` capability → naga "unsupported capability". Build passes
    `-DPTAH_VERTEX_ID=SV_VulkanVertexID` for SPIR-V and `SV_VertexID` for DXIL (dxc rejects SV_VulkanVertexID).
    Equal semantics because firstVertex = 0 (`renderer.c3:528-563`).
  - (b) dual-source: Slang drops `Index 0` even with `[[vk::index(0)]]` → naga "`@blend_src(1)` but not
    `@blend_src(0)`". The build tool inserts `OpDecorate <loc0 out> Index 0` when Index 1 is present, then runs
    spirv-val.
- Y convention: wgpu 30 spv-in sets `adjust_coordinate_space: false` (`wgpu-30.0.1/src/backend/wgpu_core.rs:1051`)
  → SPIR-V keeps D3D/WebGPU Y-up.
  - Vulkan RHI flips with a negative viewport height.
  - The wgpu-native path is unverified → R1.2 pixels decide.
- Determinism: dxil/spv/wgsl byte-identical on 2 runs (scratch). Gate: `build-shaders.py --check` rebuilds + diffs
  hashes.
- Outputs are generated and committed (`src/render/shaders/generated/`, `$embed`), so normal builds need no slangc.
- Reflection: `-reflection-json` (https://github.com/shader-slang/slang/blob/master/docs/command-line-slangc-reference.md)
  → `generated/shader_layout.c3`:
  - binding slots, instance attribute offsets/formats, stride;
  - `$assert` stride == `Quad::size` 132 B (`renderer.c3:178-296`);
  - shared-layout fit else build error.
- Flags: `-warnings-as-errors`, `-fvk-use-entrypoint-name`, `-depfile`.
- Migration (R1.2): quad.wgsl + subpixel.wgsl → `quad.slang`, `subpixel.slang`, `common.slang`.
  - `nointerpolation` ≙ `@interpolate(flat)`; manual bilinear + `srgb_decode` kept verbatim.
  - Keep the GPUI attribution comments (`quad.wgsl:54-55,78-79`).
  - wgpu consumes the Slang SPIR-V; pixel A/B vs hand WGSL must be identical → then delete WGSL (open call C).

### 4. Memory allocator: own (default; open call B)
- Small, fixed set:
  - per window: text atlas 2 MiB (`text/atlas.c3:6-7`), image 1 MiB + ≤7 extra pages (`assets/image.c3:7-8,12`),
    quads 1.03 MiB (`scene-capacity.md:23`);
  - plus 2.5B layer pool ≤64 MiB (`blend-layers.md:103-104`).
- Policy: committed resources for textures; one upload ring; one placed heap for the 2.5B pool.
  - Evidence: raw committed probe = 25.6 MiB GPU local vs wgpu 186.9.
- Escalation: D3D12MA / VMA (MIT) if >256 live allocations or a fragmentation regression is measured
  (Vulkan maxMemoryAllocationCount floor 4096).

### 5. Presentation (Windows)
- DComp: `DCompositionCreateDevice` → target for HWND → visual → `CreateSwapChainForComposition`.
  - Flip-discard, 2 buffers, B8G8R8A8_UNORM + sRGB RTV, `DXGI_ALPHA_MODE_PREMULTIPLIED`, Scaling STRETCH.
  - Reference: GPUI D3D11+DComp `.local/gpui-pinned/crates/gpui_windows/src/directx_renderer.rs:118-170,1295-1321`;
    wgpu-hal `dx12/mod.rs:1545-1547` (FLIP_DISCARD with composition).
  - Unlocks transparent backgrounds/materials natively (`engine-materials.md:11-14`).
- Waitable: `FRAME_LATENCY_WAITABLE_OBJECT` + `SetMaximumFrameLatency(1)`
  (https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_3/nf-dxgi1_3-idxgiswapchain2-getframelatencywaitableobject).
  - The handle joins the window wait (`window.c:588` LoopCounters) **only while a frame is pending** → B8 idle
    untouched.
- Occlusion/minimize: zero extent → skip (`renderer.c3:575`); DXGI_STATUS_OCCLUDED → drop frame, no latch.
- DComp unavailable → HWND flip swapchain, opaque (GPUI `disable_direct_composition` `directx_renderer.rs:127-167`).

### 6. Device removed/lost → reuse the no-latch contract (RENDER-10, `tests/renderer/renderer_recovery.c3:1-3`)
- Present/Signal/Map returns DXGI_ERROR_DEVICE_REMOVED/RESET or VK_ERROR_DEVICE_LOST → `GetDeviceRemovedReason` +
  DRED breadcrumbs/page fault to the diag log (https://learn.microsoft.com/en-us/windows/win32/direct3d12/use-dred)
  → set `lost`.
- Next draw: `recover_lost_device` path (`device_recovery.c3:8`, from GPUI `directx_renderer.rs:256-324`):
  retire swapchain → candidate state → swap, same state address, scene kept pending (`renderer.c3:578-584`).
- Test: `ID3D12Device5::RemoveDevice`
  (https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device5-removedevice); Vulkan via a
  fault seam.

### 7. Threading
- Main-thread ownership: device, queue, all recording + submit + present on the UI thread (AGENTS.md).
  Satisfies Vulkan external queue sync.
- No compile thread (blobs embedded). The L3 worker stays an exception needing user OK
  (`engine-startup-idle-budgets.md:117-118`).

### 8. Pipeline cache (conditional, R2.5: only if B3 is over at the G-W pipeline count)
- Raw pipeline creation 0.4-0.6 ms with offline DXIL/SPIR-V (table) vs 109 ms for 2 today
  (`engine-startup-idle-budgets.md:75`) → likely unneeded. L5 (DXBC cache) + L6 (DXC spike) moot.
- If needed:
  - D3D12 `ID3D12PipelineLibrary`: corrupt → E_INVALIDARG, DRIVER_VERSION_MISMATCH, ADAPTER_NOT_FOUND
    (https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device1-createpipelinelibrary);
  - Vulkan `VkPipelineCache`, header checked vs device first
    (https://registry.khronos.org/vulkan/specs/latest/man/html/VkPipelineCacheHeaderVersionOne.html).
- File `%LOCALAPPDATA%\Ptah\<app-id>\pipeline-cache-v1.bin`, replaces the never-built L5 `shader-cache-v1.bin`
  (`engine-startup-idle-budgets.md:128`). Format → §Format.

### 9. Fallback
- Windows: hardware D3D12 FL11_0 → else WARP (`IDXGIFactory4::EnumWarpAdapter`, `System32\d3d10warp.dll`
  present) + diag line `software_adapter`. No wgpu fallback in ship (§11).
- Linux/macOS (E-RHI2): no hardware Vulkan → lavapipe → clear startup error + diag (open call D).
- Software adapter (WARP / lavapipe; VMs, RDP, no GPU) → materials take the solid fallback by default (E-M reduced
  transparency path; Lumen "lite by default"), app may opt back in. Check: R1.3/R1.4 WARP suites + a VM run
  (human-check backlog).

### 10. wgpu work we lose → mitigation
- Auto barriers/state tracking → fixed transition table per pass; GBV in checks.
- WebGPU validation → C3 boundary validation (rects, pitches, counts, handle gen) + debug layer in tests.
- Implicit keep-alive → fence-deferred release queue.
- naga bounds-safe loads → D3D12 out-of-range `Load` returns 0; GBV in checks.
- Surface caps/format negotiation, sRGB view formats → explicit format table + sRGB RTV.
- Staging + 256 pitch alignment → ring math with unit tests.
- Error scopes/lost callback → per-call HRESULT + InfoQueue drain (diag).
- Adapter power preference → EnumAdapterByGpuPreference.
- Portability (GL/Metal) → none / MoltenVK at E-RHI2.

### 11. wgpu role (recommendation: **oracle-only in tests**, open call E)
- After R2.6 the ship build drops `wgpu_native.dll`. Test builds keep the prebuilt v29.0.1.1 (`dependencies.json:7-10`)
  as the oracle backend in `check-*-pixels` (`tests/renderer/backend_pixels.c3:21-24` Auto/DX12/Vulkan cases stay).
- Why not a shipped fallback:
  - its own D3D12 path is weaker: Opaque-only HWND, +238 MiB private (table);
  - WARP already covers "no GPU";
  - one fewer DLL (B5) and no wgpu idle threads (V3);
  - transitive Rust notices unresolved (TOOLS-04, `single-dll.md:11-17`);
  - two shipped backends = double qualification.
- Until R2.6: wgpu stays the shipped default; RHI behind `BackendPreference.RHI_D3D12` (`primitives.c3:5`).
- Non-Windows stays on wgpu until E-RHI2.
- Oracle removal later = user call (golden images frozen first).

## Budgets (vs `engine-startup-idle-budgets.md:70-82`; estimates from the floor table; R1.7 measures)
- B1 FF ≤400: the floor drops ~58 ms (375.8 → 317.7).
- B2/B6 "over P-wg" → baseline becomes P-dx once RHI is default (doc edit L2).
- B3 ≤40: pipelines 0.6 ms each raw → met by construction; measured.
- B4 ≤16: encode cheaper (no validation layer); measured with timestamps R2.4.
- B5 ≤30: −1 DLL in ship.
- B6/B7 memory: −238 MiB private, −161 MiB GPU local vs wgpu-dx12 floor.
- B8 idle: waitable only while pending; no wgpu threads.
- B9 unchanged.
- Never gate on absolute floor numbers (`:82`).

## Format / bump plan
- `src/render/shaders/shaders.lock.json` schema 1 (new): slangc + dxc version/sha256, flags, per-output sha256.
  - Tool bump = lock change in one commit with regenerated blobs.
  - Any flag/schema change → schema 2, regenerate.
- RHI C shim ABI: private, `_v1` symbol suffix (kernel pattern `single-dll.md:41-42`). Change → `_v2` in the same
  commit; no compat shim (same binary).
- Pipeline cache v1 (only if R2.5 runs): 96-byte header:
  - magic `PTPC`, u16 version 1, u16 backend (1 d3d12, 2 vulkan);
  - u32 vendor, u32 device, u64 UMD driver version;
  - 32 B SHA-256 of `shaders.lock.json`;
  - u32 payload bytes, 32 B payload SHA-256, pad.
  - Any header mismatch → discard + rebuild, never migrate. Layout change → `-v2.bin` filename.
- `config/engine-public-modules.json`: never-list gains `gpu::rhi` (note text only, v1 stays).
- Measure JSON: new probe keys `vk`, `wgpu-vk` appended (readers by name).

## Security review
- R1.1 supply chain (reviewer high):
  - slangc/dxc pinned by sha256; bootstrap-only; build-time only; not shipped;
  - blobs committed + hash-locked;
  - `--check` red on drift;
  - dxc runs only on our sources.
- R1.3-R1.6 untrusted-ish inputs at the RHI boundary (reviewer high):
  - every `texture_write`/`readback`/`ring_alloc` checked in C3 before the shim: rect inside texture, pitch ≥
    width·bpp, bytes ≥ pitch·h, counts ≤ caps (QUAD_CAPACITY `primitives.c3:35`, pages ≤7);
  - overflow-checked math; stale handle → fault.
- R2.5 persistence + driver-parsed blob (reviewer high; mirrors L5 `engine-startup-idle-budgets.md:209-217`):
  - caps file ≤8 MiB checked before read; header + payload SHA-256 before the driver sees bytes (drivers may crash
    on corrupt blobs);
  - atomic temp + MoveFileEx;
  - write only after first frame, never from the idle loop;
  - fixtures: truncated, oversize, bad magic, wrong adapter, flipped payload byte → discard + rebuild, no crash.
  - Same-user tamper = binary tamper, not a boundary (documented).
- Diag logs (DRED, InfoQueue): no user content, bounded line count.
- Vulkan implicit layers: third-party DLLs load into the process (EOS entry broken). Not a boundary; record
  `layers_loaded` in diag at E-RHI2.

## File map
- New C3 (`gpu::rhi`): `src/render/rhi/{rhi.c3 (API, Backend table), handles.c3, ring.c3, frame.c3, transitions.c3,
  recovery.c3, scene_renderer.c3}`.
- Generated: `src/render/shaders/generated/shader_layout.c3`.
- Neutral batching: extracted from `renderer.c3:528-563` into `src/render/batches.c3`, used by both renderers.
- New C: `src/platform/windows/native/{rhi_d3d12.c, rhi_dcomp.c, rhi_d3d12.h}`; `tests/abi/rhi_d3d12_abi.c`.
- Shaders: `src/render/shaders/{common,quad,subpixel}.slang`, `generated/*.{dxil,spv}`, `shaders.lock.json`.
  Delete `src/render/wgpu/shaders/*.wgsl` after R1.2.
- Edits:
  - `renderer.c3:12-13` (`$embed` SPIR-V);
  - `readback.c3:22` (`PixelBackend.driver`);
  - `primitives.c3:5` (`RHI_D3D12`);
  - `runtime/window_backend.c3:40` (driver pick);
  - `config/targets.json:51` (C sources; link d3d12, dxgi, dcomp, dxguid);
  - `dependencies.json`;
  - `window.c:588` (waitable).
- Tools/tests: `tools/build-shaders.py` + `tests/tools/test_build_shaders.py`, `tools/check-rhi.ps1`,
  `tests/rhi/{rhi_core,rhi_recovery}.c3`, `tests/renderer/backend_pixels.c3` (+`RhiD3D12`, `RhiWarp` cases).

## Steps: Phase R1 = E-RHI1 core (cap 7, one session each; lands before 1.5P/2.5B/E-M pipelines exist)
R1.1 [O] Shader toolchain.
- Work:
  - pin slangc + dxc;
  - `build-shaders.py`: per-target defines (a), Index-0 patch (b), spirv-val, reflection → C3 layout, lock,
    `--check`.
- Check (security review, supply chain):
  - two runs → identical;
  - flip one blob byte → `--check` red;
  - fixture shader with an off-layout binding → build red;
  - drop patch (b) → wgpu SPIR-V test red.
- Implementation notes (R1.1 done):
  - Pins: `dependencies.json` `slang`/`dxc` (archive sha256 + size + per-file sha256 + notices).
    `python -I tools/fetch-shader-tools.py` → own empty download dir `.local/toolchain/downloads/<name>-<ver>/`,
    size + sha256 before extract, every entry name validated (no abs/drive/`..`/symlink/dup), allowlist-only
    extract with per-file hash + size caps, staging dir renamed into `.local/toolchain/{slang-v2026.22,
    dxc-v1.9.2609}/` last. Not wired into `bootstrap.ps1`: blobs committed → normal builds need no slangc.
  - `tools/build-shaders.py --manifest <dir>/shaders.json [--check|--verify-lock]`: manifest = shared layout
    (texture slots by space/binding/name) + instance stride (+ optional `c3_struct` → `$assert` size) + entries.
    Before every run: tool dirs must hold exactly the pinned files (planted DLL → red) + sha256 match. slangc
    runs argv-only, env `{SystemRoot, PATH=slang dir;System32}`, empty temp cwd, `-dxc-path <dxc dir>`; any
    diagnostic text = red. Reads capped: manifest 64 KiB, source/depfile 1 MiB, reflection 4 MiB, blob 16 MiB.
  - Packing rule (pins doc risk 3): reflection gives location + type only → attributes packed sequentially in
    location order (4-byte formats), locations must be contiguous from 0, every vertex entry must yield the same
    list, packed size ≤ manifest stride (Quad: 128 B attrs + 4 B CPU tail = 132). Optional `c3_fields` (attr →
    struct field) → per-field `$assert $reflect(Quad.<field>).offset`; C3 identifier collisions = build error.
  - Entry-point params/results may carry only varying bindings (or none: SV values); an entry `uniform`
    resource/value sits outside the global parameter list → build error (fixture `off_layout/entry_uniform`).
  - Slot type allowlist: `texture2D` slot = type keys ⊆ {kind, baseShape, resultType, sizes, access}, access
    absent/`read`, sizes = one slot of the target kind. Texture2DArray / Texture2DMS / RWTexture2D / Sampler2D
    reflect the same baseShape + array / multisample / access / combined flags → build error (fixture
    `off_layout/resource_shape`). resultType (texel type) not yet tied to the slot; R1.2 slot kinds add it.
  - spirv-val = option A: `glslang_validateSPIRV` in the hash-checked `slang-glslang.dll` (ctypes, loaded with
    DLL-dir + System32 search only) + version word == 1.5 assert. Laxer vk1.4 env; naga check covers the gap.
  - Lock schema 1 = tools (version, archive + file sha256), flags, per-target profile/defines, patch flag,
    inputs (depfile, manifest-relative) sha256, outputs sha256. Outputs carry no absolute paths.
  - Fixture (not production): `tests/tools/shaders/` (`fixture.slang`, committed `generated/` + lock,
    `off_layout/` negative manifest, `wgpu_spv_check.c`). R1.2 adds `src/render/shaders/shaders.json`.
  - Gates: `tests/tools/test_build_shaders.py` + `test_fetch_shader_tools.py` (tool cases skip with reason if pins absent);
    `pwsh tools/check-shaders.ps1` = `--check` + off-layout red + wgpu DX12/Vk accept patched SPIR-V and reject
    unpatched (`--no-index0-patch`, out-of-tree only).
  - Evidence re-run on the pin (2026-11-13): fix (a) + (b) → naga 0 errors DX12 + Vulkan; without (b) → 2
    errors each (`@blend_src`). Slang v2026.22 still drops Index 0 → patch kept. License texts:
    `third_party/shader-tools.md`.
R1.2 [O] Migrate quad + subpixel to Slang; wgpu renderer consumes SPIR-V.
- Check:
  - every `tools/check-*-pixels.ps1` + `check-backend-pixels.ps1` (Auto/DX12/Vulkan) 0 mismatches vs hand-WGSL
    baseline;
  - pipeline stage ms recorded (B3);
  - slot kinds carry texel/sample type: manifest field + build-shaders `resultType` match (R1.1 open item,
    verifier 2026-11-13); `Texture2D<uint>` on a float slot → build red; per-field `offsetof` asserts for `Quad`;
  - then WGSL deleted.
- From here, new shaders = Slang only.
R1.3 [O] RHI core + D3D12 device.
- Work: C shim, handles, ring, textures, readback, WARP, debug layer/GBV/DRED (diag).
- Check `tests/rhi/rhi_core.c3`:
  - create/release ×1000 → `ReportLiveDeviceObjects` 0;
  - ring wrap + growth;
  - bad rect/pitch/stale handle → fault;
  - same suite under `PTAH_RHI_WARP=1`;
  - debug layer 0 messages;
  - `rhi_d3d12_abi.c` green.
R1.4 [O] Pipelines + passes.
- Work:
  - shared root signature, quad + subpixel (dual-source) PSOs from DXIL;
  - `batches.c3` extraction;
  - `RhiD3D12`/`RhiWarp` pixel cases.
- Check:
  - backend matrix 0 mismatches vs wgpu oracle on HW + WARP (tolerance per open call F);
  - revert transition table entry → GBV error → red.
R1.5 [O] Presentation.
- Work: DComp swapchain, premul, waitable, resize, occlusion; driver pick via `BackendPreference.RHI_D3D12`.
- Check:
  - background pixels + transparent background case (`validation-window-backgrounds.md` scenario);
  - hidden live run trace first_presented;
  - idle harness 0 wakes/30 s (B8);
  - resize storm 200× no leak (private Δ ≤2 MiB, B9).
R1.6 [O] Recovery + multi-window.
- Check:
  - `renderer_recovery` + `device_recovery` + `shared_devices` suites ported to RHI green;
  - `RemoveDevice` mid-run → frame dropped, next draw recovered, DRED line logged;
  - old latching variant → red;
  - 3 windows.
R1.7 [O] Phase end.
- Work: engine SB4-style A/B label `rhi1` vs `wg`, B1-B9 eval, gates, security review.
- Check:
  - `measure-startup-idle.ps1 -Compare wg rhi1` recorded;
  - B3 met;
  - private + GPU local below `wg`;
  - focused gates green;
  - ROADMAP sign-off list.

## Steps: Phase R2 = E-RHI1b (cap 7; each when its feature lands on wgpu, ported same lane)
R2.1 [O] 1.5P path pipeline: root SRV t4 `Curve`. Check: path pixel suites RHI vs oracle (`path-coverage.md:224`).
R2.2 [O] 2.5B: frame texture, placed-heap layer pool, copy, blend variants (`blend-layers.md:74-104`).
- Check: blend pixel suites + pool cap 64 MiB.
R2.3 [O] E-M chain: downsample/Gaussian/composite, static sampler, dynamic CBV (`engine-materials.md:76-111`).
- Check: material pixels within the declared per-suite tolerance.
R2.4 [O] Timestamps + dirty-rect atlas upload.
- Check:
  - timestamps monotone, fed to 4B;
  - upload bytes/frame counter drops on a static-text frame;
  - pixels unchanged.
R2.5 [O] Pipeline cache, **only if B3 is over** at the G-W pipeline count; else record "not needed".
- Check (security review): the §Security fixtures; A/B FF.
R2.6 [S] Ship switch.
- Work:
  - default Windows backend = RHI;
  - wgpu only in test builds;
  - package drops `wgpu_native.dll`;
  - notices updated.
- Check:
  - `dumpbin /dependents` of package exe: no wgpu_native;
  - G-W gate commands green;
  - oracle matrix still runs.

## Phase R3 = E-RHI2 (E5, own step list later, cap 7)
- Vulkan C shim behind the same Backend table (1.3 or 1.2 + dynamic_rendering + sync2; verify MoltenVK).
- Negative-viewport Y; VMA call; VkPipelineCache.
- Commit the scratch raw-Vulkan probe + `floor_probe_log.py` `vk` probe kind.
- Linux lavapipe/no-Vulkan call (D); then wgpu → test-only everywhere.
- VeryaOS (user 2026-11-13: own wlroots compositor) may embed Ptah for compositor chrome → RHI needs external render
  targets: render into / export dmabuf (`VK_EXT_external_memory_dma_buf` + `VK_EXT_image_drm_format_modifier`),
  import into wlroots `wlr_buffer`; explicit sync. Scope: os-shell.md 2b/2c, L5, L7: exportable images (DMA_BUF +
  DRM modifier), SYNC_FD → host syncobj, device by DRM node, CPU-wait fallback; keep `swapchain_*` separate from
  `target_*` in the R1 API so an external target needs no API break.
- Windows Vulkan = dev/debug lane only (table: +31-36 ms/window, +48 MiB private).

## Verification
- Per step: checks above. Phase ends R1.7/R2.6: frozen gates + security review + reviewer high (renderer/threading).
- Pixel oracle = wgpu (test-only), on HW + WARP; tolerance per suite in the suite file, never global.
- Debug layer + GBV in `check-rhi.ps1` (slow lane, not focused). DRED always on in diag builds.
- No IME/a11y/perf qualification claimed (AGENTS.md); second-machine (iGPU) numbers = Q17, not claimed here.

## Roadmap + doc edits (lead)
- ROADMAP.md:
  - :61 → `- [ ] E-RHI design: own thin GPU layer, Slang, D3D12 + DComp; Vulkan vs D3D12 floor probes — gpu-rhi.md`
    (tick when saved + reviewed);
  - :62-63 → `- [ ] E-RHI1 core: Slang toolchain + migration, D3D12 device, DComp present, quad/sprite/subpixel,
    recovery; pixels = wgpu oracle — gpu-rhi.md R1.1-R1.7 (parallel with 1.5P / 2.5B / E-M)`;
  - add after it: `- [ ] E-RHI1b feature pipelines (1.5P, 2.5B, E-M as each lands), timestamps, cache-if-over, ship
    switch (wgpu → test-only on Windows) — gpu-rhi.md R2.1-R2.6`;
  - :74 → `- [ ] E-SB-B budget ladder L1-L3 + L4a (only if over); verdict V1-V5 superseded by E-RHI (user 2026-11-13)
    → R1.7 regression guards — engine-startup-idle-budgets.md SB7-SB13`;
  - :78 → `- [ ] E-RHI2 Vulkan backend (Linux, macOS via MoltenVK) vs wgpu oracle; then wgpu test-only everywhere —
    gpu-rhi.md R3`;
  - Sign-off G-W (:131) add `check-rhi` + `RemoveDevice` recovery case.
- engine-startup-idle-budgets.md:
  - (L1) :132-148 heading → "wgpu verdict criteria — SUPERSEDED 2026-11-13". V1-V5 become R1.7 guards: RHI must
    not exceed the wgpu label on V1/V2; V3 by construction. :143-147 (spike `d3d12-backend.md`, never written)
    → "see gpu-rhi.md";
  - (L2) :74,78 B2/B6 baseline P-wg → P-dx after R2.6;
  - :126-130 L5/L6 → "moot: offline DXIL (gpu-rhi.md §3)"; L7 → "gpu-rhi.md R2.5/R3".
- single-dll.md:
  - :43-57 + D2a/D2b :148-168 → "DROPPED 2026-11-13 → gpu-rhi.md";
  - KD4 FXC moot for ship (oracle keeps the prebuilt default). D1/D3 kernel merge unchanged.
- path-coverage.md:120,145,224, blend-layers.md, engine-materials.md: shader file `quad.wgsl` → `quad.slang`
  after R1.2; WGSL-only features already landed get ported in R2.

## Conflicts (default in brackets)
- 1.5P/2.5B/E-M lanes edit `quad.wgsl` while R1.2 migrates it.
  [R1.1-R1.2 go first; a lane landing earlier writes WGSL and R1.2/R2 ports it under pixel A/B]

## Open calls (defaults taken; user may overrule)
- A Backend split: C shims + C3 policy [default] vs COM from C3.
- B Allocator: own [default] vs D3D12MA/VMA (MIT) now.
- C Hand WGSL: delete after the R1.2 A/B passes [default] vs keep as an independent oracle shader twin.
- D No hardware Vulkan on Linux: hardware → lavapipe (Mesa software Vulkan 1.3, WARP analogue) + diag
  `software_adapter` → clear error + diag [default, lead 2026-11-13] vs error only vs wgpu GL.
- E wgpu end role: test-only oracle [default] vs shipped fallback.
- F Pixel tolerance: exact [default]; DXC vs FXC float drift → ≤1 LSB/channel listed per suite with a reason;
  >1 LSB = bug.
- G Pins: slangc v2026.22 + DXC v1.9.2609 [default] vs SDK 2026.1 copies.

## Attribution
- Ported recovery + DComp setup adapt GPUI `crates/gpui_windows/src/directx_renderer.rs` (Zed Industries,
  Apache-2.0). Keep headers + change notice. Shader ports keep the `quad.wgsl` GPUI comments.
