# E-SB startup + idle budgets — metrics, harness, floors, wgpu verdict rule

Status: design 2026-11-13 (research lane, read-only), base master `12d46c7`. ROADMAP E4 box E-SB (G-W). Feeds 4B
(G-F sign-off "4B numbers recorded", `ROADMAP.md:118`) + C4 (user sets thresholds, `windows-gate-waves.md:98`).
Extends E-D D0 (`single-dll.md:116-121`, metrics M1-M6 `:185-196`); no second harness.

## Problem (evidence)
- User chose wgpu for portability, asked to be told if bad. Lead: keep, with budgets. Today no budget, no floor →
  wgpu cost unknowable.
- Only data: `docs/prototype-memory-stages.json` (2026-11-12, `-O1` checked, N=1 per case, NVIDIA 0x10DE:0x2B85 dGPU,
  32 LP, one hidden window). Case DX12Only ≈ production policy (`gpu_instance.c:4-12`, D3D12-first
  `renderer.c3:400-413`, `examples/windows-prototype/app.c3:471`). Session start = 0, GetTickCount64 (±16 ms):
  | stage | t ms | WS MiB | private MiB |
  |---|---:|---:|---:|
  | native window | 0 | 12 | 22 |
  | instance | 31 | 16 | 23 |
  | adapter selected | 359 | 88 | 136 |
  | device created | 406 | 165 | 367 |
  | pipelines created | 515 | 188 | 372 |
  | first present | 531 | 201 | 375 |
  | settled idle | — | 206 | 371 |
  | renderer + session released | — | 122 | 290 |
  → adapter 328 ms + pipelines 109 ms (2 pipelines, `renderer.c3:274,287`) = 82 % of 531 ms. Device stage +231 MiB
  private. Engine CPU components (session…input_batch) = 13.6 MiB. Auto picks Vulkan here; Vulkan instance 187 ms vs
  DX12 31 ms.
- Gaps:
  - Stage clock coarse (`process_memory.c:26`); no process-creation anchor; startup timing excludes pre-main
    (`check-prototype-timing.ps1:140`).
  - No GPU-memory metric (no QueryVideoMemoryInfo in tree).
  - Idle harness caps wait at 250 ms (`prototype_idle.c3:108`) → 4 polls/s by design. Production wait INFINITE /
    App-computed (`window.c:540,588-589`), no wake counter.
  - No floor → driver vs wgpu vs engine split unknown. 290 MiB private survives release → likely driver, unproven.
  - Pipelines grow: 2 today → + `fs_path` (`path-coverage.md:120`), composite + 3 blend fast-path variants
    (`blend-layers.md:92-97`), backdrop (lazy, `engine-materials.md:106`). Eager FXC scales with count.
- wgpu facts (vendored v29.0.1.1, `dependencies.json:8`):
  - Pipeline cache: `WGPUNativeFeature_PipelineCache` Vulkan only, DX12 unimplemented (`wgpu.h:592-601`). No create /
    get-data function in `wgpu.h` or `webgpu.h` → unreachable from C.
  - DX12 compiler FXC|DXC (`wgpu.h:919-941`); `gpu_instance.c` leaves Undefined; E-D KD4 → FXC (`single-dll.md:53-57`).
    Passthrough shaders commented out (`wgpu.h:644`). → every launch: naga WGSL→HLSL + FXC per pipeline, no cache.
  - `desiredMaximumFrameLatency` via `WGPUSurfaceConfigurationExtras` (`wgpu.h:1341-1353`), unset today.
  - No MemoryHints in C API (`WGPUDeviceExtras` = tracePath only, `wgpu.h:1180-1191`).
  - `wgpuGenerateReport` resource counts (`wgpu.h:1271-1305,1482`). AdapterInfo has no LUID.

## Approach
### Metrics (D0 series: M3/M4 refined here, M7-M12 new; same label JSON)
- Clocks: process creation = GetProcessTimes FILETIME; wall = GetSystemTimePreciseAsFileTime (same domain);
  in-process = QPC (`clock::now`), bridged once at first engine call.
- M3 first frame (FF), warm: process creation → first `wgpuSurfacePresent` = SUCCESS with real content
  (`renderer.c3:659`), window 1, hidden. N=15 fresh processes, same binary. Run 1 discarded → `first_run` (driver
  shader cache maybe cold). Median + p95 nearest rank (`check-prototype-timing.ps1:76-84`).
- Cold = post-reboot first launch; M3v = DWM-visible (PresentMon "displayed"). Both user-run Q17, never gated.
- M7 stages (ns): pre-main, session init, window, instance, surface, adapter, device, configure, each shader module,
  each pipeline, first build+layout, first encode+submit, present.
- M4 idle memory: settle 2 s after FF, then 30 s; parent samples every 250 ms (`check-prototype-idle.ps1:86`). Median
  + peak of private commit (PrivateUsage) and WS; per-stage in-process snapshots.
- M8 GPU memory: in-process DXGI `IDXGIAdapter3::QueryVideoMemoryInfo` node 0, LOCAL + NON_LOCAL CurrentUsage
  (process-scoped). Adapter matched by vendor+device id; >1 match → `ambiguous`, each listed. Stages + idle end;
  + `wgpuGenerateReport` counts.
- M9 idle wakes/s: MsgWaitForMultipleObjectsEx returns (`window.c:588-589`) by reason (message / signal / timeout)
  + redraws, layouts, presents. Production wait. End-marker wake excluded.
- M10 idle CPU: QueryProcessCycleTime + GetProcessTimes delta over 30 s; % one core + normalized (15.625 ms tick →
  0.05 % resolution).
- M11 floors: same M3/M4/M7/M8 for 2 test-only probes, same window count / size / format / present mode:
  - P-dx raw D3D12: DXGI factory → hardware adapter → device → queue → flip-discard swapchain → 1 PSO from offline
    DXBC → quad → Present.
  - P-wg minimal wgpu: preferred instance → adapter → device → surface → 1 trivial WGSL pipeline → present.
  - Split: driver floor = P-dx; wgpu cost W = P-wg − P-dx; engine cost E = engine − P-wg.
- M12 return to idle: 3 scripted bursts (prototype_timing workload) → wakes stop ≤ 1 s after; growth burst 3 vs 1.

### Budgets (targets, provisional; final = user, C4. Dev box, package build `-O1 --safe=yes` `package-prototype.ps1:19`)
| ID | Budget | Rationale |
|---|---|---|
| B1 | M3 median ≤ 400 ms, p95 ≤ 550 ms; goal ≤ 250 (not gating) | Nielsen 1993 response limits (0.1 / 1 / 10 s); observed 531 ms w/o pre-main → needs ladder |
| B2 | E startup (engine − P-wg) median ≤ 120 ms | our code only |
| B3 | pipelines before FF ≤ 40 ms warm | observed 109 ms for 2 |
| B4 | first-frame CPU (build+layout+encode+submit) ≤ 16 ms | one 60 Hz frame |
| B5 | pre-main ≤ 30 ms | 7 DLLs today (`package-prototype.ps1:29`); E-D → 1 |
| B6 | E idle: WS ≤ +48 MiB, private ≤ +64 MiB, GPU local ≤ +16 MiB over P-wg | CPU comps 13.6 MiB; per window GPU: text atlas 2 MiB (`text/atlas.c3:6-7`) + image 1 MiB (`assets/image.c3:7-8`) + quads 1.03 MiB (`primitives.c3:35`, 132 B) |
| B7 | W: startup ≤ 60 ms, private ≤ 32 MiB, WS ≤ 24 MiB, GPU ≤ 16 MiB | verdict input |
| B8 | settled idle ≤ 0.1 wakes/s, 0 redraws/layouts/presents, CPU ≤ 2 ticks / 30 s | blocking-wait contract (`idle-performance.md:10-13`) |
| B9 | return to idle ≤ 1 s; growth burst 3 vs 1 ≤ 2 MiB WS + private | leak / lingering-timer guard |
- Absolute totals and P-dx numbers recorded, never gated (driver-dominated, machine-specific).

### Instrumentation (cheap, compiled in)
- StartupTrace: fixed 48 slots {stage u16, qpc u64}, always on, one QPC per mark. Marks:
  - `observe_init` (`renderer.c3:300`; existing stage names `:314-385`);
  - each module / pipeline (`:184,274,280,287`), timed with stdx `profile::@timed` (`stdx.time.profile.c3`);
  - first present (`:659`).
  Memory / GPU snapshots only under the diag flag. Private accessor; public later via E-A diag.
- LoopCounters in `window.c` at `:588`: waits, wakes per reason, zero-timeout waits. Main-thread plain increments.
- 4B keeps frame zones (`@zone`/STDX_PROFILE, `check-prototype-timing.ps1:24-25`); SB trace separate.

### Harness
- `tools/measure-startup-idle.ps1 -Label l [-Mode Startup|Idle|Floor|All] [-Runs 15] [-IdleRuns 3]
  [-IdleSeconds 30] [-Compare a b] [-Report]`.
  - Startup: child flag `--exit-after-first-present`.
  - Output: keys `startup`, `idle`, `floor`, `budgets` in D0's `build/measure/<l>.json`. Fingerprint: CPU, GPU
    vendor / device / driver, OS build, power source + plan, refresh; binary + script hashes (existing pattern).
  - Preflight: system CPU < 10 % for 2 s and AC power, else flag `noisy`.
  - Budget eval vs `config/budgets.json` → pass / over / unmeasured per ID; never pass for unrun.
- Stats / compare / labels in `tools/lib/measure.ps1`, shared with D0. ETW (WPR, PresentMon) = optional user
  deep-dive; scripts never install.

### Regression gate
- Same machine, vs G-F baseline label. Red if:
  - M3 median Δ > max(10 %, 25 ms); p95 Δ > max(20 %, 50 ms);
  - M4 Δ > max(5 %, 8 MiB); M8 Δ > max(5 %, 4 MiB);
  - M9 > +1 wake / 30 s; M10 > +1 tick;
  - any B over.
  M7 stages yellow at max(20 %, 10 ms).
- Tolerance ≥ 2 × A/A spread (SB5); else widen in budgets.json.
- Frozen gate-f records; gate-w enforces (ROADMAP Sign-off G-W "Budgets within thresholds"). Not in focused checks.

### Mitigation ladder (in order; each A/B vs prior label; kept only if it wins + pixels identical)
- L1 defer: FF pipelines only; subpixel / path / blend / material on first use; image atlas lazy (`renderer.c3:234`).
- L2 smaller start: text atlas grows from 1024×512; quad buffer growth (1.5H3 owns); frame-latency A/B (4B p95 equal).
- L3 overlap: adapter / device / pipelines on one worker during session + text init, joined before first frame.
  Exception to main-thread ownership → design note + user OK.
- L4 DROPPED (user 2026-11-13): no wgpu patching / from-source build; own GPU layer E-RHI1 (gpu-rhi.md) gets the
  memory + startup wins natively. Kept for record — was: vendored wgpu patches (← E-D D2a): skip software adapters when hardware exists; MemoryHints via DeviceExtras
  = backport gfx-rs/wgpu-native b83eb6454 (#619; `ffi/wgpu.h` + `src/conv.rs`, CHANGELOG hunk dropped) → MemoryUsage;
  FXC explicit (D2b).
- L4a no patch, before D2a: `WGPUNativeLimits.maxNonSamplerBindings` (default 1M → one 30.5 MiB shader-visible
  heap) chained on `requiredLimits` at `renderer.c3:316-329`; value from live descriptor count (16384 ≈ +0.5 MiB vs
  2048); probe mirrors engine. Heap full → bind-group create fails → check in the A/B. DONE 2026-11-13: 32768
  (derived, not 16384), see Implementation notes L4a.
- L5/L6 MOOT (2026-11-13): offline Slang DXIL/SPIR-V (gpu-rhi.md §3). L7 → gpu-rhi.md R2.5/R3. Kept for record:
- L5 persistent DXBC cache in vendored wgpu-hal dx12 (← D2a):
  - key SHA-256(naga HLSL, entry, profile, flags, d3dcompiler_47 version, wgpu commit);
  - file `%LOCALAPPDATA%\Ptah\<app-id>\shader-cache-v1.bin`; miss → FXC.
- L6 DXC A/B spike (KD4 conflict: + dxcompiler / dxil DLLs; SDK copy for spike only). User OK to adopt.
- L7 Vulkan pipeline cache (fallback backend; needs C API patch). LATER.

## wgpu verdict criteria — SUPERSEDED 2026-11-13
User chose own GPU layer (gpu-rhi.md). V1-V5 become R1.7 regression guards: RHI must not exceed the wgpu label on
V1/V2; V3 by construction. Spike `d3d12-backend.md` (never written) → see gpu-rhi.md. Original rule kept for record:
- Inputs: label after L1 / L4 / L5, post E-D D2b, at G-W pipeline count. Dev box + Q17 second machine (iGPU).
  Never on N=1 or one machine.
- Revisit trigger = any, after ladder:
  - V1 W startup median > 100 ms dev box or > 200 ms iGPU.
  - V2 W private > 64 MiB, W WS > 48 MiB or W GPU > 32 MiB.
  - V3 settled-idle wake / CPU traced to wgpu threads or timers (thread start in wgpu module), not locally patchable.
  - V4 (4B input) wgpu share of encode+submit p95 > 1 ms or > 25 % of workbench frame CPU.
  - V5 needed feature blocked, no local patch ≤ 2 sessions (candidates: DComp visual control for E-M, passthrough
    DXBC/DXIL, DX12 pipeline cache).
- Not charged to wgpu: P-dx floor (UMD, D3D12 device), DWM, DirectWrite, E.
- Trigger → local patch first if ≤ 2 sessions; else spike `docs/architecture/d3d12-backend.md`.
- Alternative path: direct D3D12 backend behind existing seam `platform/desktop.c3:12` Driver (open / draw /
  draw_pages) via `runtime/window_backend.c3:40`; scene primitives backend-neutral (`render/primitives.c3`).
  - Scope: 58 distinct `wgpu*` entry points in `src/`; 2 WGSL shaders (415 lines) → offline HLSL→DXBC.
  - wgpu stays for Vulkan / other OS → 2 backends, pixel twins mandatory.
- No trigger → "wgpu kept, label, date" in ROADMAP E-SB box + Implementation notes. User told either way.

## File map
- New:
  - `src/platform/startup_trace.c3`, `src/platform/windows/process_clock.c3`;
  - `tools/measure-startup-idle.ps1`, `tools/lib/measure.ps1` (D0 creates or SB5 extends), `config/budgets.json`;
  - `tests/platform/windows/{d3d12_floor_probe.c, wgpu_floor_probe.c, floor_quad.hlsl}` (DXBC via pinned SDK
    `fxc.exe`, same Kits path as mt.exe `check-prototype-timing.ps1:36`; cl build as `check-native-idle.ps1:10-18`);
  - `tests/platform/startup_trace_test.c3`, `tests/tools/test_measure_startup_idle.py`.
- Changed:
  - `renderer.c3:184,234,274,280,287,300,659`;
  - `native/window.c:588-589` + `window.h`, `platform/windows/window.c3` (externs);
  - `tests/platform/windows/process_memory.c` (DXGI, cycles, QPC);
  - `tests/renderer/prototype_idle.c3` (`--production-wait`), `prototype_timing.c3` (STARTUP_TRACE, exit-after-FF);
  - `check-prototype-{idle,timing}.ps1` (accept new fields, assertions unchanged).
- Lead-owned: ROADMAP box split, `docs/human-check-backlog.md` Q17.
- Phase B: `src/text/atlas.c3:6-7`, `gpu_instance.c`, vendored wgpu-native patches + PROVENANCE (E-D layout).

## Steps (one session each)
Phase SB-A — measure (cap 7)
1. SB1 [S] StartupTrace + process-creation anchor (shared with D0; whichever lands first owns it), hooks above.
   Check: `startup_trace_test` (order, monotonic, slot 49 → `dropped`, no write); check-prototype-timing green; trace
   sum = session→first present ±1 ms.
2. SB2 [S] LoopCounters + `--production-wait` idle mode (end marker = PostThreadMessage at 30 s, excluded).
   Check: guard variant with SetTimer 250 ms → ~4 wakes/s → B8 red (shown failing); settled ≤ 0.1/s; old capped
   check-prototype-idle green.
3. SB3 [S] GPU memory + cycles in `process_memory.c`; MEMORY_STAGE + gpu_local / gpu_nonlocal / qpc_ns; WGPU_REPORT.
   Check: 64 MiB test texture → gpu_local Δ ≥ 64 MiB; ambiguous-match fixture; existing checks green.
4. SB4 [O] P-dx + P-wg probes: same log schema, `--windows N --size WxH --exit-after-first-present`.
   Check: both present hidden (HRESULT recorded; OCCLUDED flagged); stage order validated; idle 0 wakes.
5. SB5 [S] harness + lib + budgets.json + fixtures.
   Check: py tests (stats, tolerance, schema 1↔2 compare, missing field → error, `unmeasured`, log cap 4 MiB) green;
   A/A labels `sb0a` / `sb0b` recorded.
6. SB6 [O] attribution run `sb0` on master (post E-R / D0). `-Report` builds the notes table (no hand numbers);
   B1-B9 status; V1-V5 marked preliminary (one machine). Lead → user for C4.
   Check: report regenerates byte-identical from JSON.
Phase SB-B — ladder, only if over budget; each kept only if A/B wins (cap 7)
7. SB7 [O] L1 defer. Check: DX12 + Vulkan pixel suites identical; B3 / M3 A/B.
8. SB8 [S] L2 atlas start + frame-latency A/B. Check: glyph / image pixel suites; M8 A/B; 4B p95 unchanged.
9. SB9 [O] L4 patches (← D2a). Check: PROVENANCE row; adapter stage A/B; adapters probed logged; pixels.
10. SB10 [O] L5 DXBC cache (← D2a) + security review. Check: hit / miss counters; fixtures (truncated, oversize,
    bit-flip, wrong version) each red without its check; warm M3 A/B; first_run within tolerance.
11. SB11 [O] L3 worker overlap — only if B1 still over after SB7-SB10, design note + user OK. Check: 200 launches no
    fault, ownership asserts on; reviewer high.
12. SB12 [O] L6 DXC spike — only if B3 still over, user OK. Check: M3 / M7 A/B + package bytes (M2).
13. SB13 [O] verdict: dev box + Q17 labels → V1-V5 → record. Check: report + ROADMAP line; trigger → spike brief.

## Verification
- Per step check above. Phase ends: full harness label on master + frozen gate-f (A) / gate-w (B) commands.
- Budgets = targets until measured; unrun = `unmeasured`. No visible, cold, iGPU or broad perf qualification claimed
  (Q17 user-run). New guards shown failing on old code (SB2 timer, SB10 corrupt cache).

## Format / bump plan
- `build/measure/<l>.json`: D0 schema 1 + keys `startup` / `idle` / `floor` / `budgets` → schema 2 if D0 already shipped
  1. Compare across 1↔2 reports SB metrics "absent in baseline", not error.
- `config/budgets.json` schema 1, new (user edits, C4).
- Log lines STARTUP_TRACE / MEMORY_STAGE / IDLE_RESULT: fields appended; existing parsers read by name → unchanged.
- Engine public API: none now; diag counters later via E-A diag (append-only).
- L5 cache file v1: header magic `PTSC` + version + key schema. Key change → bump; old file ignored + rewritten,
  never migrated.
- `docs/prototype-memory-stages.json` kept as history; superseded by labels.

## Security review
- SB1-SB6: own-process counters + test probes; no new trust boundary. Harness caps child log 4 MiB and line count.
  Builder self-check, reviewer medium.
- SB10 (persistence + untrusted parse), reviewer high:
  - caps: file ≤ 8 MiB, entry ≤ 512 KiB, ≤ 256 entries;
  - header / version / per-entry digest;
  - atomic write (temp + MoveFileEx); corrupt → discard + recompile, never crash.
  Same-user tamper = binary tamper (not a boundary, documented). Confirm the D3D runtime DXBC checksum in SB10.
- SB11 threading: reviewer high. SB12: DXC loaded by absolute path only (DLL planting).

## Order
- SB1-SB3 ← E-R + with D0 (`single-dll.md` KD11). SB1 touches `renderer.c3` → serial with its owner (E-CSS A3,
  1.5P step 5, 2.5B step 3, E-M M3; `engine-materials.md:271-274`).
- SB4 any time. SB5 ← SB1-SB4 + D0. SB6 ← SB5, before 4B (4B records G-F numbers with this harness).
- SB7-SB8 ← SB6 if over. SB9-SB10 ← E-D D2a. SB13 ← E-D D2b + 1.5P / 2.5B / E-M pipelines + Q17; before G-W.

## Conflicts (flagged; default in brackets)
- D0 M4 "peak over 10 s" ↔ median + peak over 30 s after 2 s settle. [this doc refines; D0 peak kept as field]
- Capped 250 ms idle wait (`prototype_idle.c3:108`) ↔ M9 production wait. [new mode; old check unchanged]
- ROADMAP E-SB in E4 ↔ 4B (G-F) needs the harness. [split: SB-A before 4B; SB-B + verdict in E4]
- KD4 FXC only ↔ L6. [KD4 stands; spike only]
- AGENTS main-thread ownership ↔ L3. [skip unless still over after L1 / L4 / L5]

## Open calls (defaults taken)
- SB-1 FF = present returned, hidden; DWM-visible = Q17 only [yes].
- SB-2 15 startup runs (first discarded) + 3 idle runs × 30 s [yes].
- SB-3 floor-relative budgets gated, absolutes recorded only; numbers provisional (C4) [yes].
- SB-4 two floors: raw D3D12 + minimal wgpu, C, test-only [both].
- SB-5 GPU memory via DXGI QueryVideoMemoryInfo; D3DKMT rejected [DXGI].
- SB-6 measured build = package config `-O1 --safe=yes`; unchecked = info [yes].
- SB-7 gate only in frozen gate-f / gate-w [yes].
- SB-8 trace always on (QPC only); memory snapshots behind diag [yes].
- SB-9 verdict needs Q17 second machine (iGPU) [yes].
- SB-10 L5 cache under `%LOCALAPPDATA%\Ptah\<app-id>` [yes].
- SB-11 verdict output = rule result + spike trigger, never a backend switch [yes].

## Implementation notes
(per step: date, commit, label, A/B table, deviations)
- SB4 (2026-11-13, branch eng/sb4): probes `tests/platform/windows/{d3d12,wgpu}_floor_probe.c` + shared
  `floor_probe_common.h` (CLI bounds, QPC/process-creation clocks, MEMORY_STAGE copy of `process_memory.c`
  snapshot, hidden window, idle loop); `floor_quad.hlsl` → DXBC headers by pinned SDK `fxc.exe` (vs/ps_5_0) at build.
  Runner `tools/check-floor-probes.ps1 [-Windows 1..16] [-Size WxH] [-IdleSeconds 0..120]` builds (cl, `/W4 /WX`),
  runs hidden (first present + idle), validates with `tools/floor_probe_log.py` (4 MiB / 4096-line cap; test
  `tests/tools/test_floor_probe_log.py`), writes `build/floor-probes/floor-report.json`.
  - Log: MEMORY_STAGE / ADAPTER / IDLE_RESULT = engine schemas + appended fields; parsers read by name. MEMORY_STAGE
    appends `gpu_local, gpu_nonlocal, qpc_ns, since_process_create_ns` in that order (SB3 order); gpu = null until
    the adapter is known. ADAPTER appends `gpu_memory_matches` (+ dx `luid`/`dedicated_video_memory`; wg
    `gpu_match_luids`, `gpu_match_ns` = DXGI match cost, inside the adapter stage), `wakes*`/`end_marker_timeouts`/`pre_idle_events`
    (IDLE_RESULT). New probe-only lines FLOOR_PRESENT (dx `hresult` + `occluded` = DXGI_STATUS_OCCLUDED; wg texture /
    present status, Occluded 0x30001 flagged) + FLOOR_RESULT.
  - Stages: `main_entered` (pre-main anchor) → window 1 `native_window_created, instance_created, [surface_created wg],
    adapter_selected, device_created, surface_configured, shader_module_created, pipeline_created` → windows 2..N
    `native_window_created, [surface_created], surface_configured` → per window `first_submitted, first_presented` →
    [`settled_idle`] → `renderer_released`. dx `shader_module_created` = empty root signature (DXBC embedded).
  - Stage map for SB5 (engine windows 2..N, shared device, `renderer.c3:353-384`): engine `native_window_created` ↔
    probe `native_window_created`; engine `shared_device_attached` (surface create + compatibility check) ↔ wg
    `surface_created`, dx none (swapchain is the surface); engine `surface_configured` ↔ wg `surface_configured`, dx
    `surface_configured` (swapchain + RTVs); engine `pipeline_created` (per window) ↔ none (probes share window 1's
    pipeline; same format). Window 1 engine order has no `shader_module_created` / `first_submitted` (SB1 adds);
    probe `instance_created` (dx = DXGI factory) ↔ engine `instance_created`.
  - Adapter: P-dx walks `EnumAdapterByGpuPreference(HIGH_PERFORMANCE)`, first hardware D3D12 adapter = wgpu-hal
    dx12 enumeration order (upstream source, not vendored here); runner throws unless every run reports the same
    vendor:device id (dev box: 4318:11141 both).
  - M8: QueryVideoMemoryInfo node 0 LOCAL / NON_LOCAL CurrentUsage. wg matches DXGI by vendor+device; this box lists
    0x10DE:0x2B85 under 2 LUIDs (163D4, 27EC6) with identical per-process usage (checked: one-LUID build reads
    exactly half the sum) → ambiguous matches report the max, never a sum; 0 matches → null.
  - Parity: FIFO ↔ Present(1,0); BGRA8 sRGB view; one device shared by all windows; dx 2 flip-discard buffers (wgpu
    default latency → 3; floor stays minimal). P-wg = engine Windows policy (DX12-only instance, `gpu_instance.c`), no
    dual-source feature.
  - Dev box (NVIDIA 0x10DE:0x2B85, 1 window 960×640, hidden, N=1, `-O2`): Present S_OK / wgpu Optimal, not
    occluded (also 3 windows); idle 3 s → 0 wakes both. Process creation → first present ms, cold-ish run / next run:
    P-dx 474 / 295, P-wg 479 / 303. Stage deltas ms (cold / warm):
    | stage | P-dx | P-wg |
    |---|---:|---:|
    | pre-main | 43 / 32 | 37 / 42 |
    | instance | 9.5 / 8.7 | 23 / 11 |
    | adapter | 74 / 73 | 307 / 191 |
    | device | 296 / 150 | 38 / 35 |
    | swapchain / configure | 3.8 / 3.5 | 3.7 / 3.5 |
    | shader module | 0.1 / 0.2 | 0.7 / 0.4 |
    | pipeline | 33 / 0.6 | 57 / 6.7 |
    | submit + present | 2.9 / 2.1 | 3.7 / 3.0 |
    → wgpu adapter stage already holds D3D12 device creation (wg adapter+device ≈ dx adapter+device); W at FF ≈ 8 ms
    warm here, pipeline (naga + FXC, no cache) the visible wgpu share. N=1 → indicative only; SB5/SB6 own medians.
  - Memory, 1 window, rerun with M8 (MiB, P-dx / P-wg): first present WS 73 / 154, private 95 / 333, GPU local
    25.6 / 186.9, non-local 25.4 / 91.4; settled idle private 95 / 323; after release private 57 / 284, GPU 0 / 0.
    3 windows 800×600: GPU local 32.8 / 197.8. → wgpu device stage alone +229 MiB private, +164 MiB GPU local
    (gpu-allocator / staging pre-reservation suspected, unproven). W ≈ +81 WS, +238 private, +161 GPU local → far
    over B7 (24 / 32 / 16), would trip V2 (48 / 64 / 32) if it holds at N=15 + iGPU. The ~290 MiB private kept after
    engine release (Problem) matches P-wg (284) not P-dx (57) → wgpu-side, not driver. Flag to lead / SB6.
  - Cause found (research lane 2026-11-13; scratch A/B, N=3, same box, prebuilt v29.0.1.1 = Cargo.lock wgpu-hal
    29.0.3, gpu-allocator 0.28.0). W at first present, MiB (private / WS / GPU local):
    | variant | private | WS | GPU |
    |---|---:|---:|---:|
    | prebuilt as shipped | +237.6 | +80.3 | +161.3 |
    | + maxNonSamplerBindings 16384 (no patch) | +207.6 | +80.3 | +131.2 |
    | source, MemoryUsage hint | +49.7 | +20.7 | +41.3 |
    | MemoryUsage + 2048 bindings | +18.1 | +20.1 | +10.8 |
    → contributors: Performance hint (wgpu-native `conv.rs:494-495` hard-codes default) → 128 MiB device block taken
    by wgpu-core's 512 KiB zero buffer + 64 MiB upload block (~180 MiB total); 1M-entry view heap 30.5 MiB. Debug /
    validation off (flags 0) → not a factor. After release: 73.5 vs prebuilt 293. Fixes: L4 (#619 backport, needs
    D2a) + L4a (no patch). Residual within B7 (WS margin ~4 MiB). Preliminary: one dGPU box, iGPU (Q17) unmeasured.
    sb0 baseline (SB6) stays unpatched for honest attribution — except L4a, merged before SB6: SB6 on master
    measures engine and probe with L4a on; `--wgpu-default-bindings` / `WGPU_DEFAULT_BINDINGS` serve only an A/B vs
    the pre-L4a engine (cc0c396).
  - Deviation: + `floor_probe_common.h` (4th file, avoids duplication) and `tools/floor_probe_log.py` (Python parser so
    the runner's validation is unit-tested).
- L4a (2026-11-13, branch sb/l4a): `src/render/wgpu/descriptor_budget.c3` chains `WGPUNativeLimits` on
  `requiredLimits` in `initialize_device`; all other limits stay UNDEFINED (device reads back byte-identical standard
  limits). Bindings: generator adds `wgpuDeviceGetLimits`, `WGPUNativeSType`, `WGPU_(NATIVE_)LIMITS_INIT`.
  - Value: need = reserve 1 (wgpu dx12 takes one descriptor per device, measured) + 3 views per group (atlas, image,
    coverage; no other bindings) × peak groups per State 36 (atlas 1 + 7 live pages + 7 candidates built before old
    pages close + 7 × 3 pages retired in in-flight frames: frame latency 2 + encoding 1; assumed, unmeasured, as
    offscreen capture waits for the GPU) × 256 States per device = 27649 → 32768 (next pow2) = 1 MiB heap (vs
    16384 in the plan: that would not cover 256 windows at peak). Conservative: every State charged its peak at once.
    `$assert`s fail the build if bound < need or State budget < `gpui::CURRENT_WINDOW_LIMIT` (`window_backend.c3`);
    bind arrays and `entryCount` use `DESCRIPTORS_PER_GROUP`.
  - State budget enforced: the device pool is per thread (all Apps + shared offscreen), the window limit per App →
    `matching_device_context` admits a State only while `references < state_budget`; the next opens a new device.
  - Measured live need (DX12 offscreen, 1 State): open = reserve + 3; first 7 pages = 25; replacement = 46
    (candidates); 2 States sharing a device = reserve + 2×24 + 21 = 70 (candidate builds never overlap: main thread).
  - Heap full: bind group fails as OOM (Validation, "Not enough memory left") → wgpu-core loses the device → lost
    callback fires on the next wgpu call; wgpu-native `wgpuQueueSubmit` aborts the process on a lost device. Fix:
    `submit_frame` checks `context.lost` after Finish → RENDER_FAILED. Residual race (loss between check and submit)
    is inside wgpu-native, not closable here.
  - Check: `tests/renderer/descriptor_heap.c3` (focused `descriptor_heap`, 56 checks): device reports exactly 32768
    on DX12 + Vulkan, unchained default 1000000, standard limits identical, 24-round 7-page churn clean; DX12 edges:
    atlas−1 → INITIALIZATION_FAILED, exact/live−1/live/candidates−1 → RENDER_FAILED + loss reported (no abort),
    candidates and +1 churn clean, shared device 70 clean / 69 fails as shared loss, different bound never reuses a
    device (bound is in the reuse key); State budget (seam 2): budget−1 joins, at budget the next State opens a new
    device, which then admits up to its own budget, a close frees one admission, a different budget never reuses.
    Seams: `PixelBackend.non_sampler_bindings` (0 = engine, `WGPU_DEFAULT_BINDINGS` = chain nothing),
    `PixelBackend.descriptor_state_budget` (0 = 256). Red: bound 16384 → `$assert` build error; budget 255 →
    window-limit `$assert` build error; chain removed → "Device reports exactly the engine bound" fails; submit guard
    removed → process abort in `wgpuQueueSubmit`; bound dropped from the reuse key → "A different bound never reuses
    a device" fails; `references < state_budget` dropped → "A device at its State budget admits no more" fails.
  - Probe: P-wg requests `FLOOR_NON_SAMPLER_BINDINGS` 32768, ADAPTER appends `non_sampler_bindings`; trailing
    `--wgpu-default-bindings` keeps wgpu default (A/B vs pre-L4a only, see SB4 cause note). `test_floor_probe_log.py`
    fails on engine/probe drift (shown red with 32767).
  - Follow-ups: windowed churn measurement of retired groups (margin 32768 − 27649 covers 3 retired frames per
    State, not 4); `descriptor_heap` fixture is in no gate script yet (tools/speed lane adds the diff mapping). Run:
    `tools/check-focused-runtime.ps1 -Entry tests/focused/descriptor_heap.c3 -Include
    tests/renderer/descriptor_heap.c3`.
  - A/B, dev box (NVIDIA 0x10DE:0x2B85), hidden, interleaved. P-wg 1 window 960×640, N=4 each, medians
    (MiB; GPU local zero spread, private ±1 MiB):
    | stage | default | L4a | Δ |
    |---|---:|---:|---:|
    | device GPU local | 179.69 | 150.13 | −29.56 |
    | first present GPU local | 186.88 | 157.32 | −29.56 |
    | first present private | 333.6 | 302.9 | −30.7 |
    | first present WS | 153.3 | 152.9 | ≈0 |
    Engine `check-prototype-idle.ps1 -BackendSelection DX12Only` (`-O1 --safe=yes`), master cc0c396 vs sb/l4a, N=5
    each, medians private MiB: device_created 350.72 → 319.76 (−31.0); first present 396.60 → 368.39 (−28.2); peak
    400.16 → 371.57 (−28.6); after host release 300.93 → 272.54 (−28.4); peak WS 204.0 → 203.9 (≈0). Engine has no
    GPU-memory metric (SB3); GPU side from probe. Auto selection on this box picked Vulkan (backend 6) → no heap
    effect there; DX12Only used.
