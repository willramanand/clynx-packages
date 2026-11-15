# Rhift roadmap

Requirements: `docs/architecture/rhift-requirements.md` (E-RHI-REQ). Language C3 on stdx (pinned).
Each step: builder (worktree) → gate green → merge; max 2 lanes. Review deferred to H Hardening.

## M0 Foundation (design `docs/architecture/m0-foundation.md`)
- [x] 0.1 Feasibility slice: C3 static lib → C11 link; C3 → D3D12 COM on WARP; C3 → vulkan-1 (1.3 device)
- [x] 0.2 Repo build + gate (`tools/check.ps1`, pinned C3 + stdx fetch/verify)
  - From 0.1: Windows SDK 10.0.26100.0 + root and Vulkan SDK 1.4.341.1 pins duplicated in `tools/lib/msvc.ps1`,
    `tools/bindings/{d3d12,vulkan}.py`, `probes/feasibility/run.ps1` → move into `dependencies.json`.
  - From 0.1: drop load-time `dbghelp.dll` import (try `--panicfn`, `--use-stdlib=no`, else delay-load, M0-OC5).
  - From 0.1: lib-embedded `/EXPORT:rhift_get_api` makes static hosts re-export it → fix: static exports nothing, DLL via `.def` (M0-OC6).
  - From 0.1: C3-host link test (C3 program + own stdlib linking the Rhift static lib) into the gate.
- [ ] 0.2b No-stdlib probe + platform interface (PAL): `--use-stdlib=no`, no stdx; pass → C3 stays, fail → C11 (M0-OC8)
- [ ] 0.2c Linux via WSL Ubuntu 24.04 (gcc 13, glibc headers, Mesa 25.2.8 lavapipe): pinned linux c3c, POSIX PAL
  externs + layouts checked by gcc (like kernel32_check), nostd harness + tests run on Linux, Vulkan probe on lavapipe;
  gate step when WSL present (skip with reason otherwise). Runs as 2nd lane after 0.3, parallel to M1.
- [ ] 0.3 ABI core on None backend: `rhift.h`, status, size-first descs, Handle64 (stdx R1), checked handles, thread check
  - Opt-in instance flag: restore host crash handler (M0-OC7) — moot if 0.2b passes.
  - Later (on trouble): gate kills timed-out grandchildren via Windows job objects.
- [ ] 0.4 Binding generators: D3D12 / DXGI / DComp COM slots, Vulkan from vk.xml; layout tests
  - From 0.1: `vulkan.py` api filter (vulkansc skip) everywhere + `supported="disabled"` extensions; cl check of
    generated fn signatures (COM aliases, Vulkan externs).
- [ ] 0.5 ABI fuzz harness (None backend, 1e6 at merge) → moved to H.3

## Lane S: RQ-13 shader tool (design `docs/architecture/rq13-shader-tool.md`; parallel to M0)
- [x] S1 Pins + fetch (slangc, dxc, spirv-val), tool-dir exact-file check
- [ ] S2 Manifest compile → DXIL + SPIR-V, fix-ups, spirv-val, lock + `--check`, determinism
- [ ] S3 Reflection → layout model, declared pipeline layouts, off-layout fixtures red
- [ ] S4 Generated host code C / C++ / C3 with size + offset asserts
- [ ] S5 Shared Slang modules, dump; dev hot reload later

## M1 T0 on D3D12 (design doc per phase, written at M0 end)
- [ ] 1.1 Instance/adapters/device open (OWN), WARP, caps + limits, debug layer + DRED flags (RQ-1, RQ-12)
- [ ] 1.2 Queues, submission serials, timeline fences, frame begin/end + wait ms (RQ-2)
- [ ] 1.3 Serial-keyed deferred retire (stdx R2, home Rhift); close-after-lost leak-free drain
- [ ] 1.4 Memory COMMITTED + placed heap + upload ring + budget query (RQ-3)
- [ ] 1.5 Buffers, 2D textures, views, bounded `texture_write` / buffer write (RQ-4, §Security)
- [ ] 1.6 RQ-13 shader tool = Lane S (S1-S4 done before 1.7)
- [ ] 1.7 Pipeline layouts (root constants, dyn-offset CBV, tables, static samplers) + graphics pipelines (RQ-5, RQ-6 T0)
- [ ] 1.8 Command lists + per-thread pools, dynamic-rendering passes, draws, copies, clears, labels, timestamps (RQ-7)
- [ ] 1.9 Barriers: access-kind batches, enhanced + legacy, split barriers, optional pass helper (RQ-8)
- [ ] 1.10 Presentation: HWND flip + DComp composition, premul, waitable latency, resize/occlusion (RQ-9 T0)
- [ ] 1.11 Offscreen + readback, pixel goldens (RQ-10 part)
- [ ] 1.12 Device lost: detect, LOST latch per call, DRED payload, fault injection, recovery test (RQ-11)
- [ ] 1.13 Pipeline cache: SHA-256 (stdx R5), header validation, fixtures (§Security)
- [ ] 1.14 Perf: P-dx / P-nri floor probes, Ptah B1-B8, microbench vs raw ≤ 5% (Principle 7); stdx R3 trigger if lookup > budget

## V Vulkan triangle prototype (after M1 triangle; user 2026-11-15)
- Same path as M1 up to triangle + readback golden, on Vulkan (Windows + lavapipe on Linux), lane S SPIR-V.
- ABI changes Vulkan forces land here, before H.
- [ ] V.1 Instance/device/queues/fences/memory/buffers/textures (M1 1.1-1.5 equivalents)
- [ ] V.2 Pipeline layouts + pipelines + command lists + barriers (1.7-1.9 equivalents)
- [ ] V.3 Present (Win32 surface; Wayland/X11 compiled) + offscreen readback golden, same golden as D3D12

## H Hardening (after V: prototype = triangle + golden on D3D12 and Vulkan; user 2026-11-15)
- [ ] H.1 Reviewer + fresh verifier over everything since 0.2b, both backends; fix findings
- [ ] H.2 Deferred findings: S1 third verify (never finished), 0.2b gate containment/isolation if not landed
- [ ] H.3 0.5 fuzz harness + security review (ABI input, pipeline cache, shader fetch)

## M2 T0 on Vulkan (parity)
- [ ] 2.1 Vulkan backend rest of 1.1-1.12 beyond V (lost, cache, etc.), lavapipe in CI (M0-OC4)
- [ ] 2.2 One conformance suite both backends, validation clean (sync validation, GBV)
- [ ] 2.3 Dev-only hazard tracker (§Security)

## M3 T1 3D core · M4 T2 scale · M5 interop (ADOPT, export, fence import/export, Ptah-in-Vortex)
- Step lists written when M2 closes. T3 / T4 bits: specified, UNSUPPORTED until a consumer trigger (RQ-OC9).

## stdx triggers (stdx repo builds; record here when fired)
- R3 flat table + lock-free read: fires if 1.14 microbench shows handle lookup > 5%.
- R4 never-abort audit: before ABI freeze (end M2).

## Sign-off (per milestone; user runs manual part)
- M0: `pwsh -NoProfile -File tools/check.ps1` green; feasibility notes reviewed by user.
