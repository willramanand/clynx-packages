# Never-abort baseline (H.2e)

Rhift never ends the host process, in every build mode (rhift.h). Safe builds turn a broken invariant into a trap
(panic hook, `$$trap`, exit 0xC000001D / SIGILL); `--safe=no -O3` turns the same site into UB. So every trap / UB
source reachable from an ABI entry needs a guard (host value: + a test), or a row here saying why it cannot fire.
Baseline at H.2e (OC8); M2 2.6 re-audits the delta over M2 code before the freeze.

## Method
- Inventory: core (src/rhift, src/core, src/pal), D3D12 + NONE, Vulkan; every index, deref, slice, division / shift,
  int -> enum cast, contract, `!!`, fn-end fallthrough, traced to its operand source (host, driver, internal).
- Gate rules (tools/check.ps1 "src/** no-stdlib rules"): no `@require` / `@ensure` / `[&in]`-style contract and no
  `!!` anywhere in src (was: src/rhift + backends only; src/core + src/pal now included, text.c3 + pal.c3 fixed). Ratchet
  regexes `enum-cast` (a cast to any enum src declares) + `unreachable`, allowlist tools/never-abort-allow.txt
  (`path | rule | trimmed line | reason`; malformed / missing reason / stale entry = red). Empty at H.2e.
- Host-allocator failure sweep (RHIFT_TEST_ALLOC_SWEEP=1): per scenario, a clean run counts allocation calls; then
  for n = 1..total fail call n alone, and fail every call from n on. Each run: injected call made; every status equal
  to the clean run until the first deviation, which is OUT_OF_MEMORY; no trap; allocs == frees after
  instance_destroy; GPU: every live-object check line of the run 0 leaked (a clean run must log one where the backend
  reports: Vulkan, D3D12 DEBUG) and no D3D12 debug-layer deleted-while-in-use message (fails the test from the log hook,
  before the crash). tests/c/abi_test.c (NONE, 11 scenarios),
  tests/c/gpu/alloc_sweep.h bodies:
  - resource: buffers, textures, many_views, many_samplers (8 creates each: same path as the full 5000 / 4100, linear
    cost), views_growth + samplers_growth (full counts: descriptor heap chains grow) swept sparsely = the first and
    the last call of each (size, alignment) allocation shape of the clean run (a chain-growing site's last call lies
    past its growth point).
  - command: render, mip_copy, buffer_decay, uint_clear.
  - queue: serials, refusals, pending, blocked_waiters (16 threads), held_destroy, two_devices, destroy_during_wait.
  - pipeline: layouts, pipelines, static_samplers.
  - present: fifo, srgb_view, waitable (swapchain on the test window: 3 frames, resize, 2 frames, destroy).
  Unreached run: the injected call is never made (D3D12 allocates its wait event only when the fence is not done yet:
  GPU timing). Tolerated (unless a status differs) only in queue + present (`g_sweep_unreached_ok`); a failure in every
  other suite. Bulk loops EXPECT each call while sweeping (first deviation = the OOM itself). Present waitable: the
  clean run's create status (OK, or UNSUPPORTED where the backend lacks WAITABLE) is what every injected run must
  match, so an OOM misread as UNSUPPORTED is a deviation.
  Gate modes: default = subset (abi_test safe + `--safe=no -O3`; gpu resource + command + queue); `check.ps1 -Sweep`
  (implied by `-Hardware`) and `check-linux.sh --sweep` = full (+ gpu pipeline + present). GPU on D3D12 WARP
  (check.ps1) and lavapipe (check-linux.sh). Floors `alloc_sweep_*` = run counts (per mode: the keys a mode runs).

## Sweep results (H.2e)
| suite | runs | failed | notes |
|---|---|---|---|
| abi_test NONE, safe + `--safe=no -O3` | 1050 | 0 | 1 absorbed run (queue_exhaustion: freed slot retried) |
| gpu_resource D3D12 WARP | 526 | 0 | 5 absorbed (buffers: failing call on a path with a fallback) |
| gpu_command D3D12 WARP | 396 | 0 | ERROR "queue_wait: wait event allocation failed" = OOM path's own line |
| gpu_queue D3D12 WARP (subset) | 152-154 | 0 | a few unreached (wait event); count varies with GPU timing: floor 145 |
| gpu_pipeline D3D12 WARP (full) | 472 | 0 | |
| gpu_present D3D12 WARP (full) | 368-372 | 0 | found the device_drain use-after-free (below); clean-run calls vary (63-65 fifo, wait event): floor 350 |
| lavapipe: resource / command / queue / pipeline / present | 418 / 432 / 216 / 516 / 322 | 0 | present waitable UNSUPPORTED there |

Gate time (WARP): sweep step ~210 s before; subset adds queue (~40 s) + resource growth bodies; full adds pipeline
(~135 s) + present (~115 s). Linux full sweep ~90 s.

Every allocation site maps a null `mem_alloc` to OUT_OF_MEMORY and unwinds (R155 scratch OOM: barrier + submit
scratch in core/command.c3 run under the command sweep). One wrong status found (Vulkan, below); one crash (present
sweep: device_drain, below).
Oracle proof: making one OOM path return INTERNAL (command.c3:206) turns the NONE sweep red.
Vulkan command sweep logs validation ERRORs (image layout) on runs where a barrier failed with OUT_OF_MEMORY and the
test, by design, submits anyway: host ignored a failed call; not a library fault (ERROR lines allowed in sweep mode).

## Fixes (H.2e)
| site | was | now | test |
|---|---|---|---|
| core/text.c3 put_uint | `@require base` (trap / UB on a bad base) | base outside 2..16 writes `?` | nostd checks.c3 (runtime bases 0,1,17); red on old: panic exit 0xC000001D, unsafe 0xC0000005 |
| pal/pal.c3 mem_alloc / mem_free | `[&in] a` (null allocator traps) | null -> INVALID_ARGUMENT / no-op | nostd checks.c3 (runtime null) |
| vulkan instance.c3 has_extension / device.c3 device_has_extension | probe OOM read as "not offered": instance / device create UNSUPPORTED, or presentation silently off | OOM flag -> OUT_OF_MEMORY | alloc sweep, red on old (lavapipe + hw): `from n=4: first deviation not OUT_OF_MEMORY: -> 6` |
| vulkan/instance.c3 snapshot | deviceType re-read per rank pass; add_adapter unbounded | rank read once; add_adapter stops at MAX_ADAPTERS | driver value: no fake ICD (justified) |
| vulkan/instance.c3 has_layer / has_extension | `cstr` unbounded on driver names | `cstr_bounded(.., VK_MAX_EXTENSION_NAME_SIZE)` | driver value |
| vulkan/device.c3 device_has_extension | loop trusts 2nd count | `i < cap` (allocated count) | driver value |
| vulkan/memory.c3 memory_alloc | `memoryHeaps[heapIndex]` unchecked | heap past list -> ERROR + UNSUPPORTED | driver value |
| vulkan/swapchain.c3 formats / present modes (lane 2 file, 2 lines) | loops trust driver count | bounded by allocation / `modes.len` | driver value |
| d3d12/device.c3 drain | message header + description trusted | len >= header, text inside the written bytes, else empty | runtime value |
| d3d12/pipeline.c3 log_error_blob | `p[len]` read before null check | null pointer -> n = 0 | runtime value |
| pal/win32/os.c3 time_now_ns | `/ f` on QueryPerformanceFrequency | 0 -> 10 MHz | OS value |
| rhift/bind.c3 flush dirty groups | lookup result ignored before deref | skip on non-OK (defensive) | invariant: bind-time checked |
| rhift/bind.c3 `dyn_items[32]` | coupled to root budget silently | `$assert MAX_ROOT_DWORDS / 2 <= MAX_DYNAMIC_OFFSETS` | compile time |
| d3d12/instance.c3 adapter loop | index unbounded (spin if NOT_FOUND never comes) | index < 64 | runtime value |
| rhift/queue.c3 device_drain | wait status ignored but TIMEOUT: D3D12 wait-event OOM -> destroy / resize freed objects in flight (use-after-free) | non-OK / TIMEOUT / LOST -> drain_poll (completed serial, 1 ms OS-event naps, no host alloc, same bound) | present sweep WARP, red on old: exit 0xC0000409 / 0xC0000005 at `fifo at n=40/63` after "deleted prior to executing the command list" |
| rhift/queue.c3 drain_poll (H.2 close) | completed-serial query failing with neither OK nor LOST (Vulkan vkGetSemaphoreCounterValue OOM -> INTERNAL) returned at once: device_drain freed objects in flight, no ERROR line | ends early only on OK / LOST, else polls to the deadline -> TIMEOUT ERROR "releasing anyway"; bound = Instance.destroy_wait_ns | unit device_drain_polls_through_query_failures (NONE fail points NoneQueue.fail_waits / fail_queries): red on old: 2 failed queries left unpolled |
| tests/c/gpu alloc sweep oracle (H.2 close) | only the last live-object line compared (`g_log.live` overwritten: held_destroy / two_devices could hide a leak); deleted-while-in-use seen only as a crash | every live line must say 0 leaked, a clean run must log one (Vulkan, D3D12 DEBUG); debug-layer "was deleted prior to executing the command list" / "referenced by GPU operations in-flight" fails at once from the log hook | red on old device_drain (fallback removed): present sweep prints `FAIL debug layer: object deleted while in use`, then 0xC0000005 |
| d3d12/instance.c3 + registry.c3 debug tools (H.2 close, found by the clean-run rule) | g_debug_on / gbv / dred stayed set after the last instance closed d3d12.dll (DLL unload drops the layer): next DEBUG instance opened a non-debug device (no InfoQueue, no live-object check: queue sweep oracle blind) | registry counts d3d12.dll holders; flags reset with the last one | gpu device test_debug_after_last_instance, red on old lib (16 failed); queue sweep clean runs red on old ("logged no live-object check line") |

## Justified (no guard needed)
| site / class | why it cannot fire |
|---|---|
| host indices / counts into fixed arrays (bindings, sets, colors, streams, barriers, lists, views) | core validates first (cites = the check, not the use): pipeline.c3:193/210/423/453 (:210 guards the :233 copy), command.c3:344/825 (:344 guards the :369 loop), bind.c3:232/249/366 (:249 guards :316), queue.c3:81 (guards :114 and submit_lists; command.c3:948 writes count-sized heap scratch), swapchain.c3:125, instance.c3:256, device.c3:23 (audit rows, both backends) |
| float -> int on clear values | core resource.c3:309-327 clear_uint / clear_int (NaN + saturation) |
| division by texel size / stride | texel_bytes never 0 (default 4); stride checked != 0 (d3d12 bindgroup.c3:213, core pipeline.c3:128) |
| enum casts / `unreachable` | none in src (gate ratchet); generated bindings use int aliases; every switch over a host / driver value has `default` |
| integer overflow | C3 wraps (no trap); every narrowing cast explicit; sums bounded by core limits (byte_size <= 2^40) |
| d3d12 `dyn_va[32]` / core `dyn_items[32]` | root DWORD budget (pipeline.c3:256; cost from layout_root_dwords :152) bounds dyn buffers to 32; now `$assert`ed (bind.c3) |
| misaligned instance pointer | C3 emits no alignment trap; x86-64 loads tolerate it; magic mismatch -> INVALID_ARG (abi_test, H.2e) |
| unreadable garbage pointers | rhift.h:16 lifetime contract (host owns validity) |
| vulkan swapchain image count (2nd call) | core swapchain.c3:173/345 refuse 0 or > MAX (INTERNAL); acquire blocked while broken |
| COM success with null out-param (d3d12 factory, debug, root blob, swapchain buffer, allocator / list) | runtime contract (S_OK => valid pointer); Microsoft runtime, not a third-party driver; H.3 fuzz / review |
| vulkan null fn pointers | every vkg / vki / vkd entry checked at load (device.c3:332-378, instance.c3:94/100/231-252) |
| pal / core own state (handle tables, rings, own counters) | internal invariants, no host operand |

## Open (H.3)
- Driver-value guards have no red test (needs a fake ICD / DXGI shim): H.3 fuzz.
- Sweep: gpu device / golden suites not swept (device create + golden draws covered by the other bodies); growth
  bodies sparse (first + last call per allocation shape), not every call. The device_drain guard (present sweep)
  runs only under -Sweep / -Hardware and SKIPs without a desktop / display; both drain fallbacks (wait failure,
  query failure) also run GPU-less every gate (unit test device_drain_polls_through_query_failures).
- M2 2.6: delta audit + sweep over M2 code before the freeze (OC8).
