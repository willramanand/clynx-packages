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
  - From H.2 (R163): S4 type gaps on demand: half / bool / double, padded cbuffer arrays, float3x3 in cbuffer, nested arrays.

## M1 T0 on D3D12 (design `docs/architecture/m1-d3d12-t0.md`; P/F cut + build order there)
- [x] 1.1 (P) Instance/adapters/device open (OWN), WARP, caps + limits, debug layer + DRED flags (RQ-1, RQ-12)
- [x] 1.2 (P) Queues, submission serials, timeline fences, frame begin/end + wait ms (RQ-2)
- [ ] 1.3 Serial-keyed deferred retire; close-after-lost leak-free drain
  - From H.2 (R133, OC4): drain timeout → leak natives, never free in use; then rewrite rhift.h:30-32 lifetime text.
- [x] 1.4 (P, as 1.5a) Memory COMMITTED + placed heap + upload ring + budget query (RQ-3)
- [x] 1.5 (P, as 1.5a) Buffers, 2D textures, views, bounded `texture_write` / buffer write (RQ-4, §Security)
- [ ] 1.6 RQ-13 shader tool = Lane S (S1-S4 done before 1.7)
- [x] 1.7 (P) Pipeline layouts (root constants, dyn-offset CBV, tables, static samplers) + graphics pipelines (RQ-5, RQ-6 T0)
- [x] 1.8 (P) Command lists + per-thread pools, dynamic-rendering passes, draws, copies, clears, labels, timestamps (RQ-7)
- [x] 1.9 (P) Barriers: access-kind batches, enhanced + legacy, split barriers, optional pass helper (RQ-8)
- [x] 1.10 (P, user ran demo 2026-11-15: triangle OK) Presentation: HWND flip + DComp composition, premul, waitable latency, resize/occlusion (RQ-9 T0)
- [x] 1.11 (P) Offscreen + readback, pixel goldens (RQ-10 part)
- [ ] 1.12 Device lost: detect, LOST latch per call, DRED payload, fault injection, recovery test (RQ-11)
  - From H.2: TEST_HOOKS native fail points + tests: removed device → LOST (R132, Vulkan R159); C11 / C13 / C16, A6
    (R133-134); DComp create failure (R140); Vulkan GPU_CRASH_INFO refusal + crash payload (R144); event / heap create
    (R149); LOST in present (R153); allocator / Close / Reset / submit (R155); serializer / RootSig / PSO (R156);
    E_OUTOFMEMORY / Map (R157); Vulkan OOM / bind / map / no memory type / format unsupported (R158).
- [ ] 1.13 Pipeline cache: SHA-256 (own impl), header validation, fixtures (§Security)
  - From H.2 (R137): B11 cache header v1 = 104 B (features @24); fixtures at that size.
- [ ] 1.14 Perf: P-dx / P-nri floor probes, Ptah B1-B8, microbench vs raw ≤ 5% (Principle 7); flat table + lock-free read if lookup > budget
  - From H.2: per-list ref dedupe O(n²) → hash set (R145, OC10); D3D12 `range_take` scans from 0 (~94 µs / group
    create), group destroy ~55 µs (H.2f).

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
- [x] H.2 Deferred findings (docs/architecture/h2-plan.md; never-abort baseline docs/architecture/never-abort.md): S1 third verify (never finished), 0.2b gate containment/isolation if not landed
- [ ] H.3 0.5 fuzz harness + security review (ABI input, pipeline cache, shader fetch)

## M2 T0 on Vulkan (parity)
- [ ] 2.0 Research: D3D12 FIFO Present ~2 s stall (H.2d: 9 / 20 hw runs, Vulkan 0 / 20, 6 harness variants no fix)
  → PresentMon / ETW (DWM, flip-model transitions); root-cause before 2.1 (Vortex hitch risk), not OS noise until shown.
- [ ] 2.1 Vulkan backend rest of 1.1-1.12 beyond V (lost, cache, etc.), lavapipe in CI (M0-OC4)
  - From H.2: Vulkan WAITABLE via present_wait (R140); split barriers (R138); Vulkan hw TEST_HOLD pin test (H.2a);
    swapchain `same_window` compares kind + display only (H.2d); pool per-type sizes refuse multi-dynamic-UB /
    multi-static-sampler groups early (H.2f: size pools or keep header caveat).
- [ ] 2.2 One conformance suite both backends, validation clean (sync validation, GBV)
  - From H.2: lavapipe syncval WAW probable false positive (R142); lavapipe DEBUG + validation (R147, R151); XCB /
    Wayland on GPU (R151); Vulkan shader↔layout check at pipeline create (H.2d).
- [ ] 2.3 Dev-only hazard tracker (§Security)
- [ ] 2.4 Pre-freeze ABI prep for T1 + T2 (both backends, shapes only, bits stay UNSUPPORTED): M3 doc B1-B12 + M4 doc
  F1-F18 RESERVE / CONTRACT items, per M4 "Reconciliation with M3". Moved before H.1 as 2.4a-h (user 2026-11-16, D1).
- [ ] 2.5 HDR output (RQ-9 T0 gap, rhift-requirements.md:102-104; H.2 R153): scRGB / HDR10 swapchain formats + colour
  space + metadata, both backends.
- [ ] 2.6 Freeze checkpoint: never-abort delta (docs/architecture/never-abort.md) + allocator sweep over all M2 code,
  then ABI freeze.

## M3 T1 3D core (design `docs/architecture/m3-t1.md`; both backends per step; after M2 + 2.4)
- M3a raster: [ ] 3.1 feature bits + caps probe + adapter_features · [ ] 3.2 blob feature scan (+ byte-wise reads) ·
  [ ] 3.3 depth · [ ] 3.4 stencil + comparison samplers · [ ] 3.5 copies / mips / clears · [ ] 3.6 arrays / 3D / cube ·
  [ ] 3.7 samplers + anisotropy · [ ] 3.8 MSAA + resolve
- M3b compute: [ ] 3.9 compute + RW storage + ROBUST · [ ] 3.10 storage textures · [ ] 3.11 indexed / indirect / MDI ·
  [ ] 3.12 subgroups · [ ] 3.13 16-bit + int64 atomics · [ ] 3.14 Vortex scenes + perf · [ ] 3.15 validation sweep + sign-off
- From H.2: 3.2 B8 blob feature scan (R137); 3.3 DS clear values (R147); 3.4 comparison samplers (R164) + storage
  access / compare (R143); 3.6 multi-slice footprint (R146); 3.9 read past `range` OOB until ROBUST (R137), UAV /
  GLOBAL barriers (R155), RW storage + structured views (R150), STORAGE_RW reachable (R143); new step
  `cmd_set_blend_constant` → CONSTANT factors (R139); SRC1 dual-source + fixture (R166); `blend_fits` compare
  `blend_state()` outputs (H.2f).
- Found by planner: D3D12 SM query seeded 6.0 (`d3d12/device.c3:93`) → never reports > SM 6.0; fix in 3.1.

## M4 T2 scale (design `docs/architecture/m4-t2.md`; both backends per step)
- M4a: [ ] 4.0 T2 probe + bit map (answers F12 heap/set coexistence) · [ ] 4.1 recording without instance mutex ·
  [ ] 4.2 COMPUTE + COPY queues · [ ] 4.3 fences + cross-queue timeline · [ ] 4.4 queue ownership + CONCURRENT ·
  [ ] 4.5 own suballocator (C3 port of OffsetAllocator, u32-in-block offsets, CPU-side metadata) + heaps (+ allocator guards below) · [ ] 4.6 upload streaming · [ ] 4.7 indirect count · [ ] 4.8 buffer device address
- M4b: [ ] 4.9 bindless arrays · [ ] 4.10 descriptor-heap mode · [ ] 4.11 transient aliasing · [ ] 4.12 residency +
  budget · [ ] 4.13 Vortex-shaped perf acceptance
- From H.2: 4.0 F12 probe empty shader, lavapipe skips (R136); 4.1 recording under instance lock (R155); 4.2 F7
  COMPUTE / COPY untested (R141); 4.3 F4 RhiftFenceDesc + max_timeline_delta, fence stages ≠ 0 (R137); 4.5 one
  VkDeviceMemory per resource (R158), DISCARD aliasing (R141); 4.9 bindless / arrays (R164), `group_view_slots`
  sums `b.count` (H.2f); 4.9 / 4.11 TRANSIENT groups (R150); 4.11 enhanced aliasing (R138).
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

## Deferred to H.3
H.2 triaged every older line (docs/architecture/h2-plan.md Triage: a fixed, b/d deleted, c routed to steps above).
- Security: driver-value guards (H.3 scope). DK1 + header-swap TOCTOU done (H.3h, c70c23a).
- Gate: standalone check-linux.sh no hard-link check; include closure skipped with distro headers; UNC spelling
  not run (H.2c); GBV rows all-SKIP without d3d12SDKLayers.dll still pass (H.2f).
- H.2 close residuals (verifier PASS, non-blocking): no test for DEBUG accepted while another instance's device alive +
  layer already on (mutant always-re-enable passes); concurrent host FreeLibrary between residency check and Rhift
  load (take counted GetModuleHandleExW ref at first open); registry.c3:36-37 comment overstates; device.c
  `test_debug_after_last_instance` no skip when no adapter (Vulkan warp on Windows, not gated); quiet-drain LOST
  log untested; no-event sleep branch untested; D3D12 info-queue match by message ID, not English text.
- Test nits (H.2f): golden.c instancing literals → static asserts; limits.c `refs_case` unused params.
- Manual sign-off states (no desktop / locked / RDP, absent hw): list in h2-plan Triage bucket d.

## Sign-off (per milestone; user runs manual part)
- M0: `pwsh -NoProfile -File tools/check.ps1` green; feasibility notes reviewed by user.
