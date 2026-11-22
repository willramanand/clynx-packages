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
| vulkan/instance.c3 snapshot | deviceType re-read per rank pass; add_adapter unbounded | rank read once; add_adapter stops at MAX_ADAPTERS | unit h3j_rank_read_once / h3j_adapter_bound (H.3j E02 / E03) |
| vulkan/instance.c3 has_layer / has_extension | `cstr` unbounded on driver names | `cstr_bounded(.., VK_MAX_EXTENSION_NAME_SIZE)` | H.3j E07 / E09 |
| vulkan/device.c3 device_has_extension | loop trusts 2nd count | `i < cap` (allocated count) | H.3j E11 |
| vulkan/memory.c3 memory_alloc | `memoryHeaps[heapIndex]` unchecked | heap past list -> ERROR + UNSUPPORTED (H.3j: INTERNAL, "(driver contract)") | H.3j E17 |
| vulkan/swapchain.c3 formats / present modes (lane 2 file, 2 lines) | loops trust driver count | bounded by allocation / `modes.len` | H.3j E19 / E20 |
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
| vulkan swapchain image count (2nd call) | now guarded in the backend too (H.3j G23); core swapchain.c3:173/345 still refuse 0 or > MAX (INTERNAL) |
| COM success with null out-param (d3d12 factory, debug, root blob, swapchain buffer, allocator / list) | runtime contract (S_OK => valid pointer); Microsoft runtime, not a third-party driver; H.3 fuzz / review |
| vulkan null fn pointers | every vkg / vki / vkd entry checked at load (device.c3:333-379, instance.c3:94/108/240-261) |
| pal / core own state (handle tables, rings, own counters) | internal invariants, no host operand |

## Driver values (H.3j, Vulkan)
Every value the Vulkan driver hands back that the backend reads. Paths under `src/backend/vulkan/`; cites = the guard.
Tests in `tests/unit/vk_driver_values_test.c3` (fake vki / vkd tables, no ICD) unless named otherwise; per-guard
red-on-removal table: h3-plan.md "### H.3j". Class: C count, I index, S string / NUL, Z size / alignment, N null
handle on VK_SUCCESS, X out-of-range enum. Null-on-success sites (N) go through `made()` (vk.c3:60):
VK_SUCCESS + null -> NULL_HANDLE_ON_SUCCESS -> one ERROR "returned VK_SUCCESS with a null handle (driver contract)"
-> INTERNAL, nothing created, partial objects released.

| id | site | cls | driver lie -> failure if unguarded | guard | test |
|---|---|---|---|---|---|
| E01 | instance.c3:342 vkEnumeratePhysicalDevices | C | count > 16 -> found[] / ranks[] read past the array | clamp to MAX_ADAPTERS | h3j_physical_device_list |
| G29 | instance.c3:233 vkCreateInstance | N | null VkInstance -> instance commands resolved against null | made() -> INTERNAL (was UNSUPPORTED via core_commands_ok) | h3j_null_instance |
| G01 | instance.c3:351 physical device list | N | null VkPhysicalDevice (lie, or unwritten slot) -> loader trampoline derefs null | dropped (rank 4), snapshot OK; one ERROR "(driver contract)" per snapshot | h3j_physical_device_list |
| E02 | instance.c3:359 deviceType | X | differs per call -> one device added per pass, past MAX_ADAPTERS | rank read once | h3j_rank_read_once |
| E03 | instance.c3:399 add_adapter | C | (E01 / E02 escape) -> adapters[] write past the array | stop at MAX_ADAPTERS | h3j_adapter_bound |
| E04 | instance.c3:423 memoryHeapCount | C | > 16 -> memoryHeaps[] read past the struct | `i < VK_MAX_MEMORY_HEAPS` | h3j_vram_sum |
| G02 | instance.c3:427 heap sizes | Z | sum past 2^64 -> vram_bytes wraps small | saturate at ulong.max | h3j_vram_sum |
| E05 | instance.c3:441 deviceName | S | no NUL -> copy reads past the 256-byte array | source bound `n < src.len` | h3j_copy_utf8_source_bound |
| E06 | instance.c3:457 layer count | C | 2nd count > stack array -> read past layers[] | `i < MAX_LAYERS` | h3j_layer_count |
| E07 | instance.c3:460 layerName | S | no NUL -> strlen past the array | `cstr_bounded(.., VK_MAX_EXTENSION_NAME_SIZE)` | h3j_layer_name_bound |
| E08 | instance.c3:482 instance extension count | C | count > list -> read past the allocation; count > written -> stale heap bytes read as names | `i < MAX_EXTENSIONS`; list zeroed before the fill (:479) | h3j_instance_extension_count, h3j_lists_unwritten_slots |
| E09 | instance.c3:485 extensionName | S | no NUL -> strlen past the array | cstr_bounded | h3j_instance_extension_name_bound |
| E10 | device.c3:401 device extension sizing count | C / Z | 2^32-1 -> huge allocation sized by the lie | clamp to MAX_DEVICE_EXTENSIONS | h3j_device_extension_sizing |
| E11 | device.c3:414 device extension 2nd count | C | 2nd > 1st -> read past the allocation; 2nd > written -> stale heap bytes read as names | `i < cap`; list zeroed before the fill (:410) | h3j_device_extension_second_count, h3j_lists_unwritten_slots |
| E12 | device.c3:417 extensionName | S | no NUL -> strlen past the array | cstr_bounded | h3j_device_extension_name_bound |
| E13 | device.c3:113 queue family count | C | > 32 -> families[] written / read past the array | clamp to MAX_QUEUE_FAMILIES | h3j_queue_family_count |
| E14 | device.c3:171 floor family loop | C | facts.family_count past the array -> read past family_flags[] | `min(count, MAX_QUEUE_FAMILIES)` | h3j_floor_family_count |
| E15 | device.c3:174 queueCount | C | graphics family with 0 queues -> vkGetDeviceQueue(.., 0) undefined | family with 0 queues skipped -> UNSUPPORTED | vk_floor_test t0_floor_queue_family |
| G03 | device.c3:326 vkCreateDevice | N | null VkDevice -> vkGetDeviceProcAddr(null) crashes the loader | made() | h3j_null_device_queue |
| G04 | device.c3:354 vkGetDeviceQueue | N | null VkQueue -> submit / present deref null | ERROR + INTERNAL, device released | h3j_null_device_queue |
| E16 | memory.c3:16 memoryTypeCount | C | > 32 -> memoryTypes[] read past the array, mask shift >= 32 | `i < 32` | h3j_memory_type_count |
| G06 | memory.c3:53 vkGet*MemoryRequirements size | Z | 0 or < resource bytes -> host writes past the allocation | ERROR + INTERNAL before allocating | h3j_memory_requirements_size |
| E17 | memory.c3:65 memoryType.heapIndex | I | heap past the list -> memoryHeaps[] read past the array | `< memoryHeapCount` and `< VK_MAX_MEMORY_HEAPS` -> ERROR "(driver contract)" + INTERNAL (H.2e had UNSUPPORTED) | h3j_memory_heap_index (boundaries heapIndex == count, == 16 under count 1000) |
| G07 | memory.c3:81 vkAllocateMemory | N | null VkDeviceMemory bound / freed as a real one | made() | h3j_null_buffer_memory |
| G08 | memory.c3:122 vkMapMemory | N | VK_SUCCESS + null pointer -> host writes through null | made() | h3j_map_null |
| G05 | resource.c3:84 vkCreateBuffer | N | null VkBuffer handed out as live | made() | h3j_null_buffer_memory |
| G09 | resource.c3:200 vkCreateImage | N | null VkImage handed out | made() | h3j_null_image_view |
| G10 | resource.c3:273 vkCreateImageView | N | null view bound as an attachment / descriptor | made() | h3j_null_image_view |
| G11 | bindgroup.c3:118 vkCreateSampler | N | null sampler written into descriptors | made() | h3j_null_sampler |
| G12 | pipeline.c3:234 static sampler | N | null immutable sampler in the set layout | made() | h3j_null_layout_parts |
| G13 | pipeline.c3:251 vkCreateDescriptorSetLayout | N | null set layout -> pool / pipeline layout misuse | made() | h3j_null_layout_parts |
| G14 | pipeline.c3:269 vkCreatePipelineLayout | N | null layout bound at record time | made() | h3j_null_layout_parts |
| G15 | pipeline.c3:406 vkCreateShaderModule | N | null module in the pipeline stages | made() | h3j_null_module_pipeline |
| G16 | pipeline.c3:605 vkCreateGraphicsPipelines | N | null pipeline bound at record time | made() | h3j_null_module_pipeline |
| G17 | bindgroup.c3:49 vkCreateDescriptorPool | N | null pool -> set allocation on null | made() | h3j_null_descriptor_pool |
| G26 | bindgroup.c3:173 vkAllocateDescriptorSets | N | null set written (vkUpdateDescriptorSets) + bound | made() | h3j_null_descriptor_set |
| G18 | command.c3:37 vkCreateCommandPool | N | null pool -> buffer allocation on null | made() | h3j_null_command_list |
| G19 | command.c3:52 vkAllocateCommandBuffers | N | null VkCommandBuffer -> vkBeginCommandBuffer crashes the loader | made() | h3j_null_command_list |
| G20 | queue.c3:61 timeline semaphore | N | null semaphore -> completed-serial query on null | made() | h3j_null_semaphores |
| G25 | queue.c3:272 vkGetSemaphoreCounterValue | C | value past the last submitted serial reported as completed | clamp to queue_submitted: completed > submitted never reaches the host; an in-range early value cannot be checked (driver contract) | h3j_completed_past_submitted |
| G28 | queue.c3:289 queue_wait first counter read | C | value past the last submitted serial satisfies a wait on a later one | same clamp (G25) before `>= serial` | h3j_wait_past_submitted |
| G21 | swapchain.c3:265 binary semaphores | N | null acquire / present semaphore | made() | h3j_null_semaphores |
| E18 | swapchain.c3:171 surface format sizing count | C / Z | huge count -> allocation sized by the lie | clamp to MAX_SURFACE_FORMATS | h3j_surface_formats |
| E19 | swapchain.c3:181 surface format 2nd count | C | 2nd > 1st -> read past the allocation; 2nd > written -> stale heap bytes read as a format | `i < cap`; list zeroed before the fill (:176) | h3j_surface_formats, h3j_lists_unwritten_slots |
| E20 | swapchain.c3:245 present mode count | C | > 16 -> modes[] read past the array | `i < modes.len` | h3j_present_mode_count |
| E21 | swapchain.c3:296 surface minImageCount | C | > MAX_SWAPCHAIN_IMAGES -> ask for more images than images[] holds | capability: INFO "swapchain_create UNSUPPORTED" + UNSUPPORTED (boundary MAX + 1 tested) | h3j_swapchain_image_bounds |
| G27 | swapchain.c3:116 vkCreate*SurfaceKHR | N | null VkSurfaceKHR -> the loader dereferences it on every surface query | made() | h3j_null_surface |
| G22 | swapchain.c3:328 vkCreateSwapchainKHR | N | null swapchain -> images queried on null | made() | h3j_null_swapchain |
| E22 | swapchain.c3:346 image count, 1st call | C | 0 -> nothing to present; > MAX -> images[] / present[] overrun | 0: ERROR "returned 0 images (driver contract)" + INTERNAL; > MAX: capability, INFO + UNSUPPORTED | h3j_swapchain_image_bounds |
| G23 | swapchain.c3:361 image count, 2nd call | C | 0 or past the 1st -> s.count indexes past images[] | ERROR "(driver contract)" + INTERNAL (0: same "returned 0 images" line as E22) | h3j_swapchain_images_lie (2nd count cap + 1 and MAX + 1; the test pins the G23 log line, so G24 cannot mask it) |
| G24 | swapchain.c3:370 swapchain images | N | null VkImage -> view created on null; on resize an unwritten slot kept the destroyed swapchain's image | images[0, cap) zeroed before the fill (:358), then null -> ERROR + INTERNAL | h3j_swapchain_images_lie, h3j_swapchain_resize_stale_image |
| E23 | swapchain.c3:504 vkAcquireNextImageKHR index | I | index >= count -> images[] / present[] read past | ERROR "(driver contract)" + INTERNAL, acquire dropped (semaphore consumed) | h3j_acquire_index (index == count) |
| E24 | device.c3:502 maxPushConstantsSize | Z | > 128 -> caps promise more than the ABI T0 value | clamp to 128 | h3j_device_caps_values |
| E25 | device.c3:504-508 uniform / storage offset, copy row pitch / offset alignments | Z | 0 or not a power of two -> core divides by 0 / masks wrong | `pow2_at_least` (device.c3:530): power of two in [floor, 2^31] | h3j_device_caps_values |
| E26 | device.c3:519 maxDescriptorSetUniformBuffersDynamic | C | > 32 -> caps promise past the ABI range (rhift.h max_dynamic_uniform_buffers 1 .. RHIFT_MAX_DYNAMIC_OFFSETS): a host sizing its dynamic-offset arrays by caps overruns them, or core refuses what caps admitted (core never sizes by this value) | clamp to MAX_DYNAMIC_OFFSETS | h3j_device_caps_values |
| E27 | vk.c3:27 status_of | X | unknown VkResult -> unmapped | `default` -> INTERNAL | h3j_unknown_enums |
| E28 | instance.c3:375 / :386 rank_of / type_of | X | unknown deviceType | `default` -> rank 2 / ADAPTER_TYPE_UNKNOWN | h3j_unknown_enums |
| E30 | device.c3:201 viewportBoundsRange | Z | NaN bounds pass a `<` check | negated `<=` / `>=` (NaN fails) -> UNSUPPORTED | vk_floor_test t0_floor_each_piece |

Justified (no guard):
| site / class | why |
|---|---|
| debug messenger null on success | stored only, checked != 0 before destroy; the loader never dereferences it otherwise (surface: G27) |
| E29 on_message strings (instance.c3:498 / :526) | already null-checked + `cstr_bounded` (id 256 B, text MAX_LOG_BYTES); a buffer shorter than the bound without NUL = unreadable-pointer class (layer contract) |
| vkWaitSemaphores early VK_SUCCESS / an in-range counter value too high | cannot be checked from the host: driver contract. device_drain (core queue.c3:300) frees as soon as queue_wait returns OK; the G25 / G28 clamp only keeps completed <= submitted |
| driver writing past the capacity passed in | outside any guard's reach (memory corruption in the driver itself) |
| `req.alignment`, maxColorAttachments | not consumed (allocation per resource at offset 0; attachments bounded by MAX_COLOR_TARGETS at core command.c3:344; caps pass the value through, floor-checked >= 8 at device.c3:187) |
| limits / surface caps used only in comparisons (surface min / max extent, min / max image count, usage, composite alpha, currentTransform (swapchain.c3:202-319); maxMemoryAllocationSize / Count, heap size (memory.c3:70, device.c3:37); maxSamplerAllocationCount (bindgroup.c3:112); descriptor limits pipeline.c3:124-134, maxPerStageResources pipeline.c3:142 / :471; T0 floor limits device.c3:122-127 (maxImageDimension2D, maxColorAttachments, maxViewportDimensions, maxUniformBufferRange, maxFramebufferWidth / Height); apiVersion; maxImageDimension2D, maxMemoryAllocationCount passed to caps) | a value only refuses or admits: never an index, divisor, loop bound or allocation size; one that admits too much = the driver's own VU, not host memory |
| vkEnumerateInstanceVersion (instance.c3:115) | compared only (`version_core(v) < 1.3` -> UNSUPPORTED) |
| format feature bits (resource.c3:149) | bitmask test only (`(features & want) == want`); a lie admits a format the driver then refuses (its VU) |
| surface support VkBool32 (swapchain.c3:160) | read as != 0; any value is a valid bool |
| surface currentExtent (swapchain.c3:446) | compared with 0 only (minimized -> NOT_READY) |
| maxBufferSize (device.c3:364) | compared only (buffer create refuses past it) |
| vkGetPhysicalDevice* features / bools | read as VkBool32 != 0; any value is a valid bool |
| null proc pointers (vkGetInstanceProcAddr / vkGetDeviceProcAddr) | not read unguarded: every entry called is checked non-null at load (instance.c3:94/108/240-261, device.c3:333-372, bindgroup.c3:27) -> UNSUPPORTED / INTERNAL, never called through null; optional entries checked at use (getDeviceFaultInfoEXT device.c3:381) |
| masks: memoryTypeBits, memory propertyFlags, queueFlags, heap flags | bitmask tests only (memory.c3:18 `bits & (1u << i)` with i < 32 (E16); device.c3:174 `(flags & want) == want`); any bit pattern is a valid mask; a lie picks a type / family the driver then refuses (its VU) |
| ids: vendorID, deviceID, driverVersion, deviceUUID / LUID (+ LUIDValid) | passed through to RhiftAdapterInfo (instance.c3:408-416, fixed-size copies); never an index, size or divisor |

## Open (H.3)
- D3D12 / DXGI driver values: no fake-runtime tests yet (Vulkan done H.3j via fake dispatch).
- Sweep: gpu device / golden suites not swept (device create + golden draws covered by the other bodies); growth
  bodies sparse (first + last call per allocation shape), not every call. The device_drain guard (present sweep)
  runs only under -Sweep / -Hardware and SKIPs without a desktop / display; both drain fallbacks (wait failure,
  query failure) also run GPU-less every gate (unit test device_drain_polls_through_query_failures).
- M2 2.6: delta audit + sweep over M2 code before the freeze (OC8).
