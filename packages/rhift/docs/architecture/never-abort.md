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
  instance_destroy; GPU: live-object check 0 leaked. tests/c/abi_test.c (NONE, 11 scenarios),
  tests/c/gpu/alloc_sweep.h (resource: buffers + textures; command: render, mip_copy, buffer_decay, uint_clear).
  Gate: abi_test on the safe lib and a `--safe=no -O3` lib, GPU on D3D12 WARP (check.ps1) and lavapipe
  (check-linux.sh). Floors `alloc_sweep_*` = run counts.

## Sweep results (H.2e)
| suite | runs | failed | notes |
|---|---|---|---|
| abi_test NONE, safe + `--safe=no -O3` | 1050 | 0 | 1 absorbed run (queue_exhaustion: freed slot retried) |
| gpu_resource D3D12 WARP | 336 | 0 | 5 absorbed (buffers: failing call on a path with a fallback) |
| gpu_command D3D12 WARP | 396 | 0 | ERROR "queue_wait: wait event allocation failed" = OOM path's own line |
| gpu_resource / gpu_command Vulkan (hw, lavapipe) | see floors | 0 | |

No crash or leak found: every allocation site maps a null `mem_alloc` to OUT_OF_MEMORY and unwinds (R155 scratch
OOM: barrier + submit scratch in core/command.c3 run under the command sweep). One wrong status found (Vulkan, below).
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

## Justified (no guard needed)
| site / class | why it cannot fire |
|---|---|
| host indices / counts into fixed arrays (bindings, sets, colors, streams, barriers, lists, views) | core validates first: pipeline.c3:193/210/233/423/453, command.c3:344/369/825/948, bind.c3:249/316, queue.c3:81/114, instance.c3:256, device.c3:23 (audit rows, both backends) |
| float -> int on clear values | core resource.c3:311-325 (NaN + saturation) |
| division by texel size / stride | texel_bytes never 0 (default 4); stride checked != 0 (d3d12 bindgroup.c3:213, core pipeline.c3:128) |
| enum casts / `unreachable` | none in src (gate ratchet); generated bindings use int aliases; every switch over a host / driver value has `default` |
| integer overflow | C3 wraps (no trap); every narrowing cast explicit; sums bounded by core limits (byte_size <= 2^40) |
| d3d12 `dyn_va[32]` / core `dyn_items[32]` | root DWORD budget (pipeline.c3:168/256) bounds dyn buffers to 32; now `$assert`ed (bind.c3) |
| misaligned instance pointer | C3 emits no alignment trap; x86-64 loads tolerate it; magic mismatch -> INVALID_ARG (abi_test, H.2e) |
| unreadable garbage pointers | rhift.h:16 lifetime contract (host owns validity) |
| vulkan swapchain image count (2nd call) | core swapchain.c3:156/328 refuse > MAX; acquire blocked while broken |
| COM success with null out-param (d3d12 factory, debug, root blob, swapchain buffer, allocator / list) | runtime contract (S_OK => valid pointer); Microsoft runtime, not a third-party driver; H.3 fuzz / review |
| vulkan null fn pointers | every vki / vkd entry checked at load (device.c3:327-370, instance.c3:98/229-252) |
| pal / core own state (handle tables, rings, own counters) | internal invariants, no host operand |

## Open (H.3)
- Driver-value guards have no red test (needs a fake ICD / DXGI shim): H.3 fuzz.
- Sweep excludes gpu_resource many_views / many_samplers (quadratic) and pipeline / queue / present suites.
- M2 2.6: delta audit + sweep over M2 code before the freeze (OC8).
