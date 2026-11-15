# RHI requirements + C ABI contract (E-RHI-REQ)

Status: draft 2026-11-15 (lead). User 2026-11-15: the RHI is built by a separate dedicated project in its own repo,
consumed as a pinned dependency over a C ABI, and must serve **two consumers**: Ptah (this repo, native UI) and
ProjectVortex (`C:\repos\ProjectVortex`, the user's C++ voxel game engine). Ptah's scope here = requirements + ABI
contract only; Ptah integration plan decided later. `gpu-rhi.md` = Ptah's earlier in-repo design, now reference input
(its policy choices move to §Profiles; its mechanism choices feed §Core).

## Problem
- Ptah needs its own GPU layer instead of wgpu (D3D12 + DComp present, driver-floor startup/memory, offline shaders;
  `gpu-rhi.md` §Problem, §Budgets).
- Vortex already has a Vulkan-only RHI (`src/Simulation/VortexRHI/public/Vortex/RHI/Device.h`), but its interface
  leaks Vulkan (`vk::` types, raw pipeline + descriptor calls, `Device.h:119-211`) and lacks compute
  (`next-gen-renderer-roadmap.md:19`).
- Two separate layers = double work on device, memory, sync, presentation, recovery, tooling. One shared RHI also
  makes Ptah-in-Vortex embedding (memory: long-term goal) a shared-device case instead of a cross-API bridge.
- Risk: one layer serving a tiny UI and a 3D engine either bloats the UI or starves the engine. §Principles 2 decides.

## Consumers (evidence; T = today, P = planned)
| Need | Ptah | Vortex |
|---|---|---|
| Backend on Windows | D3D12 FL11_0 + DComp (P, `gpu-rhi.md` §5) | Vulkan 1.3 + VMA (T, D317 `next-gen-renderer-roadmap.md:125`) |
| Other OS | Vulkan Linux, MoltenVK macOS (P, E-RHI2) | Vulkan Linux maybe, no macOS (P, D317) |
| Window/surface | HWND, multi-window, DComp visual, premul alpha, waitable latency 1 (P) | SDL3 window, one swapchain (T, `Device.h` DeviceCreateInfo) |
| Frames in flight | 2 (P, `gpu-rhi.md` §1) | up to 8 slots (T, `VulkanCommandManager.h:54`) |
| Queues | 1 direct (P) | graphics + dedicated upload (T, `UsesDedicatedUploadQueue`); async compute deferred (P, §5) |
| Pipelines | graphics only, ~10, one shared layout (P) | graphics (T) + compute (P 73.1: cull, Hi-Z, light cull, froxels, TAA) |
| Binding | 1 layout: root CBV + 4 SRV table + 1 storage + static sampler (P) | descriptor sets, descriptor indexing, partially bound, update-after-bind, variable count, non-uniform indexing (T, `Device.h:160-173`) |
| Draws | instanced quads `draw(6,n,first)` (P) | indexed MDI, drawIndirectFirstInstance, drawIndexedIndirectCount (T/P, §6 diagram 3) |
| Resources | 2D textures, atlas, upload ring, readback (P) | 2D arrays, 3D (voxel light), depth, cube (point shadows, P 73.4), MSAA field, storage (P) (T, `Descriptors.h:35-55`) |
| Sync | fixed per-pass transition table (P) | pass access kinds → sync2 barriers by executor (P, D316) |
| Queries + debug | timestamps diag-only, DRED (P) | per-pass timestamps + overlay, debug labels, fence/acquire wait ms (T) |
| Device lost | must recover in-process, no latch (P, `gpu-rhi.md` §6) | clean fatal OK (T, `:365`) |
| Threading | main-thread owns all (P, AGENTS.md) | render thread owns device; game thread extracts frames (T, `renderer-ownership.md`) |
| Shaders | Slang offline → DXIL / SPIR-V / WGSL, reflection lock (T, R1.1) | Slang, 44 files, reflection tests (T) |
| Interop | ADOPT host device, EXTERNAL target, fence import/export (P, os-shell.md R-5/R-17/R-18) | raw Vulkan escape hatches (T, `CreateRawVulkanGraphicsPipeline`, `GetFrameCommandBuffer`) |
| Min spec | WARP / lavapipe fallback (P, §9) | GTX 1060 / RX 580, 1080p 60 fps (T, `:21`) |

## Principles
1. **One neutral core + consumer profiles.** The RHI ships mechanism; each consumer picks policy (layouts, frame
   count, queues, ring sizes, barrier strategy). Nothing Ptah-shaped or Vortex-shaped in the core.
2. **Pay for what you use.** Every 3D feature is opt-in at `device_open` (feature mask). Off → no extra device
   extensions/features enabled, no allocations, no threads, no code paths at frame time. Ptah's `gpu-rhi.md`
   §Budgets (B1-B8) are acceptance criteria for the Ptah profile on the shared RHI, measured, not estimated.
3. **C ABI only.** C11 header; no STL, vulkan-hpp, SDL, COM types in signatures. Opaque typed handles, POD descs,
   explicit sizes, status codes. Thin C++ RAII header (Vortex) and generated C3 bindings (Ptah) live on top, outside
   the ABI. Native window = tagged union {HWND, DComp visual target, Wayland, X11, CAMetalLayer, raw `VkSurfaceKHR`}.
4. **Interop both ways.** Adopt a host device + queue (no ownership, never release host objects) and export native
   handles (device, queue, command list/buffer, resource, view) behind a backend-tagged query. Lets Vortex migrate
   pass by pass and lets Ptah render inside any host, RHI-based or not.
5. **Mechanism, not policy.** General pipeline layouts, N queues, N frames in flight, caller-chosen barriers. Ptah's
   single shared root signature / fixed transition table / 4096-entry descriptor ring become Ptah profile values.
6. **Explicit lifetime, checked handles.** `{index, generation}` handles; stale/foreign handle → error status (never
   UB), checks on in optimized builds. Deferred destruction keyed to submission serials. No refcount claims.

## Core API (requirements RQ-n; RHI repo owns the exact shape)
- **RQ-1 Instance/adapter/device.** Enumerate adapters (LUID, vendor, device, driver version, software flag),
  high-performance pick, WARP/lavapipe allowed. `device_open(desc)`: mode OWN | ADOPT; feature mask (§Tiers); queue
  request list; frames-in-flight 1-8; debug/validation + GPU markers flags. Caps + limits query (Vortex
  `DeviceLimits` set + per-feature bools, `Device.h:71-173`).
- **RQ-2 Queues + submission.** Graphics/direct always; optional copy and compute queues (tier). Submission returns a
  monotonic serial; `serial_completed()`; timeline fences with cross-queue wait/signal; frame begin/end helpers that
  report fence-wait + acquire-wait ms.
- **RQ-3 Memory.** Suballocating allocator (VMA / D3D12MA class) with usages {device, upload sequential-write,
  readback, dedicated}; persistently mapped upload ring helper; budget query (DXGI QueryVideoMemoryInfo /
  VK_EXT_memory_budget); per-heap stats for diag. Allocation failure → status, never abort.
- **RQ-4 Resources.** Buffers (vertex, index, uniform, storage, indirect, copy). Textures 1D/2D/2D-array/3D/cube,
  mips, MSAA, depth/stencil, storage; views with format reinterpretation (sRGB view of UNORM). Bounds-checked
  `texture_write(rect, bytes, row_pitch)` + buffer write at the ABI (`gpu-rhi.md` §Security review rules). Debug names.
- **RQ-5 Shaders + pipelines.** Input = precompiled blobs (DXIL, SPIR-V) + reflection; no runtime compiler in the
  RHI. Graphics pipelines (blend incl. premultiplied, depth, raster, MSAA, dynamic rendering, no render-pass
  objects); compute pipelines (tier). Pipeline cache blob in/out with header validation before the driver sees bytes.
- **RQ-6 Binding model.** General layouts: push constants / root constants, per-draw dynamic-offset uniforms,
  descriptor tables/sets, static samplers. Bindless tier: one large shader-visible heap, partially bound,
  update-after-bind, non-uniform indexing (maps to D3D12 SM6.6 heap indexing / Vulkan descriptor indexing).
- **RQ-7 Commands.** Command lists/buffers per thread from per-thread pools; dynamic-rendering passes onto Target
  {SWAPCHAIN, TEXTURE, EXTERNAL}; draw, indexed, instanced, indirect, multi-draw indirect, indirect count (tier);
  dispatch + dispatch indirect (tier); copies; clears; debug label push/pop; timestamp writes + resolve.
- **RQ-8 Synchronization.** Barriers expressed as access-kind transitions {sampled, storage read/write, color att,
  depth att read/write, copy src/dst, indirect args, present} per subresource; backend maps to Vulkan sync2 and
  D3D12 enhanced barriers (legacy ResourceBarrier fallback for Win10 drivers). Optional helper that derives barriers
  from per-pass access declarations (serves Vortex D316 and Ptah's fixed table alike); never mandatory.
- **RQ-9 Presentation.** Swapchain per native window; formats + color space; alpha modes opaque | premultiplied;
  present modes FIFO | mailbox | immediate; frame-latency waitable handle (exposed as OS handle so host loops can
  wait on it only while a frame is pending — Ptah idle budget B8); resize; occlusion/minimize = skip, not error.
  Windows: DComp composition swapchain (D3D12 backend) and HWND flip fallback; Vulkan backend: VkSurface (Win32,
  Wayland, X11, Metal via MoltenVK).
- **RQ-10 Offscreen + readback.** Render to texture; readback(rect) with fence wait (tests, Ptah pixel suites);
  exportable textures + fence import/export (NT handle, fd, SYNC_FD) for embedding (os-shell.md R-5).
- **RQ-11 Device lost.** Detect (DEVICE_REMOVED/RESET, VK_ERROR_DEVICE_LOST) → status LOST on every later call,
  diag payload (removed reason, DRED breadcrumbs + page fault, Vulkan fault info where available). Recovery = caller
  closes + reopens the device and recreates resources; RHI guarantees close-after-lost is safe and leak-free.
  Adopted devices: report LOST to host only. Fault-injection seam for tests (`ID3D12Device5::RemoveDevice`, Vulkan
  shim).
- **RQ-12 Diagnostics.** Validation layer toggle, GPU markers, per-object debug names, bounded diag log callback
  (no user content), implicit-layer list on Vulkan.

## Feature tiers (opt-in mask at `device_open`)
- **T0 UI core** (always): graphics, 1 direct queue, 2D textures + views, upload ring, push/root constants + small
  descriptor tables, premul blend, swapchain/DComp, timestamps, readback, device-lost contract. Ptah needs only T0.
- **T1 3D core:** depth/stencil, MSAA, 2D arrays, 3D, cube, storage buffers/textures, compute pipelines, indirect +
  multi-draw indirect + first-instance, anisotropy.
- **T2 scale:** bindless heap, indirect count, copy queue, async compute queue, timeline cross-queue sync.
- **T3 later (reserved bits, UNSUPPORTED until built):** mesh/task shaders, ray query/RT, VRS, sparse. Vortex rejects
  all for its min spec (`next-gen-renderer-roadmap.md:361-367`); bits keep the ABI stable if that changes.
Each tier: features present in caps → enable; requested but missing → `device_open` fails with which feature, never
silent downgrade.

## Backends + platform order
- D3D12 (Windows; Ptah default) and Vulkan 1.3 (Windows + Linux; MoltenVK macOS; Vortex default) both first-class.
  Both backends are needed **on Windows**, so Vulkan is no longer "before second OS" work.
- Parity rule: every T0-T2 feature on both backends, one conformance suite (§Verification) for both.
- Backend chosen at `device_open`; one process may open both (tests, A/B).
- No WebGPU backend. Ptah keeps wgpu as its pixel oracle in its own tests, outside the RHI.

## Threading
- Device + resource creation/destruction: thread-safe (internally locked; cheap path for main-thread-only users).
- Command recording: any thread, one command list per thread at a time, pools per thread.
- Queue submit + present: externally synchronized by the caller (one thread per queue at a time). Ptah = main thread
  for everything; Vortex = render thread submits, workers record.
- No RHI-owned threads (Ptah B8 idle budget). Optional background pipeline-compile helper = caller-driven.

## Profiles (policy lives in each consumer, listed so the RHI repo can test both)
- **Ptah:** T0 only; D3D12 + DComp premul on Windows; 2 frames; 1 queue; one shared layout (root CBV dyn-offset,
  SRV table ×4, root SRV storage, static linear-clamp sampler); 4096-entry descriptor ring; fixed per-pass
  transition table; latency 1 waitable; WARP fallback; in-process recovery. Acceptance = `gpu-rhi.md` §Budgets B1-B8
  vs the P-dx floor probe.
- **Vortex:** T0-T2; Vulkan backend; up to 8 frame slots; graphics + upload queue (compute queue when its async
  trigger fires, D316); bindless materials; MDI + indirect count; compute cull/Hi-Z/froxel/TAA; pass-declared
  barriers; clean fatal on lost. Acceptance = Vortex slices A-E perf vs its current Vulkan RHI
  (`next-gen-renderer-roadmap.md` §8-§9), no regression on min spec.
- **Ptah inside Vortex (long-term):** Ptah opens in ADOPT mode on Vortex's device + queue, renders T0 into an
  exportable/shared texture or straight into a Vortex pass target; Vortex composites. No cross-API copy.

## ABI + versioning
- `rhi_get_api(version)` returns a function table (pattern: Ptah `engine-abi.md`); struct descs carry `size` first
  field for forward growth; enums append-only; reserved bits → UNSUPPORTED.
- Major bump = new table name; consumers pin by commit in `dependencies.json` (Ptah) / CMake (Vortex).
- Static library + optional DLL; no exceptions across the boundary; no global state besides the instance.
- License compatible with Apache-2.0 (Ptah attribution rules) and Vortex shipping.

## Security (trust boundary = ABI inputs + pipeline-cache files)
- Bound every size/count/rect/pitch at the ABI before backend calls; overflow-checked math; stale handles → status.
- Pipeline cache: size cap before read, header + SHA-256 before the driver sees bytes, discard + rebuild on any
  mismatch, atomic write (`gpu-rhi.md` §Security review R2.5 rules).
- Shader blobs: only from consumer build outputs (hash-locked in each repo); RHI does not fetch or compile.
- Diag logs bounded, no user content. Vulkan implicit layers = third-party code in-process, recorded, not a boundary.
- Each mitigation has a test (fixtures: truncated/oversize/bad-magic cache, out-of-range rect, stale handle).

## Verification (RHI repo)
- Conformance suite per tier, both backends, headless (WARP + lavapipe in CI, hardware on dev machines).
- Pixel tests: readback goldens; Ptah additionally A/Bs its profile vs the wgpu oracle in Ptah's own suites.
- Fault tests: injected device removal, allocation failure, swapchain loss → statuses, no leaks (debug-layer leak
  report clean).
- Perf probes: startup floor (P-dx / P-vk), idle wakeups, per-pass timestamps; Ptah B1-B8, Vortex slice budgets.
- Validation layers clean (incl. `VK_LAYER_VALIDATE_SYNC`, D3D12 GBV) on every suite run.

## Non-goals
- No render graph compiler, scene graph, material system, shader compiler, windowing or input.
- No WebGPU/GL/Metal-native backends (macOS via MoltenVK).
- No hidden policy (implicit barriers, implicit keep-alive, RHI-owned threads).

## Open calls (defaults taken; user may overrule)
- A. Vortex adoption: Vortex D317 says Vulkan-only, stop neutrality work. Default: shared RHI makes adoption
  possible (Vulkan backend + native export = incremental migration); whether/when Vortex adopts is decided in the
  Vortex repo. Ptah makes no Vortex roadmap changes.
- B. Implementation language of the RHI repo: default C++ internally (VMA, D3D12MA, DXGI headers are C++-friendly),
  C ABI outward. Alternative: C3 or C — RHI repo decides.
- C. Device recovery: required capability (close + reopen safe); in-process recovery policy stays in each consumer.
- D. D3D12 floor: FL11_0 + enhanced barriers when available, legacy barriers otherwise (Win10 drivers).
- E. Vulkan floor: 1.3 core (dynamic rendering, sync2, timeline semaphores) for both consumers; Ptah's Linux lane
  inherits it.

## Ptah-side follow-ups (no work scheduled now)
- Integration plan item when the RHI repo has T0 on D3D12: adapter replacing the wgpu renderer behind
  `BackendPreference`, B1-B8 measurement, wgpu kept as oracle.
- Ptah R1.1 Slang toolchain stays; it produces the blobs the RHI consumes.
