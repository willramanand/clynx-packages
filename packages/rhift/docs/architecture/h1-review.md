# H.1 review findings (master @ ef70cb6)

Four read-only slices: A core + PAL + header, B D3D12, C Vulkan, D shader tool + generators + gates.
Status per finding: open / fixed (commit) / doc (contract text instead of code) / defer (reason).

## Slice A — core, PAL, header

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| A1 | HIGH | src/rhift/pipeline.c3:320-339; abi.c3:653,674 | `*(uint*)` on host blob / desc ptr; unchecked chunk `off % 4` → misaligned read → safe-mode trap → abort (repro: abi_test g_dxbc[8]=37). gen_c.py emits `uint8_t[]` (no alignment) | `load_u32_le` byte loads everywhere host bytes read; tests: odd chunk offset, 1-aligned blob copy, misaligned desc | fixed (d803c39) |
| A2 | HIGH | queue.c3:76-158; device.c3:65-78 | unlocked device_wait_idle / queue_submit(empty) / serial_completed / queue_wait / device_caps race device_destroy → null deref (NONE) / freed native queue | per-device busy count taken under lock, destroy waits (bounded); recheck gen after unlock; test concurrent destroy | fixed (5e34154) |
| A3 | MED | swapchain.c3:194,231,249 | acquire without submit → stuck (present needs SUBMITTED, resize needs IDLE) | resize allowed from ACQUIRED (drops acquire) + header rule | fixed (3a6f161) |
| A4 | MED | bind.c3:268-279 | TEXTURE entry: view format texel class not checked vs binding texel → int format sampled as float | INVALID_ARG on mismatch + test | fixed (ed18afd) |
| A5 | LOW | command.c3:162,238 | OS thread-id reuse defeats WRONG_THREAD | PAL TLS token per thread | fixed (d59deaf; see H.1 A5 notes) |
| A6 | LOW | swapchain.c3:205 | INTERNAL after backend acquire leaves state IDLE (Vulkan held image/semaphore) | keep ACQUIRED on that path | fixed (3a6f161; untested) |
| A7 | LOW | command.c3:920-929; rhift.h:420-430 | submit failure → lists DEAD, undocumented; DEAD entries fill pool | header text + recycle DEAD in list_begin | fixed (40d25a2) |
| A8 | LOW | rhift.h:574-576; bind.c3 | uniform range 0 = to end → INVALID_ARG when > 65536 | header: 0 = min(to end, 65536) clamp | fixed (9ce52b1) |

## Slice D — shader tool, generators, gates, harness

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| D1 | HIGH | tools/check.ps1 | merge gate never runs check-shaders.ps1 (unit tests + `--check` GPU shaders); GPU tests fopen blobs w/o sha256 check → stale/hand-edited blobs pass | gate step calling check-shaders (tools required); GPU harness verifies blob sha256 vs gpu_shaders.h | fixed (746b4bd, 3a16d64) |
| D2 | MED | check-shaders.ps1:17-22; test_compile.py:255; test_hostcode.py | unfetched tools → SKIP + exit 0; real-compile tests self-skip; no run/skip floor | red by default (`-AllowUnfetched` opt-in); parse unittest summary, floor run ≥ 144, skip ≤ 1 | fixed (03fd0e8) |
| D3 | MED | check.ps1:472 | C3 unit-test floor 1 (13 real) | floor 13 | fixed (b352b42) |
| D4 | LOW | fixups.py:99-107 | check_draw_ids = builtin presence, not data flow; mixed raw + base read passes | trace OpLoad of VertexIndex/InstanceIndex → must feed OpISub with base; red test | fixed (221f61b) |
| D5 | LOW | check-linux.sh:96,121,169 | Linux floors stale (layout 160/10/40 vs 975/46/244, nostd 53 vs 55, unit 8 vs 13) | shared floors file both gates | fixed (b352b42) |
| D6 | LOW | compile.py:205 | manifest read twice (parse vs lock hash) | read once, parse + hash same bytes | fixed (c099eb7) |
| D7 | LOW | compile.py:113 | depfile relative paths resolved vs Python cwd, slangc runs in temp cwd | reject non-absolute or resolve vs slangc cwd | fixed (ab33f6a) |
| D8 | LOW | gen_c.py:31 | `_str` escapes only `\` `"`; newline/non-ASCII names → broken C / traceback | validate reflection names vs IDENT → ShaderError | fixed (f5af11f) |
| D9 | LOW | manifest.py:183 | lock path may equal manifest file → overwritten | reject | fixed (c099eb7) |
| D10 | LOW | fetch.py:40,177 | per-socket timeout only, no total deadline | wall-clock cap | fixed (a3d7402) |
| D11 | LOW | bindings/abi.py:70 | unparsed struct forms silently unpinned | assert count `struct Rhift\w+ {` == parsed | fixed (690d01e) |
| DK1 | — | shader tools | TOCTOU verify→exec in .local (needs local write) | optional: copy hashed bins to run temp, exec there | defer (H.3) |
| DK2 | — | tools/c3c.ps1 | `$env:C3C` override skips sha256 (documented, gate prints) | accepted | doc |

## Slice C — Vulkan backend

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| C1 | HIGH | vulkan/command.c3:165 | clear writes `.float32` for every format; R32_UINT clear 1.0 → 0x3F800000 (D3D12 stores 1) | pass view format; UINT/SINT fill per D3D rule (trunc, clamp, NaN→0); GPU test R32_UINT 1/7/2^31 both backends | fixed (915ee34, 18b1f61) |
| C2 | HIGH | vulkan/resource.c3:70-88; memory.c3:56-61 | sizes unbounded vs maxBufferSize / maxMemoryAllocationSize / heap size → VU violation | read limits at open, refuse OUT_OF_MEMORY pre-driver; test 2^40 | fixed (c7da1cd) |
| C3 | HIGH | vulkan/swapchain.c3:89-91 | WINDOW_VK_SURFACE always foreign-instance (no VkInstance export) → commonparent violation | UNSUPPORTED until adopt/export; header text | fixed (63c9aa4) |
| C4 | HIGH | vulkan/memory.c3:47-69; vk.c3:27-42 | no maxMemoryAllocationCount count; TOO_MANY_OBJECTS → INTERNAL | live alloc counter, refuse OOM at limit; map TOO_MANY_OBJECTS/FRAGMENTATION → OOM | fixed (c7da1cd, c282315) |
| C5 | MED | vulkan/bindgroup.c3:32-45 | static samplers consume SAMPLER pool descriptors → ~256 groups cap | pool sampler entry = samplers + static count | fixed (dec27ab) |
| C6 | MED | vulkan/device.c3:116-170 | T0 floor misses maxUniformBufferRange ≥ 65536 (or clamp), maxFramebufferWidth/Height ≥ 16384 | add to T0Facts + vk_floor_test | fixed (f123bd7) |
| C7 | MED | vulkan/swapchain.c3:409-417,464-466 + core | instance mutex held across blocking acquire / present (INFINITE allowed) → recorders stall | core drops mutex around backend wait (pin swapchain state); one shared deadline | fixed (B lane): core unlock + Vulkan shared deadline |
| C8 | MED | vulkan/swapchain.c3:338-344 | destroy with acquired unsubmitted image → semaphore destroyed w/ pending signal | consume via empty waiting submit, wait, free (ties A3) | closed: 3a6f161 (A3 drop consumes the semaphore before destroy) |
| C9 | MED | vulkan/vk.c3:27-42 | SURFACE_LOST / NATIVE_WINDOW_IN_USE / TOO_MANY_OBJECTS / FRAGMENTATION / OUT_OF_POOL_MEMORY → INTERNAL | map to OUT_OF_DATE (doc) / INVALID_ARG / OOM | fixed (c282315, 34c01a7) |
| C10 | MED | vulkan/instance.c3:145-151,237 | layer setting names unchecked; INFO says on regardless | seeded syncval hazard test must yield 1 error | fixed (84bcc2e) |
| C11 | LOW | vulkan/swapchain.c3:427,474 | binary semaphores left signaled on error paths | consume via empty submit or recreate | fixed (f673ba5, b561b15) |
| C12 | LOW | vulkan/barrier.c3:106; core command.c3:725 | PRESENT layout on non-swapchain / headless texture | core refuses PRESENT on non-swapchain textures | fixed (327e64f) |
| C13 | LOW | vulkan/queue.c3:144-147 | live_children++ unlocked on TEST_HOLD path | atomic or create hold at queue_open | fixed (f673ba5) |
| C14 | LOW | vulkan/device.c3:80-84 | Vulkan11/12/13Features chained on <1.3 devices | chain per api version | fixed (972fa8d) |
| C15 | LOW | vulkan/instance.c3:220-242; swapchain.c3:220 | several instance fn ptrs not null-checked | add to checks | fixed (972fa8d) |
| C16 | LOW | vulkan/queue.c3:84; swapchain.c3:334; device.c3:360 | vkQueueWaitIdle/DeviceWaitIdle unbounded after core gave up | timeline wait w/ deadline + log | fixed (f673ba5, b561b15, 8693c80) |
| C17 | LOW | vulkan/device.c3:362-376 | leak count = instance-wide validation delta | filter by object handle / message id | fixed (893b6f0, b561b15) |
| C18 | LOW | vulkan/pipeline.c3:140 | maxPerStageResources sum omits colour attachments | include | fixed (4c77c2b) |
| C19 | LOW | vulkan sampler paths | maxSamplerAllocationCount not tracked | count in sampler_create + build_layout | fixed (dec27ab) |

## Slice B — D3D12 backend

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| B1 | HIGH | d3d12/instance.c3:144-156 | DEBUG / GPU_VALIDATION instance enables debug layer while another instance's device alive → that device removed (LOST, no cause) | process-wide live D3D12 device count; >0 → DEBUG/GPU_VALIDATION UNSUPPORTED + WARNING (or per-device ID3D12DeviceFactory); header text; test DEBUG instance while other device alive | fixed |
| B2 | MED | d3d12/barrier.c3:73-99 | legacy buffer barriers: buffers decay to COMMON after ExecuteCommandLists; host `before` mismatches → debug-layer ERROR across submits | legacy: first touch per buffer per list uses COMMON as StateBefore; test two submits under legacy + DEBUG | not reproduced: guard test only |
| B3 | MED | d3d12/pipeline.c3:149-153,186-192 | RS 1.1 flags 0 = DATA_STATIC_WHILE_SET_AT_EXECUTE; groups not re-set after copy into UB mid-list → stale uniforms | DATA_VOLATILE (or redirty groups after buffer barrier/copy); pixel test same-pipeline UB update between draws | fixed |
| B4 | MED | d3d12/swapchain.c3:270-281; core swapchain.c3:188-201 | latency wait under instance mutex stalls all threads; after device removed latency never releases → INFINITE wait hang, destroy blocked | check removal before wait, wait in ≤100 ms slices re-checking, wait outside instance lock (ties C7) | fixed |
| B5 | LOW | d3d12/queue.c3:225-260 vs swapchain.c3:298-304 | event pool shares q.lock with present (held across vsync) → queue_wait timeout overrun | separate small lock for event pool | fixed |
| B6 | LOW | d3d12/device.c3:172-179 | shared ID3D12Device: each instance's InfoQueue callback gets all messages; live-object report cross-talk | process-wide device registry (B1) / filter by report_thread | fixed |
| B7 | LOW | d3d12/device.c3:82-90 | GPU_CRASH_INFO "on" logged though shared pre-existing device lacks DRED | prove via DRED settings1 / registry | fixed |
| B8 | LOW | d3d12/instance.c3:85 | EnumWarpAdapter failure refuses whole instance | WARNING + continue without WARP | fixed |
| B9 | HIGH | d3d12/resource.c3 buffer_create | 2^40 buffer reached CreateCommittedResource: WARP debug errors, RTX 5090 device removed (lane C report) | static bounds before the driver: VA range, CPU-visible limit, adapter memory → OUT_OF_MEMORY + WARNING | fixed |
| B10 | MED | core clear colours → d3d12 ClearRenderTargetView | R32_UINT clear out of range: NVIDIA wraps, WARP clamps | core canonicalizes R32_UINT clears (NaN/≤0 → 0, trunc, saturate 4294967040) | fixed |
### H.1 fix D notes (branch `h/h1-fix-d`)
- D1: `tests/c/gpu/gpu_blob.h` = shared `load_blob` + SHA-256; every GPU test verifies each blob vs `gpu_shaders.h`
  sha256 (mismatch = load fail). `tests/c/blob_check.c` (104 checks: FIPS vectors, every row both containers, tamper
  cases) on cl + gcc. check.ps1 step runs `check-shaders.ps1` (tools required).
- D2: unfetched / partial tools red; `-AllowUnfetched` = loud SKIP, run floor `shader_tests_run_unfetched` (124), no
  skip ceiling — never the gate. Floor 153 run (measured, brief said ~144), ≤ 1 skip (opt-in net fetch).
- D3 + D5: `tools/floors.json` shared by check.ps1 (`Floor`) + check-linux.sh (`floor` / `at_least`: capture number,
  compare; no regex-encoded floors). Missing key / platform, ≤ 0, non-int = red. Split only nostd (55 / 53) +
  Linux-only posix_event_test; layout_vulkan raised to measured 4013/122/318/260 (cl = gcc). D3D12 / DComp floors
  stay inline (Windows only). GPU per-test floors stay inline in each gate's test table (adapter-specific: WARP /
  hw / lavapipe; Linux list current vs measured, not stale) — candidate for floors.json in a later pass.
- D4: data flow per function: each VertexIndex / InstanceIndex load only as operand 1 of `OpISub` with a load of the
  matching base builtin; id var only as an `OpLoad` pointer.
- Calls taken: D7 rejects relative depfile inputs (no resolve guess); D9 compares case-folded abspath; D10 deadline
  1800 s wall clock + `read1` blocks; D11 counts `struct` + `union` bodies vs parsed (mismatch red); D8 rejects
  non-IDENT semantics + non-printable-ASCII literals.
- DK1 deferred (H.3); DK2 doc only. Red-proofs per commit body.
### H.1 fix C notes (branch `h/h1-fix-c`)
- Red-proofs per commit body. GPU red on old code: C1 (6 fails), C2/C4 (heap-size VUIDs), C3 (invalid surface VUID +
  0xC0000005), C9 (unit), C10 (mutated setting name → 0 errors), C12 (abi_test 2 fails), C19 (VUID-04110).
  Unit-only (`tests/unit/vk_backend_test.c3`, 5090 / lavapipe cannot go red): C5, C14, C15, C17, C18, C2/C4 count edge,
  C1 out-of-range. Untested (no deterministic trigger on real adapters): C11 (driver rejecting present w/ OOM), C13
  (counter race), C16 (GPU never completing after core's drain: core flushes TEST_HOLD before resize / destroy, so
  the hold cannot stage it) — queue / present / device / command stay green. C17 leak leg proven by mutant (skip
  vkDestroySampler → "10 leaked", gpu_resource red).
- Calls taken: C1 integer clear = D3D rule (trunc, clamp to [0, 2^32-1], NaN → 0), GPU test in-range only; C2 refuse
  = quiet OUT_OF_MEMORY (no ERROR line; hosts probe sizes), GPU test Vulkan only; C3 UNSUPPORTED + INFO until instance
  export / adopt lands; C5 pool SAMPLER = sampler_capacity + descriptor_capacity (one static per set worst case);
  C6 floor (T0 refuses), not a clamp; C12 INVALID_ARG on every backend (core); C16 bounds 1 s at queue close (after
  core's 10 s drain), 10 s at swapchain destroy / resize; stall → device `wedged`: ERROR, no wait-idle, semaphores /
  swapchain / VkDevice / VkInstance + loader leaked (never destroyed in use); a stall at resize = TIMEOUT (retry);
  C11 consume only on present OUT_OF_HOST/DEVICE_MEMORY (other errors still run the wait per spec); C17 leak errors =
  validation errors raised on the thread inside vkDestroyDevice (object-list match fails: layer names its own
  VkDevice; device destroy serialized by the instance mutex).
- D3D12 findings seen, not fixed (slice B / later): 2^40 buffer on WARP logs debug-layer ERRORs, NVIDIA removes the
  device (no size refusal pre-driver); NVIDIA wraps a 5e9 uint clear where WARP clamps (D3D rule says clamp). D3D12
  command test now logs 7 "no clear value" WARNs from the C1 cases (expected, not errors).
- Floors raised to measured (after merging lane A): abi_test 1604, c3_unit_tests 24; inline GPU: D3D12 resource 180 /
  command 208, Vulkan resource 187 / pipeline 140 / command 208 / present 1805.
- Merge with lane A: Vulkan acquire `i >= count` path = A6's `swapchain_drop` (replaces C11's acquire leg); C11 present
  OOM consume uses A3's `queue_consume` (wait-only submit + serial).
  C8 (destroy with acquired, unsubmitted image) looks covered by A3's drop at destroy / teardown: confirm + close in the
  C7/C8/B4 step.
- Verifier round: wedged instance close destroys the messenger + frees the backend instance before leaking VkInstance
  (was a UAF via the dangling core log; 8693c80, untestable: needs a wedge); rhift.h swapchain_resize lists results:
  OUT_OF_DATE again at the window's size = surface lost → destroy + recreate, TIMEOUT (C16) (34c01a7); C1 clear keys
  on core `format_texel` (every format has a kind, unit-checked; SINT ready) (18b1f61). c3_unit_tests 25.

## H.1 fix A — implementation notes (branch h/h1-fix-a)

- A1: `core::bytes::load_u32_le` for every scalar read of host bytes (desc / sized-out `size`, DXBC container fields); host structs / arrays copied with `pal::mem_copy` before field access (layout push + sets, graphics streams /
  attrs, colors / viewport / scissor / vertex buffers, submit list + swapchain handle arrays). A blob not 4-aligned is
  heap-copied aligned before the backend sees it (backends / drivers read it as words). Header rule "Alignment".
- A2: device slot `thread` field = in-call count + `DEVICE_DYING` bit (mutex only). queue_wait / device_wait_idle /
  empty queue_submit enter at lookup, leave after the backend call; device_caps / queue_serial_completed hold the
  mutex (cheap reads). device_destroy with calls in flight: mark dying (device_slot + queue_slot -> STALE_HANDLE),
  flush held work, wait unlocked (1 ms naps on a local pal::Event) <= 10 s; timeout -> clear dying, ERROR line,
  TIMEOUT, device kept (call: retryable beats freeing under a live call). Count makes the generation recheck moot.
  Test: unit `device_destroy_races_unlocked_calls` (4 threads x 5 calls vs 300 destroy / create): old code segfault 3/3.
- A3: resize from ACQUIRED OK (SUBMITTED still INVALID_ARG: present first); destroy / teardown drop an acquired image
  too. New `backend_swapchain_drop`: Vulkan wait-only submit consumes the acquire semaphore + signals the next serial
  (ring serial guards reuse); D3D12 credits the frame-latency slot to the next waiting acquire; NONE no-op. Host-side
  WAITABLE wait: host skips one wait (header). Tests: abi_test (old refusals moved to SUBMITTED), gpu/present.c
  3 x acquire -> resize -> frames + acquire -> destroy, FIFO + D3D12 WAITABLE latency 1, clean under debug layer /
  validation.
- A4: TEXTURE entry refuses an R32_UINT view (the only integer T0 format; binding texel is FLOAT / HALF by rule).
- A5: not fixed. Compiler `tlocal` works on Windows but on Linux pulls `__tls_get_addr` (NEEDED ld-linux, gate
  allowlist red); OS TLS (TlsAlloc / pthread_key_*) needs generated externs in tools/bindings (lane D). Spike patch
  kept out of tree; its test (thread-id reuse after join) showed the bug red on Linux 8/8. Fixed later: see "H.1 A5"
  below.
- A6: core `index >= count` and Vulkan `i >= s.count` INTERNAL paths drop the image first (state IDLE consistent).
  Untested: needs a driver handing out an out-of-range index.
- A7: failed submit stores the queue's next serial on its DEAD entries; command_list_begin (last resort after idle /
  completed / fresh) rebuilds a DEAD entry whose serial completed (native list destroyed + re-created). Header: lists
  consumed even when the submit fails. Test: unit `dead_list_entry_recycles` (failure forged on the entry: NONE never
  fails a submit).
- A8: UNIFORM range 0 = min(size - offset, 65536); explicit ranges keep the cap. Storage unchanged (no silent
  truncation).
- Floors: abi_test 1584 -> 1603 (Windows + Linux); gpu pipeline 132 -> 135 (D3D12, Vulkan, lavapipe); gpu present
  D3D12 2052 -> 2546, Vulkan hw 1090 -> 1803, lavapipe 1400 -> 1792.

## H.1 fix B — implementation notes (branch h/h1-fix-b)

- B1 / B6 / B7: `d3d12/registry.c3` = process-wide table of live ID3D12Devices (holders + DRED-at-create), static
  zeroed SRWLOCK. Every D3D12CreateDevice (device_open + adapter probe) creates + registers under it; device_close
  reports, releases, drops under it. Lock order instance → registry; the InfoQueue callback takes none.
  enable_debug_tools: a tool Rhift already switched on is reused; DEBUG / GPU_VALIDATION not yet on + any live device
  → UNSUPPORTED + WARNING. DRED never gated (no removal); device_open refuses GPU_CRASH_INFO on a device registered
  before DRED (B7). B6: live-object report only by the last holder (INFO "live-objects report deferred" otherwise);
  a DEBUG message still reaches every DEBUG sharer's log (header). Devices the host made itself are invisible.
  Tests device.c (3 cases) red on old code WARP + 5090 (9 failed each: DEBUG OK then queue_wait LOST, false leaks,
  crash info accepted).
- B2: guard test only (debug layer + GBV accept implicit promotion from decayed COMMON). B3: DATA_VOLATILE root CBVs +
  non-sampler ranges. B5: own event-pool lock. B8: WARP enumeration failure = WARNING.
- B4 / C7: core acquire / present pin the swapchain (SC_ACQUIRING / SC_PRESENTING; destroy / resize / second
  acquire → INVALID_ARG) + device in-call count, backend call unlocked. D3D12 latency wait in 100 ms slices with
  GetDeviceRemovedReason → LOST. Present keeps the backend queue lock (Present outside it not taken: DXGI vs
  concurrent ExecuteCommandLists ordering unverified). Vulkan acquire: one deadline over queue wait + acquire.
  Test present.c (D3D12): TEST_HOLD frame + WAITABLE latency 1, other thread's release submit → acquire OK ~310 ms;
  old code TIMEOUT 3.0 s (WARP + 5090). Untested: removed-device LOST (RemoveDevice trips the error-count harness),
  Vulkan deadline.
- B9: d3d12 buffer_create refuses before the driver (VA bits ≥ 40, CPU-visible < 0xFFFF0000, dedicated + shared
  memory). B10: core `clear_canon` (attachment clear by view format, texture clear_color by texture format).
- After the lane C merge: one integer clear rule, `rhift::clear_uint` / `clear_int` (saturate at the largest float
  below 2^32 / 2^31), used by clear_canon and the Vulkan clear value (lane C's own copy saturated at 2^32 - 1; equal
  end-to-end only because the core ran first). B9 + C2 buffer cases and golden test_uint_clear_range run on both
  backends. Lane C's test_uint_clear: one target per case with its clear value → the 7 D3D12 "no clear value"
  WARNINGs gone (test asserts 0 new warnings).
- Flaky unit `device_destroy_races_unlocked_calls` (Linux, bad != 0): none::queue_submit stored `submitted` before
  `completed`; device_wait_idle reads `submitted` unlocked and none::queue_wait never waits → TIMEOUT in the gap.
  Fix: completed first. Proof: temp spin between the stores → fails every run old order, passes new.
- Floors re-measured after the lane C merge (inline; floors.json shared keys measured equal, unchanged): D3D12
  (WARP = 5090) device 163, queue 570, resource 191, pipeline 140, command 279, golden 281, present 2571; Vulkan
  hw device 115, queue 571, resource 192, pipeline 140, command 279, golden 280, present 1805; GBV command ≥ 279;
  lavapipe device 114, resource 192, pipeline 140, command 279, golden 280, present 1794.

## H.1 A5 — implementation notes (branch h/h1-a5-tls)

- `pal::thread_token()`: nonzero process-unique 64-bit token per thread = counter (`atomic_fetch_add`) taken on the
  thread's first call, kept in an OS TLS slot. Never reissued -> exited thread's token never matches a later thread.
  Pools store it (`Slot.thread`); `command_list_begin` + `Instance.recording` compare it. `pal::thread_id()` stays
  for backend diagnostics (D3D12 report thread, Vulkan closing thread; lane B scope).
- OS TLS, not compiler `tlocal` (Linux `__tls_get_addr` -> ld-linux NEEDED, gate red). Externs generated:
  win32.py `TlsAlloc / TlsFree / TlsGetValue / TlsSetValue` (cl vs SDK), posix.py `pthread_key_create / _delete /
  getspecific / setspecific` + types `pthread_key_t`, `pthread_key_t *`, `void (*)(void *)` (gcc vs glibc 2.39;
  libc.so.6 since 2.34, NEEDED unchanged). OS layer thin (`os::tls_slot_alloc / free / get / set`); once-init +
  counter in pal.c3.
- Slot init lock-free: load slot+1; none -> allocate, CAS 0 -> slot+1; CAS loser frees its slot, uses the winner's.
  Never freed after (decision): tokens must stay valid while any pool lives; freeing at last instance destroy races
  a concurrent first call. Cost = one OS TLS slot per loaded Rhift (leaks on DLL unload).
- Failure (slots exhausted / set fails) -> token 0: `command_pool_create` returns OUT_OF_MEMORY (before the lock);
  stored tokens never 0, so a thread whose lookup fails gets WRONG_THREAD, never a 0 == 0 match.
- Test: abi_test `test_thread_reuse` (8 rounds: thread A creates pool + begins list, exits; thread B begin + end ->
  WRONG_THREAD; main end -> WRONG_THREAD). Old OS-id check: Linux red 8/8 (16 fails: begin + end each round);
  Windows green on old code (id not reused promptly; test still guards). nostd: token stable + nonzero.
- Floors: abi_test 1604 -> 1670 (Windows + Linux); nostd 55 / 53 -> 56 / 54.
