# Rhift roadmap

Requirements: `docs/architecture/rhift-requirements.md` (E-RHI-REQ). Language C3, no stdlib, own PAL.
Each step: builder (worktree) → gate green → merge; max 2 lanes. Review deferred to H Hardening.

## M0 Foundation (design `docs/architecture/m0-foundation.md`)
- [x] 0.1 Feasibility slice: C3 static lib → C11 link; C3 → D3D12 COM on WARP; C3 → vulkan-1 (1.3 device)
- [x] 0.2 Repo build + gate (`tools/check.ps1`, pinned C3 + stdx fetch/verify)
  - From 0.1: Windows SDK 10.0.26100.0 + root and Vulkan SDK 1.4.341.1 pins duplicated in `tools/lib/msvc.ps1`,
    `tools/bindings/{d3d12,vulkan}.py`, `probes/feasibility/run.ps1` → move into `dependencies.json`.
  - From 0.1: drop load-time `dbghelp.dll` import (try `--panicfn`, `--use-stdlib=no`, else delay-load, M0-OC5).
  - From 0.1: lib-embedded `/EXPORT:rhift_get_api` makes static hosts re-export it → fix: static exports nothing, DLL via `.def` (M0-OC6).
  - From 0.1: C3-host link test (C3 program + own stdlib linking the Rhift static lib) into the gate.
- [x] 0.2b No-stdlib probe + platform interface (PAL): `--use-stdlib=no`, no stdx; pass → C3 stays, fail → C11 (M0-OC8)
- [x] 0.2c Linux via WSL Ubuntu 24.04 (gcc 13, glibc headers, Mesa 25.2.8 lavapipe): pinned linux c3c, POSIX PAL
  externs + layouts checked by gcc (like kernel32_check), nostd harness + tests run on Linux, Vulkan probe on lavapipe;
  gate step when WSL present (skip with reason otherwise). Runs as 2nd lane after 0.3, parallel to M1.
- [x] 0.3 ABI core on None backend: `rhift.h`, status, size-first descs, Handle64 (own table), checked handles, thread check
  - Opt-in instance flag: restore host crash handler (M0-OC7) — moot if 0.2b passes.
  - Later (on trouble): gate kills timed-out grandchildren via Windows job objects.
- [x] 0.4 Binding generators: D3D12 / DXGI / DComp COM slots, Vulkan from vk.xml; layout tests
  - From 0.1: `vulkan.py` api filter (vulkansc skip) everywhere + `supported="disabled"` extensions; cl check of
    generated fn signatures (COM aliases, Vulkan externs).
- [ ] 0.5 ABI fuzz harness (None backend, 1e6 at merge) → moved to H.3

## Lane S: RQ-13 shader tool (design `docs/architecture/rq13-shader-tool.md`; parallel to M0)
- [x] S1 Pins + fetch (slangc, dxc, spirv-val), tool-dir exact-file check
- [x] S2 Manifest compile → DXIL + SPIR-V, fix-ups, spirv-val, lock + `--check`, determinism
- [x] S3 Reflection → layout model, declared pipeline layouts, off-layout fixtures red
- [x] S4 Generated host code C / C++ / C3 with size + offset asserts
- [ ] S5 Shared Slang modules, dump; dev hot reload later

## M1 T0 on D3D12 (design `docs/architecture/m1-d3d12-t0.md`; P/F cut + build order there)
- [x] 1.1 (P) Instance/adapters/device open (OWN), WARP, caps + limits, debug layer + DRED flags (RQ-1, RQ-12)
- [x] 1.2 (P) Queues, submission serials, timeline fences, frame begin/end + wait ms (RQ-2)
- [ ] 1.3 Serial-keyed deferred retire; close-after-lost leak-free drain
- [x] 1.4 (P, as 1.5a) Memory COMMITTED + placed heap + upload ring + budget query (RQ-3)
- [x] 1.5 (P, as 1.5a) Buffers, 2D textures, views, bounded `texture_write` / buffer write (RQ-4, §Security)
- [ ] 1.6 RQ-13 shader tool = Lane S (S1-S4 done before 1.7)
- [x] 1.7 (P) Pipeline layouts (root constants, dyn-offset CBV, tables, static samplers) + graphics pipelines (RQ-5, RQ-6 T0)
- [x] 1.8 (P) Command lists + per-thread pools, dynamic-rendering passes, draws, copies, clears, labels, timestamps (RQ-7)
- [x] 1.9 (P) Barriers: access-kind batches, enhanced + legacy, split barriers, optional pass helper (RQ-8)
- [x] 1.10 (P, user ran demo 2026-11-15: triangle OK) Presentation: HWND flip + DComp composition, premul, waitable latency, resize/occlusion (RQ-9 T0)
- [x] 1.11 (P) Offscreen + readback, pixel goldens (RQ-10 part)
- [ ] 1.12 Device lost: detect, LOST latch per call, DRED payload, fault injection, recovery test (RQ-11)
- [ ] 1.13 Pipeline cache: SHA-256 (own impl), header validation, fixtures (§Security)
- [ ] 1.14 Perf: P-dx / P-nri floor probes, Ptah B1-B8, microbench vs raw ≤ 5% (Principle 7); flat table + lock-free read if lookup > budget

## V Vulkan triangle prototype (after M1 triangle; user 2026-11-15)
- Same path as M1 up to triangle + readback golden, on Vulkan (Windows + lavapipe on Linux), lane S SPIR-V.
- ABI changes Vulkan forces land here, before H.
- V trailing lane (lead 2026-11-15): each M1 P step mirrored on Vulkan right after it lands. [x] VK-1.1 device open.
- [x] VK-1.2 Vulkan queues/submit/serials/timeline wait (add `vulkan::` arms to `backend_queue_*` in `src/rhift/backend.c3`); re-enable `test_two_devices` + queue.c on Vulkan
- [x] VK-1.1b ABI fit fixes F1-F8 (m1 doc impl notes VK-1.1): uuid, adapter flags T0, vram = device-local, vendor id doc, copy-align caps semantics, T0 floor check both backends, D3D12 missing-layer → WARNING
- [x] VK-1.5a Vulkan memory types (UPLOAD host-visible|coherent, READBACK host-cached), buffers, 2D textures, views; gate Vulkan steps build tests/c/gpu/resource.c
- [x] VK-1.7 Vulkan set layouts + VkPipelineLayout (dyn-offset UB within limit), SPIR-V modules by entry, dynamic rendering formats, dynamic viewport/scissor; gate Vulkan steps build tests/c/gpu/pipeline.c
- [x] VK-1.8 Vulkan command lists/passes/draws/copies/barriers (sync2); negative-height viewport (ABI = D3D y-up); culled-triangle golden confirms front face
- [x] 1.7b Bind groups (P) (D3D12 + Vulkan together): per m1 1.7 + M3 doc "Design now for 1.7b" + M4 F13 (one device-wide shader-visible heap); triangle samples a texture, golden
- [x] VK-1.10 Vulkan present (Win32 surface; Xlib / XCB / Wayland compiled; suboptimal / out-of-date); gate Vulkan lists add present
- [ ] V.1 Instance/device/queues/fences/memory/buffers/textures (M1 1.1-1.5 equivalents)
- [ ] V.2 Pipeline layouts + pipelines + command lists + barriers (1.7-1.9 equivalents)
- [ ] V.3 Present (Win32 surface; Wayland/X11 compiled) + offscreen readback golden, same golden as D3D12

## H Hardening (after V: prototype = triangle + golden on D3D12 and Vulkan; user 2026-11-15)
- Order (user 2026-11-16, D1-D8 defaults OK; design `docs/architecture/h0-defaults-and-2.4-abi.md`):
  2.4a-h (pre-freeze ABI shapes) → H0b-f (defaults) → H.1-H.3 (review + fuzz final ABI once). One rhift.h lane;
  H0f (internal only) may run as 2nd lane.
- [x] 2.4a caps tail (= H0a) (P) · [x] 2.4b B1 copy struct (both entries) (P) · [x] 2.4c B2+F16 pool desc (P) · [x] 2.4d layout
  family (B3/F9-F12/B9/B10) · [x] 2.4e barrier family (B4/F5/F7/F18, legacy honours DISCARD) · [x] 2.4f B5 colour
  target 40 B · [x] 2.4g contract + reserve text (P) (F1-F4, F6, F8, F13-F15, F17, B8) · [x] 2.4h B6+B7 floor + F12 probe (P)
- [x] H0b enhanced barriers auto + LEGACY flag (P) · [x] H0c clear value + view casting (P) · [x] H0d present (waitable, modes,
  DComp, premul, SUBOPTIMAL tail) · [x] H0e debug toggles (P) (sync val, GBV/GPU-AV, DRED) · [x] H0f internals (P) (waiter
  pool grows, chained CPU heaps, lazy adapter probe)
- [x] H.1 Reviewer + fresh verifier over everything since 0.2b, both backends; fix findings
- [ ] H.2 Deferred findings: S1 third verify (never finished), 0.2b gate containment/isolation if not landed
- [ ] H.3 0.5 fuzz harness + security review (ABI input, pipeline cache, shader fetch)

## M2 T0 on Vulkan (parity)
- [ ] 2.1 Vulkan backend rest of 1.1-1.12 beyond V (lost, cache, etc.), lavapipe in CI (M0-OC4)
- [ ] 2.2 One conformance suite both backends, validation clean (sync validation, GBV)
- [ ] 2.3 Dev-only hazard tracker (§Security)
- [ ] 2.4 Pre-freeze ABI prep for T1 + T2 (both backends, shapes only, bits stay UNSUPPORTED): M3 doc B1-B12 + M4 doc
  F1-F18 RESERVE / CONTRACT items, per M4 "Reconciliation with M3". Moved before H.1 as 2.4a-h (user 2026-11-16, D1).

## M3 T1 3D core (design `docs/architecture/m3-t1.md`; both backends per step; after M2 + 2.4)
- M3a raster: [ ] 3.1 feature bits + caps probe + adapter_features · [ ] 3.2 blob feature scan (+ byte-wise reads) ·
  [ ] 3.3 depth · [ ] 3.4 stencil + comparison samplers · [ ] 3.5 copies / mips / clears · [ ] 3.6 arrays / 3D / cube ·
  [ ] 3.7 samplers + anisotropy · [ ] 3.8 MSAA + resolve
- M3b compute: [ ] 3.9 compute + RW storage + ROBUST · [ ] 3.10 storage textures · [ ] 3.11 indexed / indirect / MDI ·
  [ ] 3.12 subgroups · [ ] 3.13 16-bit + int64 atomics · [ ] 3.14 Vortex scenes + perf · [ ] 3.15 validation sweep + sign-off
- Found by planner: D3D12 SM query seeded 6.0 (`d3d12/device.c3:93`) → never reports > SM 6.0; fix in 3.1.

## M4 T2 scale (design `docs/architecture/m4-t2.md`; both backends per step)
- M4a: [ ] 4.0 T2 probe + bit map (answers F12 heap/set coexistence) · [ ] 4.1 recording without instance mutex ·
  [ ] 4.2 COMPUTE + COPY queues · [ ] 4.3 fences + cross-queue timeline · [ ] 4.4 queue ownership + CONCURRENT ·
  [ ] 4.5 own suballocator (C3 port of OffsetAllocator, u32-in-block offsets, CPU-side metadata) + heaps (+ allocator guards below) · [ ] 4.6 upload streaming · [ ] 4.7 indirect count · [ ] 4.8 buffer device address
- M4b: [ ] 4.9 bindless arrays · [ ] 4.10 descriptor-heap mode · [ ] 4.11 transient aliasing · [ ] 4.12 residency +
  budget · [ ] 4.13 Vortex-shaped perf acceptance
- Min spec: only RTX 5090 here → GTX 1060 / RX 580 runs = user sign-off item (M3-OC3, M4-OC7; costs money).
- Allocator = C3 port of Aaltonen's OffsetAllocator (user 2026-11-15): metadata CPU RAM only, u32 offset in block +
  64-bit block base, pool unit = alignment, >4 GiB → dedicated, node cap host-settable. Design: m4-t2.md 4.5.
- Allocator guards (user 2026-11-15, own allocator vs VMA / D3D12MA risk), land in 4.5 / 4.6:
  1. Heuristics audit of VMA + D3D12MA source (MIT, attribute): every memory-type / dedicated / granularity /
     non-coherent-atom / fallback / budget / ReBAR / UMA rule → ported + tested, or skipped with reason.
  2. Debug validator: live-range overlap assert per alloc (CPU shadow ranges, works for DEVICE_LOCAL), guard bytes +
     poison on free only for host-visible blocks (DEFAULT / device-local can't be CPU-checked); on in gate.
  3. A/B probe vs real VMA (probes/, outside src/): replay Vortex-shaped streaming trace; fragmentation, block count,
     alloc/free time, peak VRAM; ours within agreed margin of VMA or gap explained.
  4. Soak: hours of streaming churn on 5090 (manual opt-in); fragmentation + allocation count must plateau.
  5. Defrag not in M4; trigger = A/B or soak shows fragmentation growth → add moving defrag step.
- User approved 2026-11-15: both backends per step (M3-OC2), min-spec = 5090 + DB evidence then sign-off run (M3-OC3 / M4-OC7), own allocator = OffsetAllocator port, option b (M4-OC8), reviewer per step in M3 (M3-OC16).

## M5 interop (ADOPT, export, fence import/export, Ptah-in-Vortex)
- Step list written when M4 closes. T4 bits: specified, UNSUPPORTED until a consumer trigger (RQ-OC9).

## M6 T3 next-gen (user 2026-11-15: planned, not trigger-gated; overrides RQ-OC9 for T3)
Needs M3 (compute, storage) + M4 (BDA, bindless). Design doc `docs/architecture/m6-t3.md` at M4 end. Each step:
both backends, own feature bit, caps-gated (missing → `device_open` names it), conformance + golden tests on local
RTX 5090 (all T3 present); WARP / lavapipe gaps → test skips with reason. Lane S: Slang stages + reflection per step.
- [ ] 6.1 Acceleration structures: BLAS/TLAS build, update, compaction, instancing, size queries; ray query (inline RT)
- [ ] 6.2 Ray-tracing pipelines + shader binding tables (raygen/miss/hit groups/callable), pipeline library
- [ ] 6.3 Mesh + task/amplification shaders (pipelines, draw-mesh direct + indirect)
- [ ] 6.4 Device-generated commands (VK_EXT_device_generated_commands / ExecuteIndirect with state changes)
- [ ] 6.5 VRS: per-draw rate + shading-rate image (+ combiners)
- [ ] 6.6 Sparse / tiled resources: buffers + textures, page mapping on queue, residency
- [ ] 6.7 64-bit image atomics (visibility-buffer raster sample)
- [ ] 6.8 Sampler feedback (D3D12; Vulkan no equivalent → UNSUPPORTED there, documented)
- [ ] 6.9 Opacity micromaps + shader execution reordering (VK_EXT_opacity_micromap / NV SER; DXR 1.2 / SM 6.9)
- [ ] 6.10 Sample scenes: RT shadows/reflections + mesh-shader meshlet renderer; perf vs raw API ≤ 5% (Principle 7)

## Deferred to H
- H.2f residuals (reviewer PASS, nits): Vulkan pool per-type sizes refuse multi-dynamic-UB / multi-static-sampler groups early (size pools with saturating multiples after driver mem check, or keep header caveat); `blend_fits` compare `blend_state()` outputs (MIN/MAX ignored factors over-refuse w/o independentBlend); `group_view_slots` sum `b.count` when T2 binding arrays land; golden.c instancing literals -> static asserts; limits.c `refs_case` unused params; GBV rows all-SKIP without d3d12SDKLayers.dll passes; D3D12 `range_take` scan from 0 / O(n^2) dup check -> 1.14.
- H.2d residuals: D3D12 FIFO Present ~2 s stall (9 stalls / 20 hw runs, Vulkan 0/20, 6 harness variants no fix) unexplained → research with PresentMon / ETW (DWM, flip-model transitions) before M2 (Vortex hitch risk) — not accepted as OS noise until root-caused; D3D12 window destroyed → acquire/present OK until resize → OUT_OF_DATE (document); NOT_READY via real minimize unobserved on D3D12; verifier: same_window compares kind+display (same HWND diff display / XLIB vs XCB same XID skip core rule); no NONE abi_test case for one-swapchain-per-window → H.2e; rhift.h gaps (WARNING not ERROR for window-in-use/lost, one-per-window rule + order, D3D12 E_ACCESSDENIED create/resize, D3D12 stretches outside extent, D3D12 OK after window destroyed until resize) → H.2e.
- H.2b residuals (verifier 3): rhift.h:991 NativeWindow reserved "checked first" but DCOMP/kind check runs earlier (swapchain.c3:89) → H.2e reorder/reword; pipeline reserved0 "checked first" = per entry (reword) → H.2e; D3D12 2nd swapchain same HWND → INTERNAL vs Vulkan INVALID_ARG → H.2d; Vulkan no shader↔layout check at pipeline create (D3D12 E_INVALIDARG → INVALID_ARG) → core validation in M2 parity.
- H.2c residuals (verifier): s1_mutations.py not a gate step (run by hand) → H.2e/H.3 make it a gate step; standalone check-linux.sh has no hard-link check (Windows gate covers build/linux); include closure skipped when Linux uses distro headers; header swap between compile and closure hash (local-writer TOCTOU) → H.3; UNC root spelling unrun; win_settle resize→8→0 check manual only.
- H.1 B residuals (verifier): instance_destroy takes no lock / ignores in-flight unlocked calls (acquire/present/queue_wait) though header says destruction thread-safe → H.2 fix (instance in-call count like A2); check-linux.sh present_run discards skip-probe failures + free retry masks Xvfb OUT_OF_DATE race (14 fails seen) → H.2; d3d12 buffer_fits refuses all if adapter reports 0 dedicated + 0 shared; drain_lock per NativeDevice, two DEBUG instances sharing info queue w/o InfoQueue1 race; untested: pin INVALID_ARG paths, device_destroy during wait, removed device → LOST, Vulkan shared deadline, B5.
- H.1 C residuals (verifiers): wedged close leaks VkInstance whose create-info pNext messenger still points at freed backend struct (dormant per spec; fix comment); C11/C13/C16 untested (need never-finishing GPU / driver refusals); C6 GTX 1060 / RX 580 limits from public data, not run; resize/acquire UNSUPPORTED/INTERNAL unlisted in header; core frees views/buffers/memory while work pending on wedged teardown (predates lane).
- H.1 A residuals (verifier): D3D12 latency credit may add 1 frame latency after ResizeBuffers refills waitable; A6 untested; host mixing own waitable wait + library waits after drop unspecified; instance_destroy ignores device in-call count (host contract); A5 fixed (pal::thread_token, merged with verifier PASS).
- H.1 D residuals (verifier): fetch deadline not covering connect/TLS/headers phase; compile write() re-reads manifest after build; demo triangle_window.c loads blobs without sha256 check; DK1 TOCTOU verify→exec → H.3.
- 2.4h: SV_VertexID/InstanceID exclude base everywhere (SPIR-V lowered, raw-id SPIR-V = build error); Vulkan T0 floor needs graphics|compute family (graphics-only fallback dropped); viewport 16384-65535 widths accepted but floor promises 16384; F12 probe empty shader only, no real resource heap bind, lavapipe skips; builder left stray rhift.h edit in main checkout (discarded, backup scratchpad) → H.1 check worktree discipline.
- 2.4g: F4 text only (RhiftFenceDesc + max_timeline_delta cap land 4.3); FenceOp stages must be 0 on signal; backends get DeviceDesc* (unused beyond flags); H0-31 text: Vulkan read past `range` = OOB until ROBUST; B11 cache header v1 96→104 B (features @24, 1.13 unbuilt); D3D12 heap pair per adapter per instance, ID3D12Device per process; B8 blob-feature scan lands M3 3.2; MAX_SWAPCHAIN_IMAGES 8 (lavapipe MAILBOX now required); untested: 8-image swapchains on real backends, stages≠0 path (all fence ops refused).
- H0b: barrier model fixed per adapter at first native open (later device asking other model → UNSUPPORTED + WARNING; 2nd ID3D12Device = false leak report); enhanced textures via CreateCommittedResource3 in COMMON, buffers legacy create; UPLOAD/READBACK buffer barriers skipped; DISCARD flag only RT/DS-write/UAV after; untested: adapter w/o enhanced (legacy only via flag), buffer sub-range barriers, enhanced aliasing/split.
- 2.4f: CUSTOM factors/ops start at 1 (0 → INVALID_ARG); CONSTANT factors UNSUPPORTED until a `cmd_set_blend_constant` entry exists (append, FREE → M3 3.x); SRC1 dual-source reserved; *_COLOR in alpha slot INVALID_ARG; presets lowered to CUSTOM in core; untested: no-INDEPENDENT_BLEND path, pixels for MIN/MAX/SUBTRACT + non-ONE/ZERO factors, write_disable other channels; Vulkan hw prints a few WARNINGs on pipeline/golden (not compared vs master).
- H0d: D3D12 MAILBOX/IMMEDIATE always get internal latency object (2 queued; else Present(0) stalled ~2 s); WAITABLE acquire waits only when timeout_ns ≠ 0; Vulkan WAITABLE UNSUPPORTED (present_wait needs present ids + entry); RHIFT_MAX_SWAPCHAIN_IMAGES 3 → lavapipe MAILBOX refused (raise in 2.4g); intermittent ~2 s FIFO stalls in gpu_present also on master (investigate H.1); TEST_SUBOPTIMAL = SwapchainDesc.flags 0x80000000 under TEST_HOOKS; untested: Vulkan WAITABLE, real SUBOPTIMAL on Windows, no-tearing path, DComp create failure, multi-monitor. User manual demo: see h0 doc "H0d P".
- 2.4e: Barrier 64 B; queue_before/after = plain RHIFT_QUEUE_* valid only with QUEUE_* flag; reserved ≠ 0 → UNSUPPORTED (global rule); D3D12 DISCARD = DiscardResource (no aliasing barrier on committed resources; aliasing lands with placed, 1.4F/4.5); LOAD_OP_DONT_CARE → DiscardResource rect; NativeView AddRefs resource (ResizeBuffers needs views destroyed first); COMPUTE refuses PRESENT, COPY allows HOST_READ; untested: F7 COMPUTE/COPY (pools GRAPHICS only), discard effect itself.
- Linux layer fix: Vulkan falls back to VkValidationFeaturesEXT when layer lacks VK_EXT_layer_settings (Ubuntu 1.3.275); lavapipe sync-validation shows probable false-positive WAW on reused readback buffer after timeline host wait (not gated; 5090 clean) → re-check with newer layer, then add lavapipe syncval run.
- 2.4d: LayoutBinding 64 B in place (old 48-B arrays undetectable, no shim); stages 0 = all, D3D12 root visibility = union (VERTEX / PIXEL / ALL), Vulkan per-binding stageFlags, push range ALL; count 0 ≡ 1; storage-texture `access` + compare enum → M3; STORAGE_RW bit absent → B9 always refuses, bind.c3 refusals unreachable; untested: shader reading stage-restricted binding on GPU, fit refusal on stages-only diff.
- H0e: GPU_VALIDATION / SYNC_VALIDATION without DEBUG → INVALID_ARG; Vulkan toggles via VK_EXT_layer_settings (not deprecated VkValidationFeaturesEXT); Vulkan GPU_CRASH_INFO refused at device_create (per adapter); gate proves flag reaches backend, not layer activation (GPU-AV warning seen manually); abi_test floor 1194 after merge (raise to real); untested: seeded syncval hazard, refusal paths (no Debug1 / no layer_settings / no DRED), GBV on WARP, crash payload (→ 1.12), lavapipe UNSUPPORTED paths only.
- 2.4c: pool create keeps device arg `(inst, device, desc, out)`; per-list ref storage made on first use (not at create; up-front max ≈ 512 MiB); destroy epoch instance-wide (not per device); bind of destroyed-object group forces scan; per-list duplicate check linear → O(n²) near 65536 objects (needs hash set, perf); untested: GPU list with many objects, 1024/65536 only on NONE.
- 2.4b: texture_create now accepts mip chains (pulled from M3 3.5; >1 mip + COLOR_ATTACHMENT → UNSUPPORTED); zero width/height/depth/layer_count = to edge; aspect / flags ≠ 0 → UNSUPPORTED; backends still get mip + 2D rect (layers/3D/aspect reach them in M3); abi_test floor 1093 after H0c merge (raise to real combined count); untested: sampling mipped texture on GPU, multi-slice footprint beyond overflow cases.
- H0c: TextureDesc 64→88 B; CLEAR_VALUE ignored w/o COLOR_ATTACHMENT; clear_* ignored when flag off; depth/stencil clear stored, unused until depth formats; castable texture clear format = own format; untested: clear through cast view (D3D12 may warn), DS clear values, lavapipe DEBUG.
- 2.4a: NONE caps report default capacities (no per-device store); Vulkan READBACK_CACHED = any HOST_VISIBLE|COHERENT|CACHED type (per-resource type mask may exclude); H0-26 warning via normal log, once per heap pair; layout_abi floors 160/10/40 vs real 841/44/198 (raise in H); untested: caps bits off (no such adapter here), ENHANCED_BARRIERS 0 until H0b.
- H0f: host allocator now called outside instance lock (queue_wait pool grow; Vulkan barrier recording already did) → rhift.h must state allocator callbacks thread-safe (H.1); core adapter_info now takes instance lock; NativeView stores CPU handles (no slot-index rebuild); untested: event / heap create failure, lazy probe on no-FL11_0 adapter, lavapipe exact counts (Linux floors set from Windows counts).
- 1.7b: extra ABI beyond brief (user review in H.0/2.4): cmd_copy_buffer (M3 3.5 signature), cmd_copy_buffer_to_texture, sampler_create early, DeviceCaps reserved0 → storage_offset_align; no TRANSIENT groups (flags → UNSUPPORTED); B3 64-B redesign → 2.4; D3D12 UBs rounded to 256 B; D3D12 shader-visible heap pair per adapter, first device_create sizes it (2nd device with other capacity unchecked); RW storage / storage textures UNSUPPORTED at group create; group fits pipeline if same layout or identical binding list w/o static samplers; untested: heap/pool full, structured views, LINEAR/WRAP/MIRROR on GPU, identical-layout group on GPU, mip>0 copies.
- VK-1.10: no SUBOPTIMAL resize hint in ABI (OK + INFO log once; host resizes on window events); Vulkan rotation check = "images rotate" only (cold 5090 run 16/30, cause unknown); extent outside surface range → OUT_OF_DATE, not clamped; Linux test via runtime-loaded libX11 + own Xvfb (WSLg X socket read-only), minimize untested (no WM); untested: XCB / Wayland / VK_SURFACE on GPU, 3-image chain, SUBOPTIMAL, surface lost, mutable-format refusal, acquire-then-destroy w/o submit, lavapipe validation; user ran demo 2026-11-15: drag-resize + minimize OK.
- VK-1.7: DeviceCaps lacks dynamic-UB limit (5090 = 15 vs portable 32) → add cap; optional features (fillModeNonSolid, independentBlend, maintenance5) missing → UNSUPPORTED on Vulkan, OK on D3D12, untested; vulkan.py now maps KHR→1.4 promoted names (generator logic change, unreviewed); 1.7b dyn offsets = ascending binding order.
- 1.10: test window can't hide (64×64 topmost flash during gate); present holds queue lock (submits wait ≤ vblank / ~2 s covered); untested: no desktop / locked / RDP, NOT_READY, OUT_OF_DATE after failed resize, 2nd swapchain same window, LOST in present, window destroyed first; waitable latency, DComp, premul, HDR, mailbox = F.
- 1.11: goldens = PAM per scene (clear, triangle exact; blend tol 1, 5090 at limit, no headroom); front face = CW as seen in image, pinned by triangle.pam; doc said --update-golden .new.pam, built RHIFT_GOLDEN_RECORD=1 → build/golden/.
- 1.8/1.9: legacy barriers only (enhanced = F, OC5; legacy ignores DISCARD / DONT_CARE); command_list_begin signature changed in place (pre-release); recording calls take instance lock (serialized MT recording); clear without optimized clear value → debug WARNING per clear; untested: MT pools, D3D12 pool exhaustion, allocator/Close/Reset/submit failure, scratch OOM, MRT, instancing, mip>0 copies, UAV/GLOBAL barriers.
- 1.7: core reads shader blob words via *(uint*) on host ptr → misaligned blob may trap in safe mode (fix: byte reads); untested serializer error, CreateRootSignature fail, PSO E_INVALIDARG, OOM paths.
- 1.5a: untested: descriptor heap full, E_OUTOFMEMORY on create, Map failure; D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING hand-defined 0x1688 (→ generate); descriptor heaps lazy (first view), not at device open.
- VK-1.5a: one VkDeviceMemory per resource (maxMemoryAllocationCount cap, → suballocate); untested OOM / bind / map failure, no-memory-type, format-unsupported.
- VK-1.2: untested: Vulkan adapter below T0, device lost, D3D12 no-debug-layer path; lavapipe gpu_device 61 vs floor 60; D3D12 caps concurrent waiters at 8, Vulkan none.
- 1.2: two D3D12 instances in one process share native device; RHIFT_SUBMIT_FLAG_TEST_HOLD test hook; teardown wait capped 10 s.
- 1.1: adapter-type probe device costs ~155 ms/adapter at instance create; same D3D12 device per adapter → 2 RhiftDevices on one adapter = false leak report (fix 1.2+); debug-layer-missing SKIP path untested; driver shader caches under %LOCALAPPDATA%.
- 0.4: Vulkan pin hash flip not red-proved; real Xlib check runs only with libx11-dev in WSL (user: `sudo apt install libx11-dev`).
- S4: tail-size mismatch DXIL vs SPIR-V allowed (host size = larger) → RHI must upload declared push/cbuffer size (1.7); not yet: half/bool/double, padded cbuffer arrays, float3x3 in cbuffer, nested arrays.
- S3: comparison samplers reflect as plain samplers (static comparison sampler needs declared-only flag); bindless, resource arrays, MSAA, parameter blocks not yet supported (→ M3/M4).
- 0.3: cross-instance handles undetected; use-after-instance-destroy = host contract; unlocked query vs destroy race.
- S2: vertex_id_semantic fix valid only with firstVertex = 0 (Ptah fix a); base-vertex consumers differ D3D12 vs Vulkan → decide before M3 draws with base vertex. No real dual-source fixture.
- 0.2b: tests for panic reentrancy guard + mem_free null free_fn; hard links under build/ not detected.
- Never-abort audit before ABI freeze (end M2).

## Sign-off (per milestone; user runs manual part)
- M0: `pwsh -NoProfile -File tools/check.ps1` green; feasibility notes reviewed by user.
