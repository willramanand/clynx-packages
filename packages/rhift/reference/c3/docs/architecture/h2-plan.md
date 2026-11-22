# H.2 deferred findings: triage + steps (design doc)

Status: DONE (H.2 closed 2026-11-16, merge 62b1e80). Open calls OC1-OC11 taken as defaults (ABI calls delegated, user 2026-11-16). Base master 3be57ea.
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

## Implementation notes (trimmed at close; full text: git show 62b1e80:docs/architecture/h2-plan.md)
Every fix landed with a red-on-old test; floors only rose. Per step:
- H.2a threading + lifetime: instance_destroy waits <= destroy deadline for in-call counts; D3D12 drain lock in
  registry entry; buffer_fits memory 0 → skip bound; `acquire_left`; NONE queue_wait blocks. Verifier PASS.
- H.2c supply chain + gate: fetch deadline (connect/TLS/headers); compile single-read; demo blob sha256;
  `tools/lib/contain.ps1` (junction / symlink / hard link / future date refused); `tools/lib/linux_run.sh`;
  generated D3D12 4-component mapping; include-closure check; `win_settle` for WSLg resize race. Verifier PASS.
- H.2b pre-freeze ABI rules: test-only flags bit 31; viewport cap 16384; clear_* rules; status semantics block;
  reserved → UNSUPPORTED (NativeWindow, colour target reserved0, color_count 0, unassigned backend); D3D12 PSO
  E_INVALIDARG → INVALID_ARG. Verifier PASS (3rd).
- H.2d present: D3D12 E_ACCESSDENIED create → INVALID_ARG, resize → OUT_OF_DATE; WARNING level for host-caused
  results; one swapchain per window per device; 8-image + present tests. D3D12 FIFO 2 s stall → ROADMAP 2.0.
- H.2e never-abort baseline: `never-abort.md` inventory; host-allocator failure sweep (ABI + GPU resource / command /
  queue default, + pipeline / present with -Sweep / -Hardware, Linux --sweep); device_drain UAF on wait-event OOM
  fixed (poll fallback). Verifier PASS.
- H.2f GPU coverage: blend ops / MRT / instancing / mips / address goldens; `blend_fits`; shared bind budget rule
  (`group_view_slots` min 1, `group_sampler_slots`) → OUT_OF_MEMORY + WARNING at same count per budget; GBV on WARP
  every gate. Reviewer PASS.
- H.2 close: drain polls through query failures with backoff 1→100 ms, one ERROR per drain, PAL `sleep_ms` fallback;
  D3D12 debug / GBV / DRED flags track d3d12.dll residency (PAL `lib_resident`, checked at first open + last close
  under reg_lock; blind spot documented in rhift.h); sweep oracle checks every live-object line + in-use deletion;
  rhift.h bind budget text. Reviewer high PASS → verifier FAIL (stale flags after host FreeLibrary, lost DEBUG-only
  refusal test) → fixed → verifier PASS. Gate -Hardware 26/26 ~1000 s.
- Security review (phase end): trust-boundary inputs contain.ps1, shader fetch, compile.write, demo blob, SDK
  headers + Vulkan pin, ABI inputs all bounded + tested; pipeline cache not yet written (1.13). Rest → H.3.
