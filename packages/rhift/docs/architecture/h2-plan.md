# H.2 deferred findings: triage + steps (design doc)

Status: PLAN, open calls OC1-OC11 taken as defaults (ABI calls delegated, user 2026-11-16). Base master 3be57ea.
Sources: ROADMAP "Deferred to H" (R132-R168 = line numbers @3be57ea), H.2 line (ROADMAP:75),
docs/architecture/h1-review.md, rq13-shader-tool.md §S1 security review.

## Problem
~37 deferred lines (each 3-10 items) + H.2 named items (S1 third verify, 0.2b gate containment). Must clear before
H.3 fuzz + M2 freeze. Some line text stale (fixed later), some wrong home, some real holes (threading, ABI rules,
gate). One line → many buckets.

## Approach
- Buckets: **a** fix in H.2 (step id) · **b** already fixed → delete (cite) · **c** move to later step · **d** accepted /
  doc only → delete (decision already recorded in step impl notes).
- "Untested:" rule (no effort cuts): testable today on WARP / 5090 / lavapipe → a; needs native fault injection → c 1.12
  (TEST_HOOKS fail points); needs absent hw / desktop states → d (sign-off manual list).
- Hardening rules: each fix lands with a test red on old code (proof in commit body); verifier before merge on
  threading / security / trust-boundary steps; reviewer high otherwise.
- Lanes: max 2. Lane 1 = core + rhift.h (one rhift.h owner) + abi_test.c. Lane 2 = tools / Python / gates / GPU tests.
  Each lane raises only its own floor keys.

## Triage
| Line | Items | B | Reason / target |
|---|---|---|---|
| H.2 | S1 third verify (never finished) | a | H.2c: fresh verifier over rq13 §S1 table (rq13:207-234) |
| H.2 | 0.2b gate containment / isolation | a | landed (2286b61, c4edb12; check.ps1:10-26, :449-498), never independently verified, nor 25efe7d / de47613 → H.2c verify |
| R132 | instance_destroy no lock, ignores in-flight unlocked calls | a | H.2a; instance.c3:75-89 vs rhift.h:16 "destruction thread-safe" |
| R132 | check-linux present_run discards skip-probe failures + free retry | a | H.2c; check-linux.sh:277-288. Xvfb race itself → H.2d |
| R132 | buffer_fits refuses all at 0 dedicated + 0 shared | a | H.2a; d3d12/resource.c3:89 |
| R132 | drain_lock per NativeDevice, shared ID3D12Device | a | H.2a; d3d12/device.c3:21,246 vs registry.c3:8-9 |
| R132 | untested: pin INVALID_ARG, device_destroy during wait, Vulkan shared deadline, B5 | a | H.2a tests |
| R132 | untested: removed device → LOST | c | 1.12 |
| R133 | wedged close: pNext messenger dangling, comment "keep no reference" | a | H.2b comment fix (vulkan/instance.c3:503-506); dormant per spec |
| R133 | C11 / C13 / C16 untested | c | 1.12 fail points |
| R133 | C6 GTX 1060 / RX 580 not run | d | sign-off (M3-OC3) |
| R133 | resize / acquire UNSUPPORTED / INTERNAL unlisted | a | H.2b (rhift.h:1155-1158, 1172-1178, :66-79) |
| R133 | core frees natives in use after drain timeout | c | 1.3: timeout → leak, not free; rhift.h:30-32 text then |
| R134 | D3D12 latency credit +1 frame after ResizeBuffers | a | H.2d measure first |
| R134 | A6 untested | c | 1.12 fail point |
| R134 | host own WAITABLE wait mixed with library wait after drop | a | H.2b text |
| R134 | instance_destroy ignores device in-call count | a | H.2a (= R132) |
| R134 | A5 thread-id reuse | b | h/h1-a5-tls (d59deaf, 980f370); delete on merge |
| R135 | fetch deadline misses connect / TLS / headers | a | H.2c; fetch.py:41,180 |
| R135 | compile write() re-reads manifest | a | H.2c; compile.py:285 |
| R135 | demo loads blobs without sha256 | a | H.2c; triangle_window.c:50-55 |
| R135 | DK1 TOCTOU verify→exec | c | H.3 |
| R136 | draw ids exclude base; T0 graphics+compute family | d | rhift.h + 2.4h notes |
| R136 | viewport 16384-65535 accepted, floor promises 16384 | a | H.2b; command.c3:24-25,436-437 |
| R136 | F12 probe empty shader, lavapipe skips | c | M4 4.0 |
| R136 | stray rhift.h edit | b | H.1 |
| R137 | F4 text; fence stages ≠ 0 untested | c | M4 4.3 |
| R137 | FenceOp stages 0; DeviceDesc*; heap pair / ID3D12Device per process; MAX images 8 | d | recorded |
| R137 | H0-31 read past range = OOB until ROBUST | c | M3 3.9 |
| R137 | B11 cache header 104 B | c | 1.13 |
| R137 | B8 blob feature scan | c | M3 3.2 |
| R137 | 8-image swapchains untested | a | H.2d |
| R138 | barrier model per adapter, COMMON create, UPLOAD/READBACK skip, DISCARD scope | d | recorded |
| R138 | 2nd ID3D12Device false leak report | b | B6 last-holder report (registry.c3:8-9) |
| R138 | untested: adapter without enhanced | d | sign-off (legacy gated via flag) |
| R138 | untested: buffer sub-range barriers | a | H.2f |
| R138 | enhanced aliasing / split | c | aliasing M4 4.11; split M2 2.1 |
| R139 | CUSTOM from 1, SRC1 reserved, *_COLOR in alpha, presets | d | recorded |
| R139 | CONSTANT factors need cmd_set_blend_constant | c | M3 new line |
| R139 | pixels MIN/MAX/SUBTRACT, non-ONE factors, write mask, no-INDEPENDENT_BLEND | a | H.2f |
| R139 | Vulkan hw WARNINGs on pipeline / golden | a | H.2d root cause |
| R140 | MAILBOX latency object; WAITABLE timeout rule; TEST_SUBOPTIMAL | d | recorded (test-bit rule → H.2b) |
| R140 | Vulkan WAITABLE (present_wait) | c | M2 2.1 |
| R140 | MAX_SWAPCHAIN_IMAGES 3 | b | 2.4g → 8 |
| R140 | intermittent ~2 s FIFO stalls | a | H.2d measure first |
| R140 | real SUBOPTIMAL Windows, no-tearing, multi-monitor | d | sign-off manual |
| R140 | DComp create failure | c | 1.12 |
| R141 | Barrier 64 B, queue rules, reserved ≠ 0, AddRef views, COMPUTE/COPY state rules | d | recorded |
| R141 | DISCARD aliasing | c | M4 4.5 / 4.11 |
| R141 | F7 COMPUTE / COPY untested | c | M4 4.2 |
| R141 | discard effect | d | contents undefined by design |
| R142 | layer fallback | d | recorded |
| R142 | lavapipe syncval WAW (probable false positive) | c | M2 2.2 |
| R143 | 64 B no shim, stages 0 = all, count 0 ≡ 1 | d | recorded |
| R143 | storage access / compare; STORAGE_RW unreachable | c | M3 3.4 / 3.9 / 3.10 |
| R143 | GPU read of stage-restricted binding | a | H.2f |
| R143 | fit refusal on stages-only diff | a | H.2b |
| R144 | flags need DEBUG; layer_settings; lavapipe UNSUPPORTED-only | d | recorded |
| R144 | flag reaches layer; seeded syncval hazard | b | C10 84bcc2e |
| R144 | abi_test floor 1194 | b | floors.json 1604+ |
| R144 | Vulkan GPU_CRASH_INFO; refusal paths; crash payload | c | 1.12 |
| R144 | GBV on WARP | a | H.2f |
| R145 | device arg, lazy refs, epoch, scan | d | recorded |
| R145 | O(n²) list dedupe | c | 1.14 |
| R145 | GPU list with many objects; 1024 / 65536 on GPU | a | H.2f |
| R146 | mips, zero = to edge, aspect / flags, backends 2D | d | recorded |
| R146 | floor 1093 | b | floors.json |
| R146 | sampling a mipped texture | a | H.2f |
| R146 | multi-slice footprint | c | M3 3.6 |
| R147 | 88 B; cast clear = own format | d | recorded |
| R147 | clear_* ignored when flag off / no attachment usage | a | H.2b OC3 |
| R147 | DS clear values | c | M3 3.3 |
| R147 | clear through cast view | a | H.2f |
| R147 | lavapipe DEBUG | c | M2 2.2 |
| R148 | NONE caps, READBACK_CACHED, H0-26 warning; caps bits off | d | recorded |
| R148 | layout floors 160/10/40 | b | floors.json 975/46/244 |
| R148 | ENHANCED_BARRIERS 0 until H0b | b | H0b merged |
| R149 | allocator thread-safe text | b | rhift.h:24-25, :141 |
| R149 | adapter_info lock; CPU handles; no-FL11_0 adapter | d | recorded |
| R149 | event / heap create failure | c | 1.12 |
| R149 | lavapipe exact counts | b | measured floors (bc17d7d) |
| R150 | extra ABI beyond brief | b | H0-22..25 accepted |
| R150 | B3 64 B | b | 2.4d |
| R150 | heap pair sized by first opener | b | H0-26 WARNING + caps |
| R150 | no TRANSIENT groups; RW storage; structured views | c | M4 4.9 / 4.11; M3 3.9 / 3.10 |
| R150 | UB 256 B; fit rule | d | recorded |
| R150 | heap / pool full, LINEAR/WRAP/MIRROR, identical-layout group | a | H.2f |
| R150 | mip > 0 copies | b | 2.4b |
| R151 | SUBOPTIMAL hint | b | H0d |
| R151 | rotation check weak (cold 5090 16/30) | a | H.2d |
| R151 | extent outside surface → OUT_OF_DATE; Xvfb harness | d | rhift.h:1172-1178 |
| R151 | VK_SURFACE | b | C3 UNSUPPORTED |
| R151 | XCB / Wayland on GPU; lavapipe validation | c | M2 2.2 |
| R151 | 3-image chain, surface lost, mutable-format refusal | a | H.2d |
| R151 | acquire then destroy | b | A3 |
| R152 | dynamic-UB cap; optional features | b | 2.4a |
| R152 | vulkan.py KHR→1.4 promotion unreviewed | a | H.2c |
| R152 | dyn offsets ascending | d | header text |
| R153 | window can't hide; present holds queue lock | d | rhift.h:1148-1149 |
| R153 | no desktop / locked / RDP | d | sign-off manual |
| R153 | NOT_READY, OUT_OF_DATE after failed resize, 2nd swapchain same window, window destroyed first | a | H.2d |
| R153 | LOST in present | c | 1.12 |
| R153 | waitable / DComp / premul / mailbox | b | H0d |
| R153 | HDR | c | NEW M2 2.5 (RQ-9 T0 gap, reqs:102-104) |
| R154 | PAM, tol 1, front face CW | d | recorded |
| R154 | 5090 blend at tolerance limit | a | H.2d measure diff distribution |
| R154 | stale `--update-golden` text | a | H.2f doc fix |
| R155 | legacy only; legacy DISCARD; clear WARNINGs | b | H0b; 2.4e; H0c |
| R155 | begin signature change | d | recorded |
| R155 | recording under instance lock | c | M4 4.1 |
| R155 | MT pools | a | H.2a |
| R155 | D3D12 pool exhaustion, MRT, instancing | a | H.2f |
| R155 | allocator / Close / Reset / submit failure | c | 1.12 |
| R155 | scratch OOM | a | H.2e allocator sweep |
| R155 | UAV / GLOBAL barriers | c | M3 3.9 |
| R156 | *(uint*) blob reads | b | A1 d803c39 |
| R156 | serializer / RootSig / PSO failure | c | 1.12 (host OOM → H.2e) |
| R157 | heap full | a | H.2f |
| R157 | E_OUTOFMEMORY, Map failure | c | 1.12 |
| R157 | 0x1688 hand-defined | a | H.2c |
| R157 | lazy heaps | d | recorded |
| R158 | one VkDeviceMemory per resource | c | M4 4.5 |
| R158 | OOM / bind / map, no memory type, format unsupported | c | 1.12 (+ H.2e host OOM) |
| R159 | below-T0 | b | C6 vk_floor_test |
| R159 | device lost | c | 1.12 |
| R159 | no debug layer | d | SKIP path |
| R159 | lavapipe floor; 8 waiters | b | measured floors; H0f H0-14 |
| R160 | two instances share device | b | B1 / B6 registry |
| R160 | TEST_HOLD; 10 s cap | d / c | recorded; 1.3 |
| R161 | probe 155 ms | b | H0f H0-30 |
| R161 | 2 RhiftDevices → false leak | b | one NativeDevice per adapter per instance + B6 |
| R161 | debug-missing SKIP; driver caches | d | recorded |
| R162 | Vulkan pin hash flip not red-proved | a | H.2c |
| R162 | libx11-dev | d | user env |
| R163 | declared push size | b | core bounds by layout size |
| R163 | half / bool / double / padded / float3x3 / nested | c | lane S S5 (on demand) |
| R164 | comparison samplers | c | M3 3.4 |
| R164 | bindless / arrays / MSAA / parameter blocks | c | M3 / M4 4.9 |
| R165 | cross-instance handles; use after instance_destroy | d | rhift.h:12,15 (text narrowed in H.2b) |
| R165 | unlocked query vs destroy | b + a | A2 5e34154; stale comments device.c3:2-3, queue.c3:5-7 → H.2a |
| R166 | firstVertex = 0; base-vertex decision | b | 2.4h + D4 221f61b |
| R166 | dual-source fixture | c | M3 (SRC1) |
| R167 | tests: panic reentrancy, mem_free null free_fn | a | H.2c |
| R167 | hard links under build/ | a | H.2c |
| R168 | never-abort audit before freeze | a | H.2e baseline + M2 2.6 delta (OC8) |
| new | contract / `!!` gate rule skips src/core + src/pal | a | H.2e (check.ps1:337-338; text.c3:31 `@require`) |
| new | test-only bits inconsistent (TEST_HOLD 0x1 vs TEST_SUBOPTIMAL 0x80000000) | a | H.2b OC7 |

## Steps
Lane 1: (A5 merge) → H.2a → H.2b → H.2e. Lane 2: H.2c (now) → H.2d (after H.2a merges) → H.2f.
Conflicts: A5 touches command.c3, abi_test.c, floors.json, nostd/checks.c3 → H.2a + H.2c nostd item wait for A5 merge.
rhift.h + abi_test.c lane 1 only. H.2c 0x1688 + H.2a both edit d3d12/resource.c3: rebase. Inline GPU floors: H.2a
first, then lane 2.

- **H.2a threading + lifetime** (lane 1; verifier)
  - `instance_destroy`: under lock mark every device DYING; flush held work; wait unlocked for in-call counts (≤ 10 s
    total). Timeout → ERROR + TIMEOUT, instance kept (as A2).
  - D3D12 `drain_lock` → registry entry (one per ID3D12Device). `buffer_fits`: memory 0 → skip that bound (INFO once).
    Lock-policy comments current (device.c3:2-3, queue.c3:5-7).
  - Tests red on old: unit `instance_destroy_races_unlocked_calls` (NONE, threads in queue_wait TEST_HOLD +
    device_wait_idle, poisoning test allocator); buffer_fits memory 0 unit.
  - New coverage: pin INVALID_ARG (destroy / resize / 2nd acquire during blocked acquire, both backends);
    device_destroy during queue_wait; B5 queue_wait 50 ms vs presenting thread; Vulkan shared deadline ≈ timeout not
    2×; MT pools 2 threads × own pool × 1000 lists golden-equal (D3D12 + Vulkan + lavapipe). Drain lock: two DEBUG
    instances one adapter stress smoke + verifier argument.
- **H.2b pre-freeze ABI rules + text** (lane 1, sole rhift.h owner; verifier)
  1. Status semantics block rhift.h:66-79 (universal set; per-entry lists extras only; fix acquire / resize).
  2. Viewport w/h ≤ 16384 else INVALID_ARG.
  3. clear_* tighten (OC3).
  4. Ignored-field audit: every "ignored" in rhift.h → refused when set or reason written; table in impl notes.
  5. Threading / lifetime text per H.2a (rhift.h:12-25) + host WAITABLE wait after drop.
  6. Test-only bit rule (OC7).
  7. abi_test fit refusal on stages-only diff.
  8. Vulkan wedge comment.
  - Check: abi.py regen → pins byte-identical; each tightened rule has abi_test case red on old; gate `-Hardware` + Linux.
- **H.2c supply chain + gate verify** (lane 2; verifier; security row per mitigation)
  1. S1 third verify: walk rq13 §S1 table; each row test exists + one mutation red. Findings → fix red-on-old.
  2. Gate verify: containment / fresh-artifact logic (25efe7d, de47613, c4edb12, 2286b61). Hard-link refusal under
     build/ (link count > 1) + red proof.
  3. fetch: one wall-clock deadline from before `open`; stub opener stalling in open → FetchError.
  4. compile.write uses built manifest bytes; test edits manifest between build and write.
  5. Demo uses `gpu_blob.h` sha256; gate builds demo; tampered blob → refused.
  6. check-linux present_run: one run, classify SKIP vs result from its output, no retry; red proof.
  7. Vulkan pin hash flip red proof.
  8. Generate D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING (d3d12.py, cl-checked); drop resource.c3:7.
  9. Review vulkan.py promotion paths + tests/bindings case.
  10. nostd: panic-in-panic traps once; mem_free null free_fn (after A5 merge).
- **H.2d present investigations + swapchain tests** (lane 2 after H.2a; verifier if swapchain threading fix)
  - Measure first (impl notes: root cause or "accepted" with numbers): ~2 s FIFO stall (20 runs, per-present
    timestamps); Vulkan rotation 16/30 cold; D3D12 latency after ResizeBuffers; Vulkan hw WARNINGs; 5090 blend diff
    distribution.
  - Tests: NOT_READY via minimize; window destroyed first → OUT_OF_DATE / LOST, never crash; 2nd swapchain same window
    → INVALID_ARG; 3- + 8-image chains; mutable-format refusal; resize outside surface → OUT_OF_DATE; Xvfb OUT_OF_DATE
    race fixed in present.c X11 path (20 Linux runs green).
- **H.2e never-abort baseline** (lane 1 after H.2b; before H.3; verifier)
  1. Inventory every trap / UB source reachable from ABI entry (safe + `--safe=no -O3`): host index, null deref,
     int → enum casts, fn-end fallthrough, div / mod / shift by host values, slices, `@require`, `!!`. Each: guard or
     justification row.
  2. Gate: extend check.ps1:337-338 rule to src/core + src/pal; ratchet regex for `unreachable` / enum casts with
     allowlist file.
  3. Host-allocator failure sweep: fail call N (1..total) per abi_test scenario (NONE) + gpu resource / command (WARP,
     lavapipe), own env mode + floor key. Status only, no trap, alloc == free at destroy.
- **H.2f GPU coverage** (lane 2 after H.2d; reviewer medium unless backend fixes)
  - Goldens (RHIFT_GOLDEN_RECORD + user look): blend ops, sampler modes, mip sampling, MRT, instancing, clear through
    cast view.
  - Non-golden: stage-restricted binding read, identical-layout group, buffer sub-range barriers; heap full, D3D12
    pool exhaustion, list with 65536 refs; no-INDEPENDENT_BLEND unit; GBV on WARP; m1 golden text fix.

## Verification
- Every step: `tools/check.ps1` green; GPU steps `-Hardware`; shader steps `check-shaders.ps1`.
- Each fix: red-on-old proof in commit body. Verifier before merge: H.2a, H.2b, H.2c, H.2e (+ H.2d if threading fix).
- Phase end: all gates + security review; reviewer high; tick H.2; roadmap edits below.

## Roadmap edits (when H.2 closes)
- Delete "Deferred to H" b / d / a rows.
- Sub-bullets: 1.3 drain timeout → leak + rhift.h:30-32; 1.12 TEST_HOOKS native fail points (list above); 1.14 dedupe
  hash set; M2 2.1 Vulkan WAITABLE + split barriers; M2 2.2 lavapipe syncval + DEBUG, XCB / Wayland GPU; M3 blend
  constant; S5 S4 type gaps.
- New: M2 2.5 HDR output (RQ-9); M2 2.6 freeze checkpoint (never-abort delta + allocator sweep over M2 code, then
  freeze). H.3 keeps DK1 + fuzz + review.

## Format / bump
RHIFT_API_VERSION_1 unchanged; no layout change (pins identical). Rules tightened in place pre-freeze. No cache /
lock schema change. Floors only rise.

## Open calls (defaults taken)
- OC1 instance_destroy waits ≤ 10 s for calls already inside; TIMEOUT → kept; not-yet-entered calls = host contract;
  no global registry; rhift.h:16 narrowed.
- OC2 viewport cap fixed 16384. OC3 clear_* without CLEAR_VALUE / CLEAR_VALUE without attachment usage → INVALID_ARG.
- OC4 wedged-teardown free → 1.3. OC5 drain lock in registry entry. OC6 buffer_fits memory 0 → skip bound.
- OC7 test-only flags bit 31 everywhere. OC8 never-abort baseline H.2e + delta M2 2.6.
- OC9 HDR M2 2.5; Vulkan WAITABLE 2.1; XCB / Wayland + lavapipe syncval 2.2. OC10 dedupe → 1.14.
- OC11 doc length cap 250 lines.

## Implementation notes
(per step, when done)

### H.2a (threading + lifetime)
- instance_destroy (OC1): `Instance.dying` stands in for "every device DYING" (device lookups STALE, device_create +
  2nd instance_destroy INVALID_ARG); flush all queues; nap unlocked till no in-call count and no device_destroy
  quiescer (`Instance.quiescing`), ≤ `destroy_wait_ns` (10 s; field so the unit test can bound it). Timeout → ERROR +
  TIMEOUT, dying cleared, instance kept.
- NONE queue_wait now blocks on a held serial up to the timeout (1 ms naps) → threads can park in it (red proof).
- OC5: `LiveDevice.drain` mutex; reg_add returns the entry; lock order instance → registry → entry drain.
- OC6: pure `buffer_fit_why(size, memory, mem_bytes, va)`; memory 0 skips that bound, INFO once per device.
- Red on old: `instance_destroy_races_unlocked_calls` (TIMEOUT `10 != 0`); `buffer_fits_memory_zero` (`51 != 0`).
  Mutant reds: B5 (take_event via queue lock → 3005 ms), C7 (`acquire_left` = full timeout → `50000000 != 20000000`).
- Deviations: device_wait_idle cannot park on NONE (it flushes holds itself) → red uses queue_wait threads only. B5 =
  unit test holding NativeQueue.lock (end-to-end held frame + blocking Present would need that lock for its own
  release). Vulkan shared deadline = pure `acquire_left` unit, no end-to-end timing. Pin INVALID_ARG on hw: D3D12
  only; Vulkan park needs presented TEST_HOLD frames = validation error (present waits on hold-gated binary
  semaphore); core pin both states via NONE unit. Drain stress = smoke (callback mode drains at attach / report only).
- Coverage: device_destroy during queue_wait (queue.c), MT pools 2 × 1000 lists golden-equal (golden.c, not in
  g_compared), drain stress (device.c, D3D12 DEBUG).
- Floors: c3_unit_tests {windows 31, linux 29}; D3D12 device 172 queue 580 golden 303 present 2574; Vulkan hw queue
  581 golden 302; lavapipe queue 581 golden 302.
- rhift.h text for H.2b (rhift.h:12 + :16-23): "RhiftInstance lifetime is a host contract: instance_destroy waits
  (≤ 10 s) for calls already inside the library; a call that has not entered yet when it starts is the host's to
  prevent. While it waits, calls on the instance's devices -> STALE_HANDLE, device_create and a second
  instance_destroy -> INVALID_ARG; on timeout it returns TIMEOUT + ERROR and the instance stays alive and usable."

### H.2c (supply chain + gate)
- Done (h/h2c-supply): items 1-10; walk + mitigation tables in rq13 §S1 "H.2c verify". Found + fixed: unpinned
  `vk_video/*.h` in the cl Vulkan check; Linux panic printed twice (POSIX debug = stderr).
- Present on WSLg `:0` (in-gate 3/4 red, standalone 1/25, `swapchain_resize` -> OUT_OF_DATE) once item 6 dropped the
  retry: harness race, pulled forward from H.2d. WSLg XWayland has a window manager -> XResizeWindow applies after
  XSync (measured: lag on most resizes, ~1 ms, worst 98 ms) -> surface currentExtent old -> library rule correct.
  Fix: present.c `win_settle` polls XGetGeometry (bounded 2 s) after map / resize; asserted call never retried.
  Deterministic check: `swapchain_resize` to a size the window does not have yet -> 8 (OUT_OF_DATE), same size
  after the window settled -> 0. Linux present floor 1794 -> 1823 (one check per settle).
- SDK `Include/` shadowing: `tools/bindings/include_closure.py` checks every header cl (`/showIncludes`) / gcc
  (`-MD`) opened under the SDK root (lexical path: links / junctions under the root count) is a sha256 pin.
  Planted `Include/stdint.h`: old gate green, closure red. Floor `layout_vulkan_sdk_headers` 18 / 18.

### H.2b (pre-freeze ABI rules + text)
- Status block above the RHIFT_* codes: universal set + one driver-failure mapping line (OOM / LOST / UNSUPPORTED /
  INTERNAL + ERROR); per-entry lists extras only. resize + UNSUPPORTED (Vulkan rebuild > MAX images) + "no images
  after any failure past arg checks"; swapchain_create + Vulkan OUT_OF_DATE (build extent / surface lost). TIMEOUT /
  NOT_READY / OUT_OF_DATE return sites grepped: all named (device_wait_idle infinite: no TIMEOUT).
- OC2: `VIEWPORT_MAX_EXTENT` 16384 C3 const (no new #define → pins untouched). OC3: byte compare (-0.0 / NaN set);
  color format + flag: clear_depth / clear_stencil must be 0 (was silently ignored). 64-B host unchanged.
- OC7: every test-only bit = 0x80000000 in its field. TEST_HOLD 0x1 → 0x80000000; TEST_HOOKS 0x8 → 0x80000000 (lead
  follow-up; 0x8 now unassigned → UNSUPPORTED). Pins: only those two values move (abi_layout.c3 + layout_abi.c).
- Ignored audit (rhift.h "ignor*"; "no effect" sites out of word scope: NONE instance flags, device flag on Vulkan /
  NONE, frames_in_flight, NONE swapchain shapes):

  | field | was | now |
  |---|---|---|
  | clear_* w/o CLEAR_VALUE / w/o COLOR_ATTACHMENT / depth+stencil on color | ignored | INVALID_ARG (OC3) |
  | push block d3d_register / d3d_space (Vulkan) | checked | reason: portable desc |
  | graphics `entry` (D3D12), `semantic` (Vulkan) | checked | reason: portable desc |
  | blend factors under MIN / MAX | checked | reason: unused by both APIs |
  | WIN32_HWND `display` (D3D12) | unread | reason: one desc carries Vulkan's HINSTANCE |
  | ColorAttachment `clear` when load_op != CLEAR | unread | reason: hosts reuse structs (as D3D12 / Vulkan) |
- R134 rule: party that waited for a dropped WAITABLE frame owns the next wait; switch only after a present.
- R133 comment: wedged close leaves the pNext create-time messenger dangling but dormant (spec: create / destroy
  only). R143 stages-only fit: coverage, no red-on-old (group_fits already bytewise).
- Red on old: TEST_HOLD 0x1 submit `0 != 6`; viewport 16385 / 20000 / 16384.5 `0 != 1` (inside rendering);
  clear_* 8 cases `0 != 1`; TEST_HOOKS == 0x80000000 + flags 0x8 `0 != 6`. Floors: abi_test 1670 → 1697.
- NONE queue_wait: nap event create failure TIMEOUT → INTERNAL (rhift.h: infinite waits never TIMEOUT). No test: PAL
  has no fault seam for Event.init. Doc now > OC11 250-line cap (284 before H.2b).
- Verifier round (lead calls): UNSUPPORTED sites named in rhift.h, kept: begin_rendering color_count 0 (attachment-less,
  T1), unassigned backend id (forward compat; carved out of unknown enum → INVALID_ARG). Driver-failure UNSUPPORTED
  covers caps / format-feature refusals. NativeWindow reserved0/1 INVALID_ARG → UNSUPPORTED (block rule); red on old
  2 cases `1 != 6`.
- 2nd verifier round (lead calls): D3D12 PSO E_INVALIDARG → INVALID_ARG kept (runtime refusing the desc = host
  error), now named in the status block + graphics_pipeline_create entry. Correction: 92e8460 claimed the mapping
  sentence matches status_of; it missed this site (pipeline.c3 maps E_INVALIDARG itself, outside status_of).
  Unused color target reserved0 INVALID_ARG → UNSUPPORTED (reserved first, every entry); red on old 2 cases `1 != 6`;
  abi_test floor 1697 → 1699.
- Deferred → M2 parity: Vulkan has no shader ↔ layout check at pipeline create (mismatch = validation error / UB);
  core shader ↔ layout match validation would give both backends the D3D12 INVALID_ARG answer.
- Sweep (self, final): every `.reserved*` check in src/rhift + src/backend → UNSUPPORTED (device, texture, view,
  layout / set / binding / push, bind group + entries, pipeline desc / streams / attrs / color targets, rendering +
  attachments, barriers, NativeWindow); FenceOp unread (non-empty waits / signals UNSUPPORTED until fences);
  AdapterInfo / DeviceCaps reserved are outputs. INVALID_ARG from driver results: D3D12 PSO E_INVALIDARG and Vulkan
  NATIVE_WINDOW_IN_USE (both named); d3d12 device_open adapter_index guard is behind the core check (unreachable).
  No other mismatch.


### H.2d (present investigations + swapchain tests)
- ~2 s FIFO stall (R140): accepted, OS side. D3D12 only: 20 runs hw = 9 stalls in 7 runs, each one `Present` of
  2001-2014 ms (status OK), in frames / h0d modes / h0d waitable (WAITABLE swapchains too); Vulkan hw same window 0/20.
  At a stall `WindowFromPoint(32,32)` = the test window (uncovered; foreground = terminal). Variants, 10 runs each,
  runs stalled (stalls): base 8 (22), pump before each present 9 (23), window at (300,300) 5 (6),
  NOREDIRECTIONBITMAP 4 (7), 300 ms settle after show 6 (13), non-topmost 4 (20): none removes it -> DWM / DXGI
  timeout, no rhift cause found. present.c now times every acquire / submit / wait / present / resize per section,
  prints `timing:` + every call >= 250 ms (`RHIFT_PRESENT_TRACE=1`: all calls); measured, never asserted.
- Vulkan rotation (R137 weak check): 20 hw runs: 27/30 x17, 28/30 x3 (D3D12 30/30 x20); repeats = driver handing the
  same image back (`index sequence` printed). Check now: index < image_count each frame + >= 2 images used.
- D3D12 latency credit after ResizeBuffers (R134): accepted, asserted. WAITABLE latency 1, wait_ms per frame before a
  mid-frame resize 0.00 3.39 5.20 5.28 5.36 5.43, after 0.00 3.98 5.49 5.36 5.41 5.20 (no extra free frame, no extra
  wait). Probe: after ResizeBuffers with the slot taken the waitable is never signaled (mid-frame / after present /
  first frame: 0 0 0; positive control `take` = 1) -> library's own drop credit is the only one.
- Vulkan hw WARNINGs: (a) loader "Failed to open JSON file ...EOSOverlayVkLayer-Win64.json" = stale Epic implicit
  layer registration on this box (host env, not rhift); (b) `attr_vs` folded `uv * 0.0` -> "Vertex attribute at
  location 1 not consumed" per pipeline: fixed (tri.slang reads uv through a never-hit sentinel; blobs rebuilt;
  Vulkan present warnings 6 -> 4); (c) pipeline test's intended UNSUPPORTED reasons.
- 5090 blend vs tol 1: accepted. 20 runs each D3D12 + Vulkan hw: identical every run, 768 px differ, max delta 1,
  0 over (analytic 191.25 between roundings); WARP vs analytic 701 differ max 1, vs golden (= WARP) 0.
- Fixes (red on old lib: present.c `errors == 0 -> 1` both backends, old_d3d12 / old_vulkan runs):
  - 2nd swapchain, same window: D3D12 INTERNAL + ERROR, Vulkan NVIDIA INVALID_ARG + ERROR, lavapipe OK (2 swapchains).
    Now core rule (one per window per device, `same_window`) -> INVALID_ARG, no log; other device: D3D12
    E_ACCESSDENIED -> INVALID_ARG + WARNING (bindings gain E_ACCESSDENIED), Vulkan `fail()` logs WARNING for
    host-caused OUT_OF_DATE / INVALID_ARG results.
  - Window destroyed first: D3D12 ResizeBuffers E_ACCESSDENIED -> INTERNAL + ERROR; now OUT_OF_DATE + WARNING. Vulkan
    caps SURFACE_LOST -> OUT_OF_DATE was logged ERROR; now WARNING. After: acquire OUT_OF_DATE, destroy OK.
- Tests (present.c `test_h2d`, both backends + lavapipe): 3 + 8 image FIFO chains (20 frames > 2 x ring, resize
  there + back; hw both give 8); same window same device / other device; resize outside surface (D3D12 OK = stretch,
  Vulkan OUT_OF_DATE until a good resize); window destroyed first (fresh window at x = 128); minimize host flow
  (IsIconic, client 0x0 -> resize 0 -> acquire NOT_READY; restore -> resize -> frame OK); latency credit. Mutable-
  format refusal: pure `view_format_list` + `view_formats_refused` + unit test (no driver lacks the extension).
- Minimize data: D3D12 never reports the minimized topmost tool window occluded (16 frames / 466 ms after
  SW_MINIMIZE all OK, hw + WARP); Vulkan hw: present NOT_READY at once, acquires NOT_READY after. Old minimize case kept.
- Open call: D3D12 window destroyed -> acquire / present keep returning OK (10 frames measured) until the host
  resizes (then OUT_OF_DATE). Brief's "OUT_OF_DATE / LOST" holds at resize, not at present.
- Extra windows sit right of the main one (x = 64 dcomp, 128 destroyed, 192 minimize); X11 own error handler counts
  protocol errors (Xlib's default exits).
- rhift.h text for the lead (after H.2b merge; status block already names surface lost -> OUT_OF_DATE and window in
  use -> INVALID_ARG on swapchain entries). Add to the status block after "swapchain / API)": "(those two log a
  WARNING line, not ERROR)". swapchain_create: "A window has at most one swapchain per device: a second ->
  INVALID_ARG (another device / API: the driver's answer; D3D12 + NVIDIA Vulkan refuse it, INVALID_ARG)."
  swapchain_resize: "A window destroyed before its swapchain: OUT_OF_DATE (acquire stays OUT_OF_DATE; D3D12 present
  may keep returning OK until then); destroy works. An extent the window does not have: D3D12 stretches (OK),
  Vulkan OUT_OF_DATE until a resize to the window's size."

### H.2e (never-abort baseline)
Detail + tables: docs/architecture/never-abort.md.
- Contract / `!!` gate rule now all of src (core text.c3 put_uint `@require`, pal mem_alloc / mem_free `[&in]` →
  explicit checks; red on old: panic 0xC000001D safe, 0xC0000005 unsafe). Ratchet `enum-cast` + `unreachable`,
  allowlist tools/never-abort-allow.txt (empty). Linux gate has no src scan (Windows step covers src).
- Alloc sweep (env RHIFT_TEST_ALLOC_SWEEP=1, floors `alloc_sweep_*`): abi_test NONE (safe + `--safe=no -O3`), gpu
  resource + command on D3D12 WARP + lavapipe. Found: Vulkan extension probe OOM read as "not offered" → instance /
  device create UNSUPPORTED (or presentation silently off); fixed → OUT_OF_MEMORY. No trap, no leak found.
- Driver / runtime value guards (Vulkan counts, names, heap index; D3D12 info-queue message, root error blob, adapter
  loop; QPF 0) have no red test: no fake ICD / DXGI shim (H.3 fuzz).
- S1 mutation walk = gate step (check-shaders.ps1, floor 15). NativeWindow reserved check moved ahead of the DCOMP
  shape rule in code (rhift.h "checked first" holds again; H.2b residual).
- After H.2d merge: rhift.h swapchain text (one per window per device, E_ACCESSDENIED, WARNING levels, Vulkan-only
  extent OUT_OF_DATE, D3D12 OK-until-resize); abi_test NONE pins one-per-window (red vs 9f43740 lib).
- Sweep widened: gpu queue + pipeline + present, many_views / many_samplers (8 creates dense + full-count growth
  bodies swept one run per allocation shape). Present sweep found core device_drain use-after-free (D3D12 wait-event
  OOM ignored → destroy / resize freed in-flight objects); fixed: non-allocating poll fallback. Gate: default = subset
  (abi + resource + command + queue), `-Sweep` / `-Hardware` / `check-linux.sh --sweep` = full. Unreached runs
  (wait event timing) tolerated when no status differs.
### H.2f (GPU coverage)
- Goldens +8 (cover.slang: `inst_vs` / `inst_ps` / `mrt_ps` via shader tool + lock), all analytic diff 0 first run,
  recorded on WARP, D3D12 WARP / legacy / hw + Vulkan hw + lavapipe match (0 recorded): `blend_ops` (8 bands:
  MIN / MAX / SUBTRACT / REVERSE_SUBTRACT, DST_COLOR / SRC_COLOR, ONE_MINUS_DST_COLOR / ZERO + alpha factors,
  write_disable R|A + G), `linear` (4x4 LINEAR CLAMP, samples on 1/16 texel steps), `address` (NEAREST WRAP top,
  MIRROR below), `mip_chain` (16x16, 5 solid mips, quads 16..1 px + mip_base 2 view), `mrt0` / `mrt1` (mrt_ps, target
  1 ONE / ONE ADD per-target blend), `instanced` (4 instances, per_instance stream, first_instance 3), `clear_cast`
  (castable UNORM + CLEAR_VALUE cleared through SRGB view). Static-sampler layouts re-render `linear` + `address`
  against the same goldens.
- Counts: golden D3D12 646 (was 303), Vulkan hw 645 (302); new `gpu_limits` 204 WARP + hw; lavapipe golden 645, limits
  204. Floors raised (also blob_check 104 -> 152, c3 unit 34 win / 32 linux), pins `goldens 17 compared, 0 recorded`.
- Non-golden (`test_stage_layouts` in golden.c, rest in new tests/c/gpu/limits.c): identical-layout reuse renders
  exact; FRAGMENT-only layout renders exact, group of the VERTEX|FRAGMENT layout on it -> INVALID_ARG; buffer
  sub-range copies (4 writes incl. overlap, 2 reads; RhiftBarrier has no range -> whole-buffer barriers between);
  view chains 2 x 1100 RTVs + 4200 SRVs (D3D12 CPU heap pages grow + recycle); pool lists max_pool_lists 1024 + 1 ->
  OOM (submits batched by RHIFT_MAX_SUBMIT_LISTS 256); refs 1024 + 65536 in one list (extra -> OOM, unrelated
  destroy scan, submit + wait); shader-visible heap full (D3D12 view (5,64) -> 2 groups, sampler (64,1) -> 1 group,
  OOM + WARNING, freed slot reused).
- Deviations: limits needs `max_objects = 80000` (handle table default 4096 caps objects before any pool / heap
  limit); no rhift.h text needed.
- Timings (65536 refs, measured, not asserted): group create D3D12 ~6.1 s (~94 us each: `range_take` linear bitmap
  scan from 0) vs Vulkan 0.37 s; destroy ~3.5 s both (~55 us each); bind 65536 refs 1.5 s (O(n^2) dedupe); submit +
  wait 3-4 ms. 1024 pool lists WARP 52 ms, hw D3D12 379 ms. Perf items -> 1.14 (lead routes), not fixed: D3D12
  `range_take` scans from slot 0 each create; group destroy ~55 us each both backends; O(n^2) list dup check.
- Bind group budget, one rule (lead follow-up; library fix, red on old): old Vulkan only had the driver pool
  (maxSets = descriptor_capacity, sampler pool = samplers + descriptors) -> hw NVIDIA (5,64) 5 groups, (64,1) 64;
  lavapipe allocates past maxSets: 128 groups, never refused (old lib + new limits.c on lavapipe: 8 failed). Now
  core `rhift::group_view_slots` (non-sampler, no DYNAMIC_OFFSET) + `group_sampler_slots` (dynamic samplers), D3D12
  sizes its ranges from them, Vulkan charges `NativeDevice.view_slots / sampler_slots` before
  vkAllocateDescriptorSets -> OUT_OF_MEMORY + WARNING "vulkan: descriptor pool full (RhiftDeviceDesc.<capacity>)".
  limits.c asserts the same count everywhere: (5,64) 2, (64,1) 1 on WARP, hw D3D12, hw Vulkan, lavapipe.
  Second follow-up: every group charges >= 1 descriptor slot (`group_view_slots` = max(1, views)), so Vulkan's
  live-set cap (maxSets = descriptor_capacity) is the shared rule; D3D12 takes the 1-slot minimum as a real heap slot
  (never written / bound: no table param). Dynamic-UB-only groups, capacity 3: old D3D12 WARP 128 groups (4 failed),
  now 3 on every backend. Unit `h2f_group_budget_rule` (slot rule incl. minimum + overflow-safe `slots_fit`). Left:
  D3D12 ranges are contiguous (fragmentation can refuse earlier); the Vulkan driver pool can still refuse on its own
  (per-type sizes, static samplers past one per set: generic "capacities" WARNING).
- rhift.h text for the lead (RhiftDeviceDesc capacity block, after "report what was granted."): "A bind group
  charges one descriptor_capacity slot per binding that is neither a sampler nor RHIFT_BINDING_FLAG_DYNAMIC_OFFSET,
  at least one per group, and one sampler_capacity slot per dynamic (non-static) sampler; a group that does not fit
  -> OUT_OF_MEMORY + a WARNING line, at the same count per budget on both backends (D3D12 budget = heap pair
  shared per instance + adapter; Vulkan = per device). Either can refuse earlier: D3D12 takes contiguous ranges
  (fragmentation); Vulkan pool per-type sizes refuse groups with more than one dynamic-offset buffer or static
  sampler sooner." (Lead edit after review: "same count" overclaimed.)
- Backend edit (flag): vulkan pipeline.c3 `blend_fits(desc, independent_blend)` pure, features_ok calls it; unit
  test `h2f_blend_fits_without_independent_blend` (op / mask / on-off differ refused, format-only differ + 1 target ok).
  Budget rule above: D3D12 bindgroup.c3 + Vulkan bindgroup.c3 / device.c3 edits (flag).
- GBV: D3D12 GPU-based validation now runs on WARP every gate (default + legacy barriers, ~2 s), hw rows under
  -Hardware as before.
- Warnings kept: D3D12 `clear_cast` 1 debug WARNING "clear values do not match" (clear value in texture format vs
  SRGB RTV; R147 cast clear = own format, hint only). Doc R154: RHIFT_GOLDEN_RECORD writes build/golden only, copy by hand.
- Contact sheet (user review): scratchpad h2f/h2f-goldens.png (row 1 blend_ops linear address mip_chain, row 2 mrt0
  mrt1 instanced clear_cast).

### H.2 close

- drain fix (core queue.c3): `drain_poll` exits early only on OK-and-done or LOST; any other query status keeps
  polling to the deadline -> TIMEOUT path + ERROR line (old: returned on first failure -> early free). Bound =
  `Instance.destroy_wait_ns` for both poll + wait. NONE unit fail points (`fail_queries` / `fail_waits`, not ABI
  reachable); unit `device_drain_polls_through_query_failures` red on old (`2 != 0`, 34/35).
- D3D12 debug reset (instance.c3 + registry.c3, under reg_lock): last instance close -> d3d12 lib refcount 0 ->
  debug / GBV / DRED flags cleared so the next DEBUG instance re-enables the layer. Old: second DEBUG instance had
  no info queue (oracle blind). device.c `test_debug_after_last_instance` red on old (16 failed), floors D3D12
  172->179, Vulkan hw 115->122, Linux device 114->121.
- Sweep oracle (gpu_common.h + alloc_sweep.h): every live-object line must say "0 leaked"; D3D12 "deleted while in
  use" message = FAIL; a clean run with DEBUG / Vulkan and no live line = FAIL (blind oracle). Red on old drain lib:
  present sweep `FAIL debug layer: object deleted while in use` then 0xC0000005.
- rhift.h: bind group budget text in RhiftDeviceDesc; never-abort.md re-cited to checks + 3 fix rows.
- Gates on 543e234: check.ps1 -Hardware 26/26 (980 s; sweeps abi 1050+1050, resource 526, command 396, queue 154,
  pipeline 472, present 374, all 0 failed; Linux --sweep green); check-shaders green; unit 35 safe + -O3.
- Security review (trust inputs -> bound -> test): contain.ps1 links / keys / outputs -> contain_test.ps1 (28);
  shader fetch deadline / https / size / symlink / pins -> test_fetch.py; edited manifest -> test_compile.py;
  demo blob sha -> check.ps1 demo_tamper; SDK include closure + Vulkan pin -> test_include_closure / test_vulkan;
  ABI inputs (reserved flags, viewport, submit counts, bind budget, host allocator) -> abi_test + alloc sweeps.
  Pipeline cache: no code yet (R137 -> 1.13), nothing to bound.
- Residuals -> H.3: driver / runtime value guards (no fake ICD / DXGI shim), D3D12 info-queue message parse
  hardening, ABI descriptor fuzz.
- Review follow-up (on 18d7479; check.ps1 -Hardware 26/26, 1023 s; sweeps unchanged, 0 failed; shaders untouched):
  - D3D12 flags reset only when d3d12.dll really unloads (new `pal::lib_resident`, generated GetModuleHandleExW /
    RTLD_NOLOAD bindings): a host-held DLL keeps the tools on, a later DEBUG instance reuses them. device.c
    `test_debug_while_host_holds_d3d12` red on old (4 failed). DRED + GBV variant `test_tools_after_last_instance`
    (INFO line logged again; red before the reset). B1 refusal test now asks GPU_VALIDATION (debug layer is on there).
    rhift.h: "on until the last instance is destroyed and d3d12.dll unloads".
  - drain_poll: backoff 1 ms doubling to 100 ms, one ERROR per drain (`quiet` backend query), `pal::sleep_ms` when no
    nap event (also device / instance destroy waits); TIMEOUT line prints the real bound. Unit test red on old (3 != 1).
  - gpu_common.h g_failed atomic. Floors: device D3D12 198, Vulkan hw 141, Linux 140; nostd 64 / 62, cwd 5.
  - Untested: the no-event sleep branch (event create cannot be forced to fail).
- Verifier follow-up (031023f + e621612; check.ps1 -Hardware 26/26, 996 s, sweeps + Linux --sweep green):
  - Residency checked at both ends under reg_lock (`reset_tools_if_unloaded`): last close (unloaded with it) + first
    open (host held past the last close, freed later). open_native: lock -> check -> lib_open -> holders++ in one
    region (lib_open ran outside the lock before). Blind spot (rhift.h + registry.c3): host holds past the last close,
    frees + reloads before the next instance -> looks resident, tools taken as on (WARNING "no ID3D12InfoQueue").
  - device.c: host-release stage in `test_debug_after_last_instance` + `test_tools_after_last_instance(host)` (red on
    e600a8a: 4 failed of 210); `test_tools_while_host_holds` runs before any debug device (a debug device pins
    d3d12.dll, a plain one does not; red on e35fe1a close-only reset: 2 failed); B1 DEBUG-only first, GBV variant last
    (mutant `need_debug ||` dropped: 3 failed, device removed).
  - drain_poll: LOST after a quiet query logs one ERROR (Vulkan OOM then loss). Untested (NONE cannot return LOST).
  - Floors: device D3D12 210, Vulkan hw 142, Linux 141. Vulkan "warp" (no sw adapter on Windows, not gated):
    `test_debug_after_last_instance` device_create fails there (2 failed); hw / lavapipe fine.
