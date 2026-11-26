# Rhift: shared RHI requirements + C ABI contract (E-RHI-REQ)

Status: draft 2026-11-15 (lead). Proposed project name: **Rhift** (user 2026-11-15). The RHI is built by a
separate dedicated project in its own repo, consumed as a pinned dependency over a C ABI, and must serve
**two consumers**: Ptah (this repo, native UI) and
ProjectVortex (the user's C++ voxel game engine, Vulkan 1.3). Ptah's scope here = requirements + ABI contract only;
Ptah integration plan decided later. Paths: `ptah:` = Ptah repo, `vortex:` = ProjectVortex repo.
`ptah:docs/architecture/gpu-rhi.md` = Ptah's earlier in-repo design, now reference input (policy → §Profiles;
mechanism → §Core). Self-contained for the RHI project: budget numbers inlined in §Budgets.

## Problem
- Ptah needs its own GPU layer instead of wgpu (D3D12 + DComp present, driver-floor startup/memory, offline shaders;
  `ptah:docs/architecture/gpu-rhi.md` §Problem, §Budgets).
- Vortex already has a Vulkan-only RHI (`vortex:src/Simulation/VortexRHI/public/Vortex/RHI/Device.h`), but its interface
  leaks Vulkan (`vk::` types, raw pipeline + descriptor calls, `Device.h:119-211`) and lacks compute
  (`vortex:docs/architecture/next-gen-renderer-roadmap.md:19`, below `NGR`). Other Vortex refs:
  `VCM` = `vortex:src/Simulation/VortexRenderer/public/Vortex/Renderer/Backends/Vulkan/VulkanCommandManager.h`,
  `Desc` = `vortex:src/Simulation/VortexRHI/public/Vortex/RHI/Descriptors.h`,
  `Own` = `vortex:docs/architecture/renderer-ownership.md`.
- Two separate layers = double work on device, memory, sync, presentation, recovery, tooling. One shared RHI also
  makes Ptah-in-Vortex embedding (long-term user goal) a shared-device case instead of a cross-API bridge.
- Risk: one layer serving a tiny UI and a 3D engine either bloats the UI or starves the engine. §Principles 2 decides.

## Consumers (evidence; T = today, P = planned)
| Need | Ptah | Vortex |
|---|---|---|
| Backend on Windows | D3D12 FL11_0 + DComp (P, `gpu-rhi.md` §5) | Vulkan 1.3 + VMA (T, D317 `NGR:125`) |
| Other OS | Vulkan Linux, MoltenVK macOS (P, E-RHI2) | Vulkan Linux maybe, no macOS (P, D317) |
| Window/surface | HWND, multi-window, DComp visual, premul alpha, waitable latency 1 (P) | SDL3 window, one swapchain (T, `Device.h` DeviceCreateInfo) |
| Frames in flight | 2 (P, `gpu-rhi.md` §1) | up to 8 slots (T, `VCM:54`) |
| Queues | 1 direct (P) | graphics + dedicated upload (T, `UsesDedicatedUploadQueue`); async compute deferred (P, §5) |
| Pipelines | graphics only, ~10, one shared layout (P) | graphics (T) + compute (P 73.1: cull, Hi-Z, light cull, froxels, TAA) |
| Binding | 1 layout: root CBV + 4 SRV table + 1 storage + static sampler (P) | descriptor sets, descriptor indexing, partially bound, update-after-bind, variable count, non-uniform indexing (T, `Device.h:160-173`) |
| Draws | instanced quads `draw(6,n,first)` (P) | indexed MDI, drawIndirectFirstInstance, drawIndexedIndirectCount (T/P, §6 diagram 3) |
| Resources | 2D textures, atlas, upload ring, readback (P) | 2D arrays, 3D (voxel light), depth, cube (point shadows, P 73.4), MSAA field, storage (P) (T, `Desc:35-55`) |
| Sync | fixed per-pass transition table (P) | pass access kinds → sync2 barriers by executor (P, D316) |
| Queries + debug | timestamps diag-only, DRED (P) | per-pass timestamps + overlay, debug labels, fence/acquire wait ms (T) |
| Device lost | must recover in-process, no latch (P, `gpu-rhi.md` §6) | clean fatal OK (T, `NGR:365`) |
| Threading | main-thread owns all (P, AGENTS.md) | render thread owns device; game thread extracts frames (T, `Own`) |
| Shaders | Slang offline → DXIL / SPIR-V / WGSL, reflection lock (T, R1.1) | Slang, 44 files, reflection tests (T) → both on RQ-13 tool |
| Interop | ADOPT host device, EXTERNAL target, fence import/export (P, `ptah:docs/architecture/os-shell.md` R-5/R-17/R-18) | raw Vulkan escape hatches (T, `CreateRawVulkanGraphicsPipeline`, `GetFrameCommandBuffer`) |
| Min spec | WARP / lavapipe fallback (P, §9) | GTX 1060 / RX 580, 1080p 60 fps (T, `NGR:21`) |

## Principles
1. **One neutral core + consumer profiles.** The RHI ships mechanism; each consumer picks policy (layouts, frame
   count, queues, ring sizes, barrier strategy). Nothing Ptah-shaped or Vortex-shaped in the core.
2. **Pay for what you use.** Every 3D feature is opt-in at `device_open` (feature mask). Off → no extra device
   extensions/features enabled, no allocations, no threads, no code paths at frame time. Ptah's §Budgets
   (B1-B8) are acceptance criteria for the Ptah profile on the shared RHI, measured, not estimated.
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
7. **Performance by measurement (user 2026-11-15).** Goal = raw-API speed with Principle 6 checks on. Hot-path CPU
   cost per call (draw, indexed/indirect draw, dispatch, barrier batch, descriptor write, push constants, submit,
   present) ≤ 5% over hand-written raw D3D12 / Vulkan doing the same work, release build, checks on (RQ-OC8; measured
   by the §Verification microbench suite). No per-call heap allocation, locks or hashing on record paths. Each tier
   has GPU frame-time acceptance on its min-spec class (§Feature tiers), not only "no slower than before".

## Core API (requirements RQ-n; Rhift repo owns the exact shape)
- **RQ-1 Instance/adapter/device.** Enumerate adapters (LUID, vendor, device, driver version, software flag),
  high-performance pick, WARP/lavapipe allowed. `device_open(desc)`: mode OWN | ADOPT; feature mask (§Tiers); queue
  request list; frames-in-flight 1-8; debug/validation + GPU markers flags. Caps + limits query (Vortex
  `DeviceLimits` set + per-feature bools, `Device.h:71-173`).
- **RQ-2 Queues + submission.** Graphics/direct always; optional copy and compute queues (tier). Submission returns a
  monotonic serial; `serial_completed()`; timeline fences with cross-queue wait/signal; frame begin/end helpers that
  report fence-wait + acquire-wait ms.
- **RQ-3 Memory.** Strategy per device: COMMITTED (one resource per allocation + caller upload ring; Ptah default:
  raw committed probe 25.6 MiB GPU local vs wgpu 186.9) or SUBALLOC (VMA / D3D12MA class, configurable block size;
  Vortex today; Ptah escalation if > 256 live allocations or measured fragmentation). Usages {device, upload
  sequential-write, readback, dedicated}; placed/aliased heap for a fixed pool (Ptah 2.5B layer pool ≤ 64 MiB);
  transient aliasing: resources placed in one heap with caller-declared lifetime ranges (first/last use) may share
  memory, with the aliasing barrier emitted by the caller or the RQ-8 helper (render-graph transients, Vortex);
  persistently mapped upload ring helper; budget query (DXGI QueryVideoMemoryInfo /
  VK_EXT_memory_budget); per-heap stats for diag. Allocation failure → status, never abort.
- **RQ-4 Resources.** Buffers (vertex, index, uniform, storage, indirect, copy). Textures 1D/2D/2D-array/3D/cube,
  mips, MSAA, depth/stencil, storage; views with format reinterpretation (sRGB view of UNORM). Bounds-checked
  `texture_write(rect, bytes, row_pitch)` + buffer write at the ABI (§Security). Debug names.
- **RQ-5 Shaders + pipelines.** Runtime input = precompiled blobs (DXIL, SPIR-V) + generated layout from RQ-13; no
  runtime compiler in shipped builds. Graphics pipelines (blend incl. premultiplied, depth, raster, MSAA, dynamic rendering, no render-pass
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
  Barriers are submitted as batches (one `barrier(list)` call → one native call), never one native call per
  transition. Split barriers: begin/end pairs (D3D12 split / enhanced sync points, Vulkan events or sync2 stage
  scoping) so transitions overlap unrelated work. Dev-only hazard tracker (§Security) validates them.
- **RQ-9 Presentation.** Swapchain per native window; formats + color space; alpha modes opaque | premultiplied;
  present modes FIFO | mailbox | immediate; HDR output: color spaces sRGB, scRGB (FP16 linear), HDR10 (PQ, BT.2020)
  + HDR metadata (mastering luminance, MaxCLL/MaxFALL) + display capability query (peak/min nits, wide gamut),
  re-queried on monitor change; frame-latency waitable handle (exposed as OS handle so host loops can
  wait on it only while a frame is pending — Ptah idle budget B8); resize; occlusion/minimize = skip, not error.
  Windows: DComp composition swapchain (D3D12 backend) and HWND flip fallback; Vulkan backend: VkSurface (Win32,
  Wayland, X11, Metal via MoltenVK).
- **RQ-10 Offscreen + readback.** Render to texture; readback(rect) with fence wait (tests, Ptah pixel suites);
  exportable textures + fence import/export (NT handle, fd, SYNC_FD) for embedding
  (`ptah:docs/architecture/os-shell.md` R-5).
- **RQ-11 Device lost.** Detect (DEVICE_REMOVED/RESET, VK_ERROR_DEVICE_LOST) → status LOST on every later call,
  diag payload (removed reason, DRED breadcrumbs + page fault, Vulkan fault info where available). Recovery = caller
  closes + reopens the device and recreates resources; RHI guarantees close-after-lost is safe and leak-free.
  Adopted devices: report LOST to host only. Fault-injection seam for tests (`ID3D12Device5::RemoveDevice`, Vulkan
  shim).
- **RQ-12 Diagnostics.** Validation layer toggle, GPU markers, per-object debug names, bounded diag log callback
  (no user content), implicit-layer list on Vulkan.
- **RQ-13 Shader toolchain (Slang; user 2026-11-15).** Slang is the one shader language for the RHI and both
  consumers. The Rhift repo ships an offline tool (CLI + library) that consumers call from their builds:
  - Pinned `slangc` + `dxc` (+ `spirv-val`), fetched by sha256 + size, allowlist extract, exact-file check before
    every run (seed: Ptah R1.1 `ptah:tools/build-shaders.py`, `ptah:tools/fetch-shader-tools.py`).
  - Manifest per consumer (entries, stages, defines, targets, tier) → per-backend outputs: DXIL (D3D12), SPIR-V
    (Vulkan, MoltenVK); optional WGSL for Ptah's wgpu oracle; backend fix-ups applied by the tool, never by hand.
  - Reflection → RHI binding layout (RQ-6) checked against the declared pipeline layout; mismatch = build error.
  - Generated host code: layout/constant/vertex structs + binding slot enums for C (ABI), C++ (Vortex), C3 (Ptah),
    with size/offset static asserts on both sides.
  - Lock file: tool versions + flags + per-output sha256; `--check` red on drift; two runs byte-identical.
  - Shared Slang modules for common code (color/premul, sRGB, packing) importable by both consumers.
  - Dev-only (opt-in, never in ship): Slang API hot reload → recompile + pipeline swap, same validation path.
  - Diagnostics: errors mapped to source file:line; per-target disassembly/stats dump for review.

## Feature tiers (opt-in mask at `device_open`)
- **T0 UI core** (always): graphics, 1 direct queue, 2D textures + mips + views, render-to-texture + copies (Ptah
  2.5B layer pool, E-M blur downsample chain), placed/aliased heap, upload ring, push/root constants, dynamic-offset
  uniform, small descriptor tables, read-only storage buffer (Ptah 1.5P path `Curve` 40 B records), static samplers
  (linear clamp), premul blend, swapchain/DComp, timeline fences, timestamps, readback, device-lost contract.
  Ptah (incl. planned 1.5P paths, 2.5B blend layers, E-M materials) needs only T0. T0 must run on **both**
  backends (Ptah inside Vortex = Vulkan on Windows).
- **T1 3D core:** depth/stencil, MSAA, 2D arrays, 3D, cube, read-write storage buffers/textures, compute pipelines,
  indirect + multi-draw indirect + first-instance, anisotropy, wave/subgroup ops (SM6.0 / Vulkan subgroup
  basic+vote+ballot+arithmetic+shuffle), 16-bit storage + FP16/INT16 shader types, 64-bit integer buffer atomics.
- **T2 scale:** bindless heap, indirect count, copy queue, async compute queue, timeline cross-queue sync, buffer
  device address (Vulkan BDA / D3D12 GPU virtual address as root/raw pointer), descriptor buffers
  (VK_EXT_descriptor_buffer; D3D12 maps to SM6.6 directly indexed heaps), transient aliasing (RQ-3).
- **T3 next-gen (each feature its own bit; specified now, UNSUPPORTED until built):** mesh/task shaders;
  device-generated commands (VK_EXT_device_generated_commands / D3D12 ExecuteIndirect incl. state changes);
  ray query + ray-tracing pipelines + acceleration structures (build, update, compaction, instancing); shader
  execution reordering; opacity micromaps; VRS (per-draw + image); sparse/tiled resources; sampler feedback;
  64-bit image atomics (visibility-buffer raster).
- **T4 frontier + vendor (each its own bit; built or bridged through NRI per RQ-OC7):** D3D12 work graphs (+ Vulkan
  equivalent when ratified); cooperative vectors / matrices (neural shading); upscalers DLSS-SR/RR, FSR, XeSS,
  MetalFX (needs native Metal, RQ-OC10); frame generation (DLSS-FG, FSR-FG); low latency (NVIDIA Reflex, AMD Anti-Lag 2).
- Tiers = named bundles; the `device_open` mask is **per feature bit**, so a consumer takes T1 + chosen T3 bits
  without the rest. Feature present in caps → enable; requested but missing → `device_open` fails naming the
  feature, never silent downgrade. Consumers own fallback policy (e.g. Vortex min spec: compute raster when mesh
  shaders are absent); the RHI never emulates a missing feature.
- Min-spec class per feature (to verify by Rhift research before each tier's build; GPU generations, not exact SKUs):
  | Feature | Lowest class (NVIDIA / AMD / Intel) |
  |---|---|
  | T0, T1 (incl. wave ops, 16-bit storage, 64-bit buffer atomics) | Pascal / Polaris / Gen9 (Vortex min spec GTX 1060 / RX 580) |
  | FP16 arithmetic at full rate | Turing / Vega / Gen11 (Pascal consumer = slow FP16: storage yes, math via FP32) |
  | T2 BDA, bindless, async compute, copy queue | Pascal / Polaris / Gen9 |
  | T2 descriptor buffers | verify per vendor driver |
  | T3 mesh/task, RT, VRS, sampler feedback | Turing / RDNA2 / Arc |
  | T3 SER, opacity micromaps | Ada (hardware) / verify AMD + Intel |
  | T3 64-bit image atomics, device-generated commands | verify per vendor driver |
  | T4 work graphs | Ampere / RDNA3 (SM6.8) — verify |
  | T4 cooperative vectors | RTX-class tensor hardware — verify (spec still moving) |
  | T4 DLSS-SR/RR, Reflex | Turing (DLSS) / Maxwell+ (Reflex), NVIDIA only |
  | T4 FSR, XeSS (DP4a) | any T1 GPU |
  | T4 DLSS-FG / FSR-FG | Ada / any T1 GPU |
- Per-tier acceptance (Principle 7): T0 = Ptah §Budgets; T1-T2 = Vortex slice frame budgets on its min spec once
  baselined (`NGR` §8-§9); T3-T4 = each feature's pass A/B vs its fallback path on the lowest class that has it.
- Principle 2 holds: bits off → no extensions, features, allocations, threads or code paths at frame time. Ptah
  (T0 only) pays nothing for T1-T4.

## Backends + platform order
- D3D12 (Windows; Ptah default) and Vulkan 1.3 (Windows + Linux; MoltenVK macOS; Vortex default) both first-class.
  Both backends are needed **on Windows**, so Vulkan is no longer "before second OS" work.
- Parity rule: every T0-T2 feature on both backends, one conformance suite (§Verification) for both.
- Backend chosen at `device_open`; one process may open both (tests, A/B).
- **Backend scope (user 2026-11-15): D3D12 + Vulkan only.** Native Metal = possible later backend (RQ-OC10);
  macOS runs on Vulkan via MoltenVK until then.
- No D3D11 backend: every Windows 10+ GPU Ptah/Vortex target has D3D12 FL11_0, and WARP covers software fallback.
- No WebGPU / GL backend: no web or GL target planned. Ptah keeps wgpu as its pixel oracle in its own tests,
  outside the RHI.
- Metal-ready core: core ABI concepts must map to Metal 4 without redesign (explicit barriers → Metal 4 barriers,
  descriptor tables / bindless → argument tables, heaps/placed resources → MTLHeap + residency sets, timeline fences
  → MTLSharedEvent, CAMetalLayer already in the window union). Anything Vulkan/D3D12-only stays behind a feature bit.

## Threading
- Device + resource creation/destruction: thread-safe (internally locked; cheap path for main-thread-only users).
- Command recording: any thread, one command list per thread at a time, pools per thread. Each command list
  records its recording thread id; a call from another thread → error status (cheap check, on in optimized
  builds, Principle 6).
- Queue submit + present: externally synchronized by the caller (one thread per queue at a time). Ptah = main thread
  for everything; Vortex = render thread submits, workers record.
- No RHI-owned threads (Ptah B8 idle budget). Optional background pipeline-compile helper = caller-driven.

## Profiles (policy lives in each consumer, listed so the Rhift repo can test both)
- **Ptah:** T0 only; D3D12 + DComp premul on Windows; 2 frames; 1 queue; one shared layout (root CBV dyn-offset,
  SRV table ×4, root SRV storage, static linear-clamp sampler); 4096-entry descriptor ring; fixed per-pass
  transition table; latency 1 waitable; WARP fallback; in-process recovery. Acceptance = §Budgets B1-B8
  vs the P-dx floor probe.
- **Vortex:** T0-T2; Vulkan backend; up to 8 frame slots; graphics + upload queue (compute queue when its async
  trigger fires, D316); bindless materials; MDI + indirect count; compute cull/Hi-Z/froxel/TAA; pass-declared
  barriers; clean fatal on lost. Acceptance (planned: Vortex slices have no passing baseline yet and its budgets are
  provisional, `NGR` §8-§9) = slices A-E no slower than its current Vulkan RHI on min spec.
- **Ptah inside Vortex (long-term):** Ptah opens in ADOPT mode on Vortex's Vulkan device, renders T0 into a
  texture Vortex owns or exports, or straight into a Vortex pass target; Vortex composites. No cross-API copy.
  Submission: Ptah records command lists and hands them back with fence wait/signal values; the host render thread
  submits on its own queue (adopted queue = host-synchronized; Ptah never submits on it from its UI thread).

## Budgets (Ptah profile acceptance; from `ptah:docs/architecture/engine-startup-idle-budgets.md`)
Measured on the same machine against floor probes; never gate on absolute numbers across machines. Floor probe P-dx
(raw D3D12 + DComp app) vs P-wg (wgpu): first frame ~318 vs ~376 ms; private -238 MiB, GPU local -161 MiB.
| ID | Budget |
|---|---|
| B1 | app start → first frame median ≤ 400 ms, p95 ≤ 550 ms (goal ≤ 250) |
| B2 | engine startup above the floor probe, median ≤ 120 ms |
| B3 | pipeline creation before first frame ≤ 40 ms warm (~10 pipelines; raw creation ~0.4-0.6 ms each) |
| B4 | first-frame CPU (build + layout + encode + submit) ≤ 16 ms |
| B5 | pre-main ≤ 30 ms (DLL count matters: RHI as static lib or inside the one engine DLL) |
| B6 | idle over floor: working set ≤ +48 MiB, private ≤ +64 MiB, GPU local ≤ +16 MiB |
| B7 | per extra window: startup ≤ 60 ms, private ≤ 32 MiB, WS ≤ 24 MiB, GPU ≤ 16 MiB |
| B8 | settled idle ≤ 0.1 wakes/s, 0 presents, CPU ≤ 2 ticks / 30 s → no RHI threads; waitable only while pending |

## ABI + versioning
- `rhift_get_api(version)` (C symbol prefix `rhift_`, header `rhift.h`) returns a function table (pattern: Ptah `engine-abi.md`); struct descs carry `size` first
  field for forward growth; enums append-only; reserved bits → UNSUPPORTED.
- Major bump = new table name; consumers pin by commit in `dependencies.json` (Ptah) / CMake (Vortex).
- Static library + optional DLL; no exceptions across the boundary; no global state besides the instance.
- License compatible with Apache-2.0 (Ptah attribution rules) and Vortex shipping.

## Security (trust boundary = ABI inputs + pipeline-cache files)
- Bound every size/count/rect/pitch at the ABI before backend calls; overflow-checked math; stale handles → status.
- Pipeline cache: size cap (8 MiB) before read; header (magic, version, backend, vendor, device, driver version,
  shader-lock hash) + payload SHA-256 checked before the driver sees bytes (drivers may crash on corrupt blobs);
  discard + rebuild on any mismatch; atomic temp + rename; written only after first frame.
- Shader blobs: only from consumer build outputs (hash-locked in each repo); runtime never fetches or compiles.
- RQ-13 tool = supply chain: pinned + hashed compilers, build-time only, not shipped; dev hot reload only in dev
  builds and only from local sources.
- Diag logs bounded, no user content. Vulkan implicit layers = third-party code in-process, recorded, not a boundary.
- GPU-side robustness: opt-in `ROBUST` bit, on by default whenever the bindless tier is enabled. Vulkan:
  robustBufferAccess2 + robustImageAccess2 + nullDescriptor; D3D12: bounds-checked descriptor-table views instead of
  raw root descriptors for any index a shader computes. Out-of-range bindless index → defined result (zero / null
  descriptor), not UB. BDA (T2) pointers bypass robustness by nature: documented, and dev builds wrap them with a
  shader-side bounds assert from the RQ-13 tool.
- Dev-only hazard tracker (never in ship builds, zero cost when off): per-subresource state per command list,
  checks declared barriers (RQ-8) at submit, reports missing/redundant transitions and aliasing overlaps with pass
  debug labels.
- ABI fuzz target: every `rhift_` entry point with random descs/handles/sizes on the None + WARP backends; 1e6
  iterations clean at merge (Ptah convention), corpus kept in repo.
- Each mitigation has a test (fixtures: truncated/oversize/bad-magic cache, out-of-range rect, stale handle,
  wrong-thread command list, out-of-range bindless index reads zero under ROBUST).

## Verification (Rhift repo)
- Conformance suite per tier, both backends, headless (WARP + lavapipe in CI, hardware on dev machines).
- Pixel tests: readback goldens; Ptah additionally A/Bs its profile vs the wgpu oracle in Ptah's own suites.
- Fault tests: injected device removal, allocation failure, swapchain loss → statuses, no leaks (debug-layer leak
  report clean).
- Perf probes: startup floor (P-dx / P-vk; P-nri comparison, RQ-OC7), idle wakeups, per-pass timestamps; Ptah B1-B8, Vortex slice budgets.
- Microbench suite (Principle 7): each hot-path call vs a raw D3D12 / Vulkan twin doing the same work, release
  build, checks on; red if > 5% CPU over raw (RQ-OC8). Same suite runs against NRI where it has the call.
- Hardware matrix: each T1-T4 feature runs its conformance + perf tests on the lowest class in §Feature tiers
  before it leaves UNSUPPORTED; lower classes must fail `device_open` cleanly.
- Validation layers clean (incl. `VK_LAYER_VALIDATE_SYNC`, D3D12 GBV) on every suite run.
- Shader tool (RQ-13): two runs byte-identical; flipped output byte → `--check` red; off-layout binding → build red;
  planted DLL in tool dir → red; generated C / C++ / C3 structs pass size + offset asserts in each language.

## Non-goals
- No render graph compiler, scene graph, material system, runtime shader compiler in ship, windowing or input.
- No D3D11, WebGPU or GL backends. No native Metal backend for now (macOS via MoltenVK; RQ-OC10).
- No hidden policy (implicit barriers, implicit keep-alive, RHI-owned threads).

## Open calls (defaults taken; user may overrule; RQ-OC IDs avoid clashing with gpu-rhi.md A-E)
- RQ-OC1 Vortex adoption: decided (user 2026-11-15) — Vortex adopts the shared RHI. Its D317 (Vulkan-only, stop
  neutrality work) assumed neutrality was unneeded; a second consumer changes that. Migration = incremental via the
  Vulkan backend + native export; the Vortex-side plan lives in the Vortex repo. Ptah makes no Vortex roadmap changes.
- RQ-OC2 Implementation language: reverses `gpu-rhi.md` open call A (thin C shims + C3 policy, chosen for an
  in-repo layer). Default now: Rhift repo decides internally (C, C++ or C3); ABI stays C. Budget impact: C++ must link
  the CRT statically or share the host's, add no DLL (B5), no exceptions/RTTI across the ABI.
- RQ-OC3 Allocator: keeps `gpu-rhi.md` open call B for Ptah (own committed + ring) via RQ-3 COMMITTED; SUBALLOC
  (VMA / D3D12MA, MIT) for Vortex now. Budget impact: default SUBALLOC block sizes would breach B6/B7 GPU local
  (+16 MiB) → block size configurable per device.
- RQ-OC4 Device recovery: required capability (close + reopen safe, leak-free); in-process recovery policy stays in
  each consumer.
- RQ-OC5 D3D12 floor: FL11_0 + enhanced barriers when available, legacy barriers otherwise (Win10 drivers).
- RQ-OC6 Vulkan floor: 1.3 core (dynamic rendering, sync2, timeline semaphores) for both consumers.
- RQ-OC7 Build own vs NVIDIA NRI (user 2026-11-15): decided — **build own Rhift**; NRI
  (`github.com/NVIDIA-RTX/NRI`, MIT, v192 2026-11-12) = reference, comparison probe, optional T3/T4 bridge. Not the base.
  - NRI covers: C-compatible headers, static lib, D3D12 + Vulkan + MoltenVK + Metal 4, D3D12/VK wrapper (adopt)
    extensions, explicit barriers (enhanced on D3D12, sync2 on VK), explicit memory + VMA/D3D12MA helpers,
    DXIL/SPIR-V blobs only, swapchain (HWND/X11/Wayland/Metal, WAITABLE flag), RT, mesh shaders, upscalers, Reflex.
  - Why own: Principle 6 checked handles + RQ-11 close-after-lost leak-free + §Security bounds/cache validation must be
    core contract (NRI = raw pointers, lost = diagnostics only); Principle 2 + B5/B6/B8 enforced by design, not proven
    against a broad compiled-in feature set; DComp composition + premul (RQ-9) first-class (absent in NRI); append-only
    ABI (§ABI) not stacked on a fast-moving upstream (v191 → v192 in 2 weeks); RQ-10 dmabuf/SYNC_FD export shaped for
    os-shell / VeryaOS. Dev time not a factor (user rule).
  - NRI's real edge = driver hardening across vendors/driver versions. Mitigation: port backend workarounds case by
    case with MIT attribution (§Attribution rules as for GPUI ports); consult NRI D3D12/VK mappings when building RQ-6
    binding + RQ-8 barriers.
  - Comparison probe: P-nri (NRI D3D12 floor app) beside P-dx / P-vk in §Verification perf probes; Rhift T0 must be no
    worse than P-nri on B1/B2/B5/B6/B8 on the same machine.
  - T3/T4 bridge (optional): Rhift feature bits backed by NRI upscaler / low-latency / RT extensions through
    native-handle export (Principle 4), chosen per feature vs building it (RQ-OC9). Unverified: NRI wrapper function
    names for adopt + export, NRI API break rate.
- RQ-OC8 CPU overhead bound (Principle 7): default ≤ 5% over raw API per hot-path call, release build, checks on.
  If a Principle 6 check alone breaches it, fix the check's cost (cheaper layout, batching); never turn the check off
  in optimized builds. User may tighten or loosen the number.
- RQ-OC9 Next-gen scope (user 2026-11-15): T3 + T4 specified now (per-feature bits, min-spec classes) instead of
  reserved; built on Vortex demand or when a Ptah feature needs one. Supersedes the old "T3 later, reserved" line.
  Vortex's min-spec rejection (`NGR:361-367`) now means "fallback required", not "never".
- RQ-OC10 Native Metal backend: deferred, possible later (user 2026-11-15). Trigger: MoltenVK measurably misses a
  macOS budget or blocks a needed feature (Metal 4 / MetalFX). Then: RQ-13 tool adds Metal output (Slang → MSL or
  Metal IR) and the conformance suite gains a Metal column. MetalFX (T4) is unavailable until then.

## Ptah-side follow-ups (no work scheduled now)
- Integration plan item when the Rhift repo has T0 on D3D12: adapter replacing the wgpu renderer behind
  `BackendPreference`, B1-B8 measurement, wgpu kept as oracle.
- Ptah R1.1 Slang toolchain = seed for RQ-13; once the Rhift repo ships the tool, Ptah moves its manifests onto it
  and retires its own copy (WGSL oracle output kept).
