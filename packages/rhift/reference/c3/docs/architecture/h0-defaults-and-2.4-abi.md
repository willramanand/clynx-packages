# H.0 defaults + 2.4 pre-freeze ABI: decision list (design doc)

Status: DECIDED — user 2026-11-16 accepted all defaults (D1-D8 + open calls). Sources: ROADMAP "H.0" + "Deferred to H",
m1-d3d12-t0.md impl notes, m3-t1.md B1-B12, m4-t2.md F1-F20 + "Reconciliation with M3", include/rhift.h (cites = today).

## Problem
Prototype took ~35 silent defaults (fixed caps, refused modes, hard-coded backend picks). User rule (2026-11-15): each →
(a) host-settable, (b) cap host reads, (c) fixed contract + reason. Separately M3/M4 planners found 30 ABI items that
must land before M2 freeze. Two lists touch same structs → decide together, build grouped by struct.

## Approach
- Freeze rule (m3:78-82): only **P** (positional entry args), **E** (sizeless array elements), **R** (rules tightened
  later) block freeze. Tails (size-first), appended entries / enum values / bits, UNSUPPORTED→OK, INVALID_ARG→OK
  relaxes = FREE after freeze. Column "Kind" uses this; FREE rows can wait.
- `RHIFT_API_VERSION_1` stays (pre-release; m1:330-333 allows in-place until end M2).
- Build grouped by struct / entry family → one `abi.py` regen per family. Phase cap 8 steps (M3-OC1 precedent).
- "untested: ..." lines in Deferred = H.1 test debt, not defaults → no rows here.

## Part A — H.0 defaults
Class: a settable · b cap · c fixed contract. Who: P = Ptah, V = Vortex.

| ID | Today (where) | Options → [default] | Class | ABI | Kind | Who |
|---|---|---|---|---|---|---|
| H0-1 | D3D12 legacy barriers only (`d3d12/barrier.c3:1-9`); DISCARD + DONT_CARE ignored on D3D12 (`rhift.h:635-636`) | fixed legacy · host select · [auto: enhanced if OPTIONS12.EnhancedBarriersSupported else legacy; `DEVICE_FLAG_LEGACY_BARRIERS 0x2` forces legacy; caps bit ENHANCED_BARRIERS; DISCARD honoured on both paths] | a+b | flag bit + caps bit | R (DISCARD text, F18) | both (P Win10 RQ-OC5, V aliasing) |
| H0-2 | no optimized clear value (`d3d12/memory.c3:33` passes null) → 1 debug WARNING per clear | none · [TextureDesc tail `float clear_color[4]; float clear_depth; uint32_t clear_stencil` + `TEXTURE_FLAG_CLEAR_VALUE 0x4`; mismatch = perf only; Vulkan ignores] | a | TextureDesc tail | FREE | both |
| H0-3 | every `cmd_*` takes instance mutex (`src/rhift/command.c3:6,311,369,493`) | do lock split in H · [contract now (F15), build in M4 4.1 = sole owner; D6 closed] | c→a | none (text) | R | V |
| H0-4 | UPLOAD ∌ STORAGE / COPY_DST; READBACK = COPY_DST only (`resource.c3:81-82`, `rhift.h:204-207`) | [c keep; reason: D3D12 READBACK no UAV, UPLOAD fixed GENERIC_READ; relax later = FREE] | c | none | — | neither |
| H0-5 | texture UPLOAD / READBACK → UNSUPPORTED (`resource.c3:194`) | linear textures · [c DEVICE only, stage via buffer copies; keep UNSUPPORTED code so F19 can open] | c | none | — | neither |
| H0-6 | cast views refused (`resource.c3:289-291`); resources typed | [a build via existing `view_formats` (`rhift.h:247-249`): D3D12 TYPELESS same class, Vulkan MUTABLE_FORMAT + format list; drop "UNSUPPORTED until F"] | a | none | — | both (P sRGB/UNORM) |
| H0-7 | 1 VkDeviceMemory / committed resource per object (`vulkan/memory.c3:43-65`); SUBALLOC refused (`device.c3:20`) | [cap `max_memory_allocations` now (Vulkan maxMemoryAllocationCount; D3D12 0xFFFFFFFF); SUBALLOC + `suballoc_block_bytes` tail at M4 4.5] | b, a later | caps tail now | FREE | V |
| H0-8 | OffsetAllocator node cap (plan `m4-t2.md:299-301`) | [DeviceDesc tail `suballoc_max_allocs_per_block` 0 = 131072, max 1<<20; granted value in caps; full → new block, then OUT_OF_MEMORY] | a+b | tails at 4.5 | FREE | V |
| H0-9 | clears = LOAD_OP_CLEAR only (M1-OC4, m1:761,877) | [c for T0; `cmd_clear_texture` appended in M3 3.5] | c | none now | FREE | V |
| H0-10 | 0 colour attachments → UNSUPPORTED (`command.c3:300`) | [c until M3 3.3 depth; relax = FREE] | c | none | — | V |
| H0-11 | Vulkan checks dyn-UB limit at layout create (`vulkan/pipeline.c3:121`; 5090 = 15); ABI says 32 (`rhift.h:446`) | [b caps tail `max_dynamic_uniform_buffers` (D3D12 32; Vulkan min(limit, 32)); `RHIFT_MAX_DYNAMIC_OFFSETS` stays ceiling] | b | caps tail | FREE | both (P 1/layout: OK) |
| H0-12 | root budget 64 DWORD core-computed (`pipeline.c3:205`, `rhift.h:339-342`) | [c fixed: D3D12 hard limit; same on all backends → no backend-only layout] | c | none | — | both |
| H0-13 | Vulkan fillModeNonSolid / independentBlend / maintenance5 enabled if present (`vulkan/device.c3:127-134`), missing → UNSUPPORTED + WARNING (`vulkan/pipeline.c3:361-373`); D3D12 always | feature bits · T0 floor · [b caps bits WIREFRAME 0x1, INDEPENDENT_BLEND 0x2, POINT_LIST 0x4; enable-if-present stays (core features, no cost → not Principle 2)] | b | caps flags tail | FREE | neither (V debug) |
| H0-14 | D3D12 8 pooled wait events/queue → 9th waiter OUT_OF_MEMORY (`d3d12/queue.c3:12,175-176`); Vulkan no cap | cap in caps · [a internal: event free list grows on demand, no cap; fix m4-t2.md:229 text] | a | none | — | V |
| H0-15 | destroys wait ≤ 10 s/queue then ERROR + release (`src/rhift/queue.c3:11,217`); text "first waits (bounded)" (`rhift.h:758,790,806,813`) | tail `teardown_timeout_ms` · [c text → "may wait (bounded; ERROR + release past the bound)"; 1.3 removes waits without contract change; hang = 1.12 LOST path, not a knob] | c | none (text) | R | both |
| H0-16 | submit caps 256 lists / 64 fence ops / 16 swapchains (`rhift.h:314-316`, `queue.c3:69-70`) | [c trust-boundary bounds; raising later = FREE] | c | none | — | neither |
| H0-17 | host types always COHERENT; READBACK prefers CACHED (`vulkan/memory.c3:4-6,28-37`) | flush/invalidate entries · [c coherent only + b caps bit READBACK_CACHED 0x8 (0 = CPU reads slow)] | c+b | caps bit | FREE | V |
| H0-18 | viewport [-32768, 32767] (`command.c3:20-21`, `rhift.h:588-589`); Vulkan floor does not check viewportBoundsRange (`vulkan/device.c3:87-101`; spec min far lower) | [c keep + Vulkan T0 floor: viewportBoundsRange ⊇ ±32768, maxViewportDimensions ≥ 16384 (with B7)] | c | none | R (floor) | both |
| H0-19 | DEBUG only; GPU_VALIDATION / GPU_CRASH_INFO UNSUPPORTED (`abi.c3:37`, `rhift.h:87-93`); syncval env-only (`tools/check.ps1:575`); D3D12 layer process-global (OC11, `d3d12/instance.c3:79`) | [a append `INSTANCE_FLAG_SYNC_VALIDATION 0x10` (Vulkan VkValidationFeatures; D3D12 UNSUPPORTED); build GPU_VALIDATION (GBV / GPU-AV) + GPU_CRASH_INFO (DRED / VK_EXT_device_fault); OC11 stays process-global (c)] | a | flag bit | FREE | both |
| H0-20 | FIFO / OPAQUE / no DComp / no WAITABLE only (`src/rhift/swapchain.c3:111-112`; Vulkan FIFO hard `vulkan/swapchain.c3:253`); present holds queue lock (`d3d12/swapchain.c3:121-126`) | [a impl only, fields exist (`rhift.h:712-737`): IMMEDIATE (D3D12 ALLOW_TEARING), MAILBOX (D3D12 SyncInterval 0 no-tear, windowed), WAITABLE + max_latency (D3D12; Vulkan UNSUPPORTED = OC8), DCOMP + PREMUL (D3D12); refusal at create = query; text: present may delay its queue's submits ≤ 1 vblank] | a | none | — | P (latency-1 waitable, DComp premul: reqs:201-203) |
| H0-21 | SUBOPTIMAL → OK + INFO once (`vulkan/swapchain.c3:11,347-350`); actual image count hidden (`:225`) | new status (breaks `== OK`) · flag on present (P!) · [b `RhiftSwapchainImage` tail `uint32_t flags` (SUBOPTIMAL 0x1; present's reported at next acquire) + `uint32_t image_count`] | b | out-struct tail 32→40 | FREE | V |
| H0-22 | 1.7b `cmd_copy_buffer` (`rhift.h:895-896`) | [keep = M3 3.5 signature; 3.5 shrinks] | — | none | — | both |
| H0-23 | 1.7b `cmd_copy_buffer_to_texture` positional (`rhift.h:889-891`) | [rewrite with B1 struct] | — | entry sig | **P** | both |
| H0-24 | 1.7b `sampler_create` T0 subset (`rhift.h:416-425`) | [keep; aniso / LOD / compare tail in M3 3.7] | — | none | FREE | both |
| H0-25 | 1.7b caps `reserved0` → `storage_offset_align` (`rhift.h:192`) | [keep; caps has no reserved left → all new caps = tail] | — | none | — | both |
| H0-26 | D3D12 shader-visible heap pair per adapter; first `device_create` sizes, later sizes ignored (`d3d12/bindgroup.c3:2,103-106`, `rhift.h:164-165`) | refuse 2nd device · per-device quota · [c+b text "D3D12: per adapter, first opener sizes, shared"; caps tail `descriptor_capacity` / `sampler_capacity` = granted; WARNING when a later device asks more] | b+c | caps tail | R (F13 text) | both (M5 Ptah-in-Vortex) |
| H0-27 | D3D12 CPU heaps fixed RTV 1024 / SRV 4096 (`d3d12/descriptor.c3:9-10`) | [a internal: chained heaps grow on demand] | a | none | — | V |
| H0-28 | pool 64 lists / 256 objects (`rhift.h:578-579`, `command.c3:47,53`) | → B2 + F16 (Part B) | a+b | Part B | P | V |
| H0-29 | `frames_in_flight` stored, unused (`device.c3:16,30`) | [c keep field + range 1..8; text "no effect until frame_begin (1.2F)"] | c | none | — | both (V 8 slots) |
| H0-30 | D3D12 adapter-type probe ~155 ms/adapter at instance_create (`d3d12/instance.c3:129-134`) | D3DKMT · [a internal lazy probe on first `adapter_info` / `device_create`, cached; same mechanism as F8 `adapter_features`] | a | none | — | P (first-frame budget) |
| H0-31 | D3D12 UB alloc + CBV rounded to 256 B (`d3d12/resource.c3:60`, `bindgroup.c3:14`) | [c text: shader reads past `range` stay inside the buffer] | c | none | — | both |
| H0-32 | unknown enum → INVALID_ARG, unknown bit → UNSUPPORTED (M4-OC1) | [c keep] | c | none | — | both |
| H0-33 | one-shot lists (M1-OC6, `rhift.h:570-571`) | [c fixed T0-T2; no bundles] | c | none | — | both |
| H0-34 | 2 D3D12 instances share native device (m1:491) | [c text: per process] | c | none | — | neither |

## Part B — 2.4 pre-freeze ABI (M3 B + M4 F, reconciled per m4:105-118)

| ID | Change | Why | Kind | [default] | 1.7b status |
|---|---|---|---|---|---|
| B1 | `cmd_copy_texture_to_buffer` (`rhift.h:840-842`) + `cmd_copy_buffer_to_texture` (`:889-891`) → `(inst, list, const RhiftBufferTextureCopy*)` {size, flags, texture, mip, layer_base, layer_count, aspect, x, y, z, w, h, depth, buffer, offset u64, row_pitch, rows_per_layer} | layers / 3D / aspect | P | do | worse: 2nd positional entry added |
| B2+F16 | `command_pool_create` (`:815-816`) → `const RhiftCommandPoolDesc*` {size, flags, queue_type, max_lists 0=64 ≤1024, max_list_objects 0=256 ≤65536}; refs heap (`command.c3:47`); header consts = guaranteed min; caps tail max_pool_lists / max_list_objects; destroy-epoch skips submit scan | non-bindless 3D lists | P | do | no |
| B3 (+F9 bits) | LayoutBinding 48→64 B (`:375-388`): + format, compare, max_anisotropy, count (0=1), stages; flags PARTIALLY_BOUND 0x4, UPDATE_AFTER_BIND 0x8 reserved; shapes 2D_MS 7, 2D_MS_ARRAY 8. F9 rename superseded | storage tex, compare, arrays | E | do; `RHIFT_BINDING_COUNT_RUNTIME` 0xFFFFFFFF reserved now (open: reconciliation silent) | no |
| B4 (+F5 bits) | Barrier 56→64 B (`:660-674`): + aspect, split_id, queues u16/u16; flags QUEUE_RELEASE 0x2, QUEUE_ACQUIRE 0x4. F5 `queue_other` superseded | depth, split, ownership | E | do | no |
| B5 | ColorTarget 12→40 B (`:540-544`): CUSTOM factors + ops + write_disable; pipeline desc 216→440 | G-buffer, additive | E | full (M3-OC8) · alt: `write_disable` in reserved0 = non-breaking | no |
| B6 | SV_VertexID / InstanceID exclude base everywhere (text `:832-834`; lane S `fixups.py:6,91`) | base vertex, MDI | R | do; spirv-dis verify | no |
| B7 | Vulkan T0 floor + shaderDrawParameters, fullDrawIndexUint32 (`vulkan/device.c3:55-101`) + H0-18 viewport + graphics\|compute family required (drop graphics-only fallback `:75-77`) | B6; dispatch on GRAPHICS lists | R | do | no |
| B8 | rule text: blob features ⊄ enabled bits → UNSUPPORTED + WARNING (scan built M3 3.2; `pipeline.c3:267-312`) | driver UB | R | do (text) | no |
| B9 | layouts refuse RW storage buffer + STORAGE_TEXTURE without STORAGE_RW (`pipeline.c3:74,86`) | T0 = read-only storage | R | do | half: group create refuses (`bind.c3:263,266`) |
| B10 | text: push + groups follow last `cmd_set_pipeline` bind point; no param | compute + graphics in one list | P avoided | do, **adopt 1.7b fit rule** (group survives any switch if it fits, `rhift.h:441-442,882-884`) over B10 "same layout only" | groups already bind-point agnostic |
| B11 | pipeline cache header v1 + `u64 features` (m1:335-337) | PSO under other mask | file fmt | do in 1.13 doc | n/a |
| B12 | none; resolve = `cmd_resolve_texture` | decided | — | — | — |
| F1 | text: (type, index) exists iff requested at create, default {GRAPHICS:1} (`rhift.h:285-289`); `queue_counts[3]` tail FREE later; `MAX_IDLE_QUEUES` 8→12 (`queue.c3:12`) | Vulkan queues fixed at create | R | do | no |
| F2 | FenceOp `reserved0` u64 → `stages` u32 + `reserved0` u32 (`:296-300`) | wait stage | RESERVE | do | no |
| F3 | text: queue serial = fence, never host/submit-signalled | cross-queue | R | do | no |
| F4 | timeline rules (monotonic, `max_timeline_delta`, hang → LOST); `RhiftFenceDesc` shape | sync | R | do (text) | no |
| F6 | BufferDesc `reserved0` → `flags` (`:217`); CONCURRENT 0x1, DEDICATED 0x2 on buffer + texture (`:252`) | streaming, dedicated | RESERVE | do | no |
| F7 | barrier stage 0 = every stage of the list's queue type; access per queue type (`:626-636`) | COMPUTE / COPY lists | R | do | no |
| F8 | bit ranges in `features` text (`:154`): T1 0-15 (ROBUST 15), T2 16-31 (21 reserved), T3 32-47, T4 48-62, 63 reserved; `backend_device_open` gets desc (`backend.c3:56`); `adapter_features` = M3 3.1 | per-bit enable | RESERVE | do | no |
| F10 | text: slots = intervals per register class; runtime array = highest binding (`:332-338`) | arrays | R | do | no |
| F11 | LayoutSet `reserved0` u64 → `flags` u32 + `reserved0` u32 (`:390-395`); SET_FLAG_UPDATE_AFTER_BIND 0x1 | UAB | RESERVE | do | no |
| F12 | `LAYOUT_FLAG_DESCRIPTOR_HEAP 0x1` reserved (`:406`); no DYNAMIC_OFFSET in heap layouts | heap mode | RESERVE | do + pull 4.0 coexistence probe into 2.4 | no |
| F13 | text: one shader-visible heap pair per native device (D3D12: per adapter, H0-26); caps report granted | bindless shares heap | R | do (text) | done (`rhift.h:161-167`, `d3d12/bindgroup.c3`) except per-adapter wording + caps |
| F14 | text: heap / array / address-reached objects kept alive by host until submit completes | indirect lifetime | R | do | no |
| F15 | text: §Threading frozen; destroy racing recording → STALE_HANDLE or OK, never UB | parallel recording (H0-3) | R | do | no |
| F17 | `DEVICE_FLAG_NO_ROBUST 0x1` reserved (`:153`) → bit 15 | bindless implies ROBUST | RESERVE | do | no |
| F18 | text: placed / aliased first use = DISCARD barrier; D3D12 legacy must honour DISCARD (H0-1) | aliasing | R | do | no |
| F19 | DEVICE_UPLOAD memory 3 + cap `device_upload_bytes` | ReBAR | FREE | not 2.4 | — |
| F20 | handle 24-bit index | fine | FREE | nothing | — |
| M3-NB | m3:103-139 tail meanings (view dim, usage STORAGE 0x10 / DEPTH 0x20, formats, format_caps, depth tails, indirect structs) | pin defaults | FREE | keep in m3 doc, not rhift.h | — |

`array_index` in BindEntry (m4 D5) is already done (`rhift.h:450`). m4-t2.md:72 "0 layout changes" is stale (B3, B4 grow structs).

## Conflicts (H.0 × 2.4 × docs)
| # | Clash | Resolution [default] |
|---|---|---|
| X1 | H0-23 positional entry vs B1 struct | rewrite both entries in one step (2.4b) |
| X2 | H0-1 legacy ignores DISCARD vs F18 contract; B4 split_id; B12 RESOLVE_DEST under enhanced | barrier family = one 2.4 step for shapes + H0 step for enhanced impl; legacy path emits aliasing / discard |
| X3 | H0-13 caps bits vs B7 floor vs F8 feature bits (Principle 2 "bit off → no feature") | free core features: enable-if-present + caps bit; extensions with cost: feature bit; floor only for B6 / B7 needs |
| X4 | H0-3 / F15 / M4 4.1 / D6 all claim lock split | F15 text in 2.4, impl owner = 4.1 |
| X5 | H0-26 per-adapter heap vs F13 "per device" | F13 text says per native device (D3D12 per adapter) + caps granted |
| X6 | H0-11 Vulkan limit 15 vs `RHIFT_MAX_DYNAMIC_OFFSETS` 32 vs Ptah dyn-CBV layout | cap authoritative; Ptah uses 1 → fine |
| X7 | H0-14 remove waiter cap vs m4-t2.md:229 "cap 8 as today" | remove; edit m4 text |
| X8 | F1 3×4 queues vs `MAX_IDLE_QUEUES` 8 | raise to 12 in F1 step |
| X9 | F12 answer needs 4.0 probe, 4.0 is post-freeze | pull probe slice into 2.4 (2.4h) |
| X10 | B10 "same layout only" vs 1.7b "fits" | keep 1.7b rule (implemented, re-emits on root-sig change) |
| X11 | Ptah profile "root SRV storage" (reqs:202) vs 1.7b / M3 "never root SRV" | keep "never root SRV" (no bounds check); Ptah uses table SRV; reqs line updated |
| X12 | F6 / F17 / H0-1 / H0-2 / H0-19 bit claims | allocation table below |

## Bit allocation (one table, all new bits)
| Field | Bits |
|---|---|
| InstanceDesc.flags | existing 0x1-0x8; 0x10 SYNC_VALIDATION (H0-19) |
| DeviceDesc.flags | 0x1 NO_ROBUST (F17), 0x2 LEGACY_BARRIERS (H0-1) |
| BufferDesc.flags (new) | 0x1 CONCURRENT, 0x2 DEDICATED (F6) |
| TextureDesc.flags | 0x1 CONCURRENT, 0x2 DEDICATED (F6), 0x4 CLEAR_VALUE (H0-2) |
| LayoutBinding.flags | existing 0x1, 0x2; 0x4 PARTIALLY_BOUND, 0x8 UPDATE_AFTER_BIND (F9) |
| LayoutSet.flags | 0x1 UPDATE_AFTER_BIND (F11) |
| PipelineLayoutDesc.flags | 0x1 DESCRIPTOR_HEAP (F12) |
| Barrier.flags | existing 0x1 DISCARD; 0x2 QUEUE_RELEASE, 0x4 QUEUE_ACQUIRE (F5) |
| DeviceCaps.flags (new tail) | 0x1 WIREFRAME, 0x2 INDEPENDENT_BLEND, 0x4 POINT_LIST, 0x8 READBACK_CACHED, 0x10 ENHANCED_BARRIERS |
| SwapchainImage.flags (new tail) | 0x1 SUBOPTIMAL |
| SwapchainDesc.flags | existing 0x1 WAITABLE; 0x80000000 TEST_SUBOPTIMAL (H0d, needs TEST_HOOKS) |

DeviceCaps tail order (32 B → 64 B): flags, max_dynamic_uniform_buffers, max_memory_allocations, descriptor_capacity,
sampler_capacity, max_pool_lists, max_list_objects, reserved0.

## Decide first (block most work)
1. **D1 Order**: 2.4 shapes + H0 caps before H.1 review / H.3 fuzz (review + fuzz final ABI once) [default] vs ROADMAP order H → M2 2.4.
2. **D2 Barrier model** H0-1: auto enhanced + LEGACY flag + caps bit [default] vs legacy fixed. Gates F18, B4, B12.
3. **D3 Optional-feature policy** X3: caps bits for free core features [default] vs feature bits vs T0 floor.
4. **D4 T0 floor tightening** B7 + H0-18 + compute family, plus B6 vertex-id contract [default do]. Drops adapters lacking them (none known on desktop / lavapipe; verify).
5. **D5 Lock-split owner** H0-3: F15 text now, impl M4 4.1 [default] vs build in H.
6. **D6 Blend element** B5: full 40 B [default] vs `write_disable` in reserved0 (non-breaking, no custom factors).
7. **D7 F12 probe** pulled into 2.4 [default] vs keep reserve + risk device-wide heap mode post-freeze.
8. **D8 Ptah present** H0-20 (WAITABLE / DComp / premul / modes) in H phase [default] vs M2.

## Steps
Order if D1 accepted: H0a → 2.4a-h → H0b-f → H.1. One lane (rhift.h serial); a 2nd lane may take H0f (internal only).

### Phase 2.4 (pre-freeze shapes; 8 steps)
- 2.4a [O] Caps tail (= H0a, runs first; table above; values both backends + NONE). Check: abi_test (old 32-B caps
  still accepted, new fields), `gpu/device.c` prints + asserts per backend, gate + `-Hardware`.
- 2.4b [O] B1 copy struct, both entries (X1). Check: abi_test copy rules (layer/depth > 1 → UNSUPPORTED, 64-bit
  footprint overflow), new mip > 0 copy case in `gpu/command.c`, goldens 4 compared both backends.
- 2.4c [O] B2 + F16 pool desc + heap refs + destroy-epoch. Check: abi_test exhaustion at custom max_list_objects,
  65537 → INVALID_ARG, max_lists bound; gate.
- 2.4d [O] Layout family: B3 + F9 bits + RUNTIME sentinel + F10 + F11 + F12 reserve + B9 + B10 text (X10). Check:
  abi_test layout cases (count > 1 / RW storage without bit → UNSUPPORTED), `gpu/pipeline.c` + textured golden, both backends.
- 2.4e [O] Barrier family shapes: B4 + F5 bits + F7 + F18 text; D3D12 legacy honours DISCARD (aliasing barrier).
  Check: abi_test barrier rules, `gpu/command.c` both backends, syncval clean on Vulkan step.
- 2.4f [S] B5 colour target 40 B (or D6 alt). Check: abi_test blend rules (factors ≠ 0 without CUSTOM → INVALID_ARG),
  blend golden unchanged, new `additive` golden (CUSTOM ONE/ONE) both backends.
- 2.4g [O] Contracts + reserves text: F1 (+ MAX_IDLE_QUEUES 12), F2, F3, F4, F6, F8 (+ device_open desc), F13, F14,
  F15, F17, B8, H0-15 / 29 / 31 / 32 / 33 / 34 texts; B11 into m1 1.13 section. Check: abi.py regen, pins = renames
  only (no offset change), gate.
- 2.4h [O] B6 + B7 floor (+ H0-18, compute family) + F12 probe (`probes/`, outside src). Check: check-shaders.ps1;
  new golden draw with first_vertex ≠ 0 identical on both backends; lavapipe + 5090 still FLAG_T0; probe report in impl notes.

### Phase H0 (defaults, non-breaking; 5 steps after 2.4)
- H0b [O] D3D12 enhanced barriers auto + LEGACY flag (H0-1). Check: command + golden on 5090 both models (flag), WARP
  enhanced (unverified so far: SKIP with reason if absent), debug layer clean.
- H0c [O] Clear value tail + view casting (H0-2, H0-6). Check: clear-scene WARNING count 0 asserted; new sRGB-view-
  of-UNORM golden both backends.
- H0d [O] Present (H0-20, H0-21): WAITABLE, modes, DComp + premul, SwapchainImage tail; TEST_HOOKS forced SUBOPTIMAL.
  Check: `present.c` new cases both backends; user runs `tools/demo.ps1` waitable + DComp (manual sign-off).
- H0e [O] Debug toggles (H0-19). Check: Vulkan gate step uses SYNC_VALIDATION flag instead of env var; GBV / GPU-AV run
  on one test green; DRED / device_fault payload in 1.12 lost test (or SKIP until 1.12).
- H0f [O] Internals: waiter pool grows (H0-14), chained CPU heaps (H0-27), lazy adapter probe (H0-30). Check:
  `gpu/queue.c` 16 concurrent D3D12 waiters OK; `gpu/resource.c` 5000 views OK; instance_create DEBUG time printed,
  < 50 ms target on 5090 box.

Later (not here): H0-7 / H0-8 tails → M4 4.5; H0-9 → M3 3.5; H0-10 → M3 3.3; F19 → M4.

## File map
- `include/rhift.h`; `tools/bindings/abi.py` → regen `src/rhift/abi_layout.c3`, `tests/c/layout_abi.c`.
- Core `src/rhift/{abi,command,bind,pipeline,device,queue,resource,swapchain,instance}.c3`.
- D3D12 `src/backend/d3d12/{barrier,bindgroup,descriptor,memory,queue,instance,swapchain,resource,command}.c3`.
- Vulkan `src/backend/vulkan/{device,barrier,memory,swapchain,instance,pipeline,command}.c3`.
- Lane S `tools/shaders/rhift_shaders/fixups.py` (B6). Probe `probes/f12_heap_coexist/` (2.4h).
- Tests `tests/c/abi_test.c`, `tests/c/gpu/{device,queue,resource,pipeline,command,golden,present}.c`,
  `tests/gpu/golden/*.pam`; gate `tools/check.ps1`, `check-linux.sh` floors.
- Docs: m4-t2.md (:72 summary, :229 waiter text), m3-t1.md (B10 rule, 3.5 shrink), rhift-requirements.md:202, ROADMAP H / 2.4.

## Verification
- Every step: `pwsh -NoProfile -File tools/check.ps1` green; GPU steps also `-Hardware` (5090 D3D12 + Vulkan, syncval
  on); B6 `tools/check-shaders.ps1`. abi.py regen; abi_test + per-test floors raised to real counts.
- Goldens: existing 4 must stay byte-identical; new (`additive`, `srgb_view`, `base_vertex`) via RHIFT_GOLDEN_RECORD
  + user look.
- Manual (user): demo waitable + DComp (H0d).

## Format / bump plan
- `RHIFT_API_VERSION_1` unchanged; in-place allowed until end M2 (m1:330-333). Breaking in place: B1, B2, B3, B4, B5
  (+ H0-23). Renames, same layout: F2, F6, F11. Tails: DeviceCaps 32→64, TextureDesc +24, SwapchainImage 32→40.
  Old min sizes stay valid for tails.
- No consumer ships against v1 yet → no shim. After 2.4: freeze rule = append-only.
- Pipeline cache v1 header gains u64 features before 1.13 (B11). Lane S schema 1 unchanged; B6 → lock rebuild.

## Security review point
New host-supplied counts get bounds at the trust boundary, each with a test: max_list_objects ≤ 65536, max_lists
≤ 1024, LayoutBinding.count (> 1 UNSUPPORTED until T2), copy struct (layer / depth / rows 64-bit footprint overflow),
queue_counts ≤ 4 (FREE later), suballoc node cap ≤ 1<<20 (4.5), clear value (no bound needed, floats passed through).
Review = H.3 (reviewer high) over final ABI (D1); prototype mode: bound + test land with each step.

## Open calls (defaults taken; user may overrule)
D1-D8 above, plus: H0-15 no timeout knob [c]; H0-26 shared heap + caps (no per-device quota); B3 RUNTIME sentinel
reserved now; H0-20 D3D12 MAILBOX = SyncInterval 0 no-tear; X11 Ptah table SRV; M3-NB stays in m3 doc.

## H0f P implementation notes
- H0-14: `d3d12/queue.c3` wait events = `WaitEvent` nodes (own alloc each, never move) on a free list + an all-list;
  `take_event` reuses or makes one under the queue lock, no cap. Alloc fail → OUT_OF_MEMORY; OS refuses event →
  INTERNAL. Nodes freed at queue_close only (stale-registration rule kept). m4-t2.md waiter text fixed (X7).
- H0-27: `d3d12/descriptor.c3` per-kind chain of CPU heaps (RTV 1024 / SRV 4096 slots per heap); full → `heap_grow`
  appends one heap (+ chunk array, free stack sized to all slots so a give never allocates); grow failure leaves the
  chain intact. Index = chunk * size + slot. `NativeView` keeps `rtv_cpu` / `srv_cpu`: command.c3 + bindgroup.c3 read
  those, never the chain (recording runs outside the instance mutex while a create may grow the chunk array).
- H0-30: `d3d12/instance.c3` snapshot no longer makes probe devices. `adapter_probe` on first `adapter_info` (core
  now takes the instance mutex around `backend_adapter_info`); `device_open` fills the cache from its own device
  (`adapter_fill`, no extra probe). Same FL11_0 + t0_missing + ARCHITECTURE.UMA queries → same type / flags.
- Tests: `gpu/queue.c` blocked waiters 4 → 16 (both backends); `gpu/resource.c` `test_many_views` 5000 SRV+RTV views,
  1500 destroyed + re-made, all destroyed (instance max_objects 16384). instance_create ms already printed by
  `gpu/device.c`. Floors raised to real counts.
- Open: host allocator now also called from `queue_wait` (outside the instance mutex) on pool growth; Vulkan
  barrier scratch already did this, so allocator must be thread-safe in practice; rhift.h does not say so (H.1 text).

## Implementation notes

### 2.4a P (caps tail, = H0a)
- `RhiftDeviceCaps` 32 → 64 B: 8 × u32 tail in table order, no padding. Size-first out rule unchanged: 32-B host gets
  first 8 fields (tail untouched), larger host gets 64 B + zeroed rest (abi_test: 64 / 32 / 96 B).
- `RHIFT_CAPS_FLAG_*` 0x1-0x10. ENHANCED_BARRIERS always 0 until H0b (header + device.c assert).
- D3D12: WIREFRAME / INDEPENDENT_BLEND / POINT_LIST always; READBACK_CACHED = `GetCustomHeapProperties(READBACK)`
  page property WRITE_BACK, read once at device open (caps stays query-free: core calls it on validation paths);
  dyn UB 32; allocations 0xFFFFFFFF; capacities = shared heap pair's granted sizes.
- H0-26: later device asking > granted → one WARNING per heap pair (`ShaderHeaps.warned`); device.c checks a 2nd
  device asking 2× default gets the default + exactly one warning, a 3rd stays silent.
- Vulkan: bits = enabled optional features (fillModeNonSolid / independentBlend / maintenance5, the ones features_ok
  gates); READBACK_CACHED = device has a HOST_VISIBLE | COHERENT | CACHED type (approximation: a resource's
  memoryTypeBits could exclude it); dyn UB min(maxDescriptorSetUniformBuffersDynamic, 32); maxMemoryAllocationCount;
  capacities = descriptor pool sizes stored at bind open (per VkDevice, so a 2nd device gets its own).
- NONE: all 4 feature bits, 32, 0xFFFFFFFF, capacities = defaults (no per-device budget kept: native is null).
- max_pool_lists / max_list_objects = fixed 64 / 256 everywhere until 2.4c.

### H0c P (clear value tail + view casting)
- H0-2: `RhiftTextureDesc` 64 → 88 B, tail `float clear_color[4]; float clear_depth; uint32_t clear_stencil`; core
  `TEXTURE_DESC_MIN_SIZE` 64 (old hosts valid, = no clear value). `RHIFT_TEXTURE_FLAG_CLEAR_VALUE 0x4`; flags 0x1 / 0x2
  stay undefined (F6) → UNSUPPORTED like any unknown bit.
- D3D12: flag + COLOR_ATTACHMENT → `D3D12_CLEAR_VALUE` {texture's own typed format, clear_color} at
  CreateCommittedResource (`committed_create` gained a `clear` arg; buffers pass null). Vulkan + NONE ignore it.
- Open calls (defaults taken): flag on a texture without COLOR_ATTACHMENT = ignored (not INVALID_ARG; portable hint);
  clear_* without the flag ignored, not checked for 0; clear_depth / clear_stencil stored, unvalidated + unused until
  depth formats exist (then D3D12 DS clear value, depth range check). Clear-value format of a castable texture = its
  own `format`; clearing through a cast view with a value given is untested (D3D12 may still warn: format differs).
- H0-6: castable = a nonzero `view_formats` entry != `format` (core already checked same class). D3D12: resource
  R8G8B8A8_ / B8G8R8A8_TYPELESS, views keep their typed format; texture→buffer copy footprint stays typed (debug
  layer clean). Vulkan: MUTABLE_FORMAT_BIT + VkImageFormatListCreateInfo (own format first, duplicates dropped);
  each listed format must support the texture's usage, else UNSUPPORTED. Uncastable textures stay typed (no perf
  change). Core: listed format → view OK; unlisted / other class → INVALID_ARG (UNSUPPORTED text dropped).
- Tests: abi_test (size 88 + offsets, flag value, reserved 0x1 / 0x2 / unknown 0x8 refused, 64-B desc OK, 60-B
  refused, nonzero bytes past 88 refused, listed SRGB view OK, unlisted same-class + other-class INVALID_ARG);
  gpu/resource.c listed BGRA8_SRGB cast view OK both backends. golden.c: UNORM target has CLEAR_VALUE = colour A;
  clear scene asserts 0 new warnings when debug on; new scene `srgb_view` (triangle scene through an SRGB view of a
  castable RGBA8_UNORM texture, colours = linear decodes of chosen sRGB bytes 64/128/192 + 230/100/20) exact vs
  analytic; its target has no clear value → D3D12 debug must warn there (control: proves the 0 check sees the
  pre-H0c state). `tests/gpu/golden/srgb_view.pam` = the analytic-checked output (byte-identical WARP, lavapipe,
  5090 D3D12, 5090 Vulkan). Gate: goldens 5 compared everywhere; floors abi_test 1066, golden 152 / 151 / 148,
  resource 172 / 173 / 173 (D3D12 / Vulkan Windows / lavapipe).

### 2.4b P (B1 copy struct, both entries; X1 + H0-23)
- `RhiftBufferTextureCopy` 80 B / align 8, no padding: size, flags, texture, mip, layer_base, layer_count, aspect,
  x, y, z, width, height, depth, buffer, offset u64, row_pitch, rows_per_layer. Both entries →
  `(inst, list, const RhiftBufferTextureCopy*)` in place, API version 1. Read once (`read_desc` snapshot, size 80
  min = known; zero tail OK, nonzero tail UNSUPPORTED) before the instance lock.
- Open calls taken: names `width` / `height` (header convention, m3-t1 B1) over the h0 row's `w` / `h`.
  width / height / depth 0 = to the edge, layer_count 0 = to the last layer (as Barrier) → zeroed region = whole
  mip = old NULL rect. Origin at / past the edge resolves to 0 → INVALID_ARG (was: width 0 → INVALID_ARG). aspect 0
  only (nonzero UNSUPPORTED, no aspect constants until depth formats; none added, H0c owns the header tail).
  flags ≠ 0 → UNSUPPORTED (as texture_create). rows_per_layer nonzero < height → INVALID_ARG.
- Check order (rhift.h states it): struct → flags / aspect → list / handles / usages → mip → resolved extents nonzero
  + rows_per_layer → 64-bit checked footprint (`pitch × rows × (layers × depth − 1) + pitch × (h − 1) + row bytes`)
  → layer_count / depth > 1 UNSUPPORTED → region in texture → aligns → offset + footprint ≤ size. Footprint before
  the shape check so the overflow bound is reachable + tested today (layer_count 2^32−1 × depth 2^24 → INVALID_ARG;
  × depth 1 fits → UNSUPPORTED).
- Backends unchanged: core resolves to mip + one 2D rect (layer 0, z 0, one slice) and calls the old internal
  `backend_cmd_copy_*` (D3D12 / Vulkan / NONE / Linux stubs untouched). Layers / 3D / aspect / rows_per_layer reach
  backends with M3 textures.
- Pulled forward from m3-t1 3.5 (needed for the step's mip > 0 GPU check; T0 refused mip_count > 1): `texture_create`
  mip_count ≤ 1 + floor(log2(max(w, h))) (m3 3.5 "full chain") else INVALID_ARG (also bounds the D3D12 `(ushort)`
  cast); > 1 with COLOR_ATTACHMENT → UNSUPPORTED (m3 "attachment roles need mip_count 1"; begin_rendering only knows
  mip 0). Backends already carried mip_count (create, view range, whole-texture barriers, copy subresource). abi_test
  case "mip_count 2 → UNSUPPORTED" replaced (contract change, not a loosened gate): 64² × 7 OK, 8 / 2^32−1 / 1² × 2
  INVALID_ARG, attachment × 2 UNSUPPORTED. Untested on GPU: sampling a mipped SAMPLED texture (golden `mips` = 3.5).
- Tests: abi_test copy rules (struct size / tail / flags / aspect, layer / depth UNSUPPORTED, layer_base / z out of
  range, rows_per_layer, footprint overflow both sides, offset wrap, edge-resolve, mip 1 extent on a 2-mip texture,
  usages, WRONG_DEVICE; same subset for buffer → texture). `gpu/command.c` `test_mip_copy`: 16×16 2-mip texture,
  distinct per-mip patterns up via staging, mip 0 / mip 1 / mip-1 sub-rect back, exact, both backends. Goldens
  unchanged (4 compared, 0 recorded: D3D12 warp + hw, Vulkan hw + lavapipe). Floors: abi_test 1047 → 1093,
  command 82 → 132 (both loops + check-linux.sh).

### 2.4c P (B2 + F16 pool desc, heap refs, destroy-epoch)
- `RhiftCommandPoolDesc` 20 B / align 4: size, flags, queue_type, max_lists, max_list_objects (no reserved0: tail
  rule covers growth). `command_pool_create(inst, device, const RhiftCommandPoolDesc*, out)` in place, API v1.
  Read once (`read_desc`, min = known = 20; zero tail OK, nonzero UNSUPPORTED), then: max_lists > 1024 or
  max_list_objects > 65536 → INVALID_ARG (bounds first, before flags / size math) → queue_type > COPY INVALID_ARG →
  flags ≠ 0 UNSUPPORTED → non-graphics UNSUPPORTED (T0). 0 = RHIFT_MAX_POOL_LISTS 64 / RHIFT_MAX_LIST_OBJECTS 256.
- Open call: `device` param kept (brief tuple dropped it): every `*_create` is `(instance, device, desc, out)`, pool is
  device-owned, desc has no device field → clearest host DX = same shape as buffer_create.
- Header consts = defaults + guaranteed minimums (text); caps max_pool_lists 1024 / max_list_objects 65536 on D3D12,
  Vulkan, NONE (core consts `POOL_LISTS_LIMIT` / `LIST_OBJECTS_LIMIT`, command.c3). No `RHIFT_*_LIMIT` header define:
  caps = source of truth.
- Storage: `PoolObj.entries` trails the PoolObj alloc (max_lists pointers); `ListObj.refs` trails each ListObj alloc
  (max_list_objects × 8 B), made lazily on first use of the entry (m3-t1 said "at pool create": eager at bounds =
  1024 × 64 KiB × 8 = 512 MiB → lazy kept). Freed with the entry in `pool_free`. Begin clears the header only.
- Destroy-epoch: `handle::Table.epoch` counts every `release` except quiet ones (command-list handles: submit, list
  destroy, pool destroy sweep; nothing references a list). List snapshots it at begin; submit skips the ref scan when
  unchanged. Sound because each ref was resolved live when recorded and stale-ness only comes from a release.
  Instance-wide, not per device (doc said "device"): simpler, conservative (another device's destroy only forces a
  scan). Gap closed: `cmd_bind_group` accepts a group naming an already-dead object (draw catches it); such a bind
  sets `force_scan` so submit still returns STALE_HANDLE when the group is bound but never drawn.
- Tests: abi_test `test_pool_desc` (counting allocator, balance asserted): size 20, short / 0 size INVALID_ARG,
  flags UNSUPPORTED, 65537 / caps+1 / 0xFFFFFFFF both fields INVALID_ARG, bounds before flags, wide desc zero / nonzero
  tail, 1024 / 65536 accepted + list begins, max_list_objects 3 → 4th distinct object OUT_OF_MEMORY (re-use free,
  list still usable), epoch skip path OK, unrelated destroy OK, referenced destroy STALE, quiet list release, max_lists
  2 → 3rd begin OUT_OF_MEMORY (out zeroed) + slot back after destroy. `test_bind_groups`: bound-never-drawn dead group
  → submit STALE (force_scan). Old pool_create cases → desc queue_type 3 / COMPUTE / NULL desc. Caps asserts in
  abi_test + `gpu/device.c` → 1024 / 65536. Callers: abi_test, gpu/{command,golden,present}.c, demo, C3 host test.
  Floor abi_test 1093 → 1194 (check.ps1 + check-linux.sh); GPU floors unchanged (same counts).
- Open (Hardening): `ListObj.use` dedupe is linear → 65536 distinct refs ≈ 2×10⁹ compares per list; hash set later.
  H0e also regenerates abi.py outputs → lead re-runs `tools/bindings/abi.py` after merging both.

### H0e P (debug toggles, H0-19)
- `RHIFT_INSTANCE_FLAG_SYNC_VALIDATION 0x10` appended (bit table row). Rules (core, before backend open, every
  backend): unknown bit → UNSUPPORTED first; GPU_VALIDATION / SYNC_VALIDATION without DEBUG → INVALID_ARG (open call:
  host bug on every machine; UNSUPPORTED stays "tool absent, retry without", which every GPU test + host treats as
  SKIP). NONE accepts every known flag, no effect.
- D3D12 (`d3d12/instance.c3` `enable_debug_tools`): SYNC → UNSUPPORTED (no equivalent). Interfaces fetched first
  (ID3D12Debug, ID3D12Debug1 via QI for GBV, ID3D12DeviceRemovedExtendedDataSettings), setters after → a refused
  instance_create leaves no process-global state. GBV = `SetEnableGPUBasedValidation(TRUE)`; DRED = auto-breadcrumbs
  + page fault FORCED_ON. All process-global one-way (OC11, header says so). device_open: QI device for
  ID3D12DeviceRemovedExtendedData → INFO "GPU crash info on (DRED)" else WARNING (not proven to fail on non-DRED).
- Vulkan: open call VK_EXT_layer_settings (validation layer's own ext; VkValidationFeaturesEXT deprecated) with
  bool32 `validate_sync` / `gpuav_enable`; layer lacks the ext → UNSUPPORTED. INFO line per toggle. GPU_CRASH_INFO:
  per-adapter VK_EXT_device_fault (deviceFault feature, chained at `e2.pNext`) → else device_create UNSUPPORTED
  (instance_create accepts the flag; asymmetry with D3D12 documented in header). Bindings: vulkan.py EXTENSIONS +=
  VK_EXT_layer_settings, VK_EXT_device_fault (regen). Array bounds: instance ext list 6 → 8, device 3 → 4.
- Payload readout (DRED breadcrumbs / vkGetDeviceFaultInfoEXT → log_fn) left for the 1.12 device-lost path: today
  enablement only (loader entry presence checked on Vulkan).
- Tests: abi_test (unknown bit moved 0x10 → 0x20; GPU_VALIDATION / CRASH_INFO "UNSUPPORTED, unbuilt" cases replaced
  by the DEBUG rule × NONE / D3D12 / Vulkan + NONE accepts all: contract change, not a loosened gate). gpu/device.c
  `test_debug_toggles` (after the main instance): SYNC (Vulkan + layer → OK + INFO line; else UNSUPPORTED), CRASH_INFO
  device (D3D12 OK + DRED line; Vulkan OK + device_fault line or UNSUPPORTED), counts equal on every branch.
  gpu_common.h: `RHIFT_TEST_INSTANCE_FLAGS` (sync_validation, gpu_validation, gpu_crash_info) OR'd into every DEBUG
  instance_desc; `gpu_log_watch` counts lines.
- Gate: Vulkan -Hardware step sets `RHIFT_TEST_INSTANCE_FLAGS=sync_validation` (layer present), clears
  `VK_KHRONOS_VALIDATION_VALIDATE_SYNC`, requires the "synchronization validation on" line. New -Hardware step:
  `gpu/command.c` under GPU_VALIDATION on the 5090, D3D12 GBV + Vulkan GPU-AV (+ sync), INFO line + 0 errors + floor.
  Floors: abi_test 1093 → 1144; device 105 → 116 (D3D12), 79 → 91 (Vulkan Windows), 79 → 90 (lavapipe).
- Activation evidence (5090, gpu_device hw): Vulkan GPU-AV on = the layer's own vkCreateInstance warning ("Both GPU
  Assisted Validation and Normal Core Check Validation are enabled") + its gpuav option-disabling lines; D3D12 GBV
  device create 134 → 172 ms. Gate checks rhift's own INFO lines only (printed after the setter, not layer-confirmed).
- Untested: syncval negative control (no seeded hazard); refusal paths (no ID3D12Debug1, layer without
  VK_EXT_layer_settings, no DRED settings); GBV on WARP; DRED QI on a non-DRED device; DRED / device_fault payload on
  a real loss (1.12).

### 2.4d P (layout family: B3 + F9 bits + F10 + F11 + F12 reserve + B9 + B10 text)
- `RhiftLayoutBinding` 48 → 64 B / align 4 in place (m3-t1 B3 order): binding, kind, flags, shape, texel,
  texel_components, access, stride, filter, address, format, compare, max_anisotropy, count, stages, reserved0 (old
  reserved1 gone). `RhiftLayoutSet` 24 B: `reserved0` u64 → `flags` u32 + `reserved0` u32 (F11). New defines:
  BINDING_FLAG_PARTIALLY_BOUND 0x4, UPDATE_AFTER_BIND 0x8, BINDING_COUNT_RUNTIME 0xFFFFFFFF, SET_FLAG_UPDATE_AFTER_BIND
  0x1, LAYOUT_FLAG_DESCRIPTOR_HEAP 0x1, SHAPE_2D_MS 7, 2D_MS_ARRAY 8. API version 1 unchanged.
- Open call (old 48-B arrays): LayoutBinding has no size field and is reached through `bindings` (stride =
  sizeof); an old-layout array is not detectable at runtime → in place, no shim, host recompiles. Guard = the 64-B
  pin (abi.py + abi_test sizeof check), not a refusal.
- Check order per binding (rhift.h): reserved0 / unknown flag bits UNSUPPORTED → every INVALID_ARG rule (field a kind
  does not use ≠ 0 incl. format / compare / max_anisotropy; stages ⊄ VERTEX|FRAGMENT|COMPUTE; shape > 8; static
  sampler aniso > 16) → not-yet-supported UNSUPPORTED: count ∉ {0, 1} (incl. RUNTIME; the trust-boundary bound until
  T2), PARTIALLY_BOUND / UAB, MS shapes, compare ≠ 0, aniso > 1, STORAGE_TEXTURE, READ_WRITE storage buffer (B9).
  Set flags / reserved0, layout flags (DESCRIPTOR_HEAP) → UNSUPPORTED. Texts: F10 interval rule, F11 / F12 "no
  DYNAMIC_OFFSET UB in a UAB set / heap layout", B10 bind-point rule next to the recording rules (1.7b fit rule kept, X10).
- B9: no STORAGE_RW feature bit exists and device_create refuses any `features` → gate is unconditional today; the
  bind-group refusals (`bind.c3`) are now unreachable defence, kept.
- count 0 normalised to 1 in the library copy (group fit compares binding lists bytewise → count 0 vs 1 twins fit;
  abi_test twin layout uses count 1). stages NOT normalised: a different mask = a different list (Vulkan set-layout
  compatibility needs equal stageFlags).
- Open call: `stages` wired (trivial): RHIFT_STAGE_* mask, 0 = all. Vulkan per-binding stageFlags (0 → STAGE_ALL as
  before; push range stays ALL). D3D12: each root parameter's visibility = union of the bindings it covers (table pass,
  dynamic CBV, static sampler): exactly VERTEX → VERTEX, exactly FRAGMENT → PIXEL, any 0 / COMPUTE / mix → ALL.
- Open call: storage-texture `access` (B3 "access now storage textures too") not added: STORAGE_TEXTURE refused
  anyway; `access` stays storage-buffer only (≠ 0 on a storage texture INVALID_ARG) until M3 storage step. `format`
  allowed (unchecked) on storage textures only; compare values undefined until M3 (no enum invented).
- Shader tooling untouched: hostgen emits slot constants only (no LayoutBinding host code) → check-shaders.ps1 not run.
- Tests: abi_test `test_layout_family` (sizes; count 2 / 64 / 0xFFFFFFFE / RUNTIME UNSUPPORTED, INVALID_ARG before
  them; flags 0x4 / 0x8 / 0x10; MS shapes vs 9; format / compare / aniso per kind; stages ok + bad bit; RW storage
  buffer + storage texture UNSUPPORTED, bad stride / shape still INVALID_ARG; set flags / reserved0; DESCRIPTOR_HEAP);
  `rw_layout` now UNSUPPORTED at layout create (contract change, B9). `gpu/pipeline.c`: u4 / u5 layouts UNSUPPORTED,
  OK layout uses read storage t4 / t5; new create-only layout with mixed stages (D3D12 VERTEX / PIXEL / ALL params,
  Vulkan stageFlags). Goldens unchanged. Floors: abi_test 1194 → 1239, pipeline 46 → 52 (D3D12, Vulkan, check-linux.sh).
- Untested: a shader actually reading a stage-restricted binding on GPU (goldens keep stages 0).
- H0e also regenerates abi.py outputs → lead re-runs `tools/bindings/abi.py` after merging both.

## Linux layer fix (2026-11-16)

- Cause: WSL Ubuntu 24.04 `vulkan-validationlayers` 1.3.275 manifest advertises `VK_EXT_debug_report`,
  `VK_EXT_debug_utils`, `VK_EXT_validation_features`, no `VK_EXT_layer_settings` → H0e SYNC_VALIDATION →
  UNSUPPORTED → `gpu_device` test_debug_toggles RED (first Linux run with layer present).
- Fix (rhift, not test): `VK_EXT_validation_features` added to `tools/bindings/vulkan.py`; instance_create picks
  layer_settings (validate_sync / gpuav_enable) when the layer offers it, else `VkValidationFeaturesEXT`
  (SYNCHRONIZATION_VALIDATION; GPU_ASSISTED + RESERVE_BINDING_SLOT), else UNSUPPORTED (WARNING names both).
  INFO lines now end `(layer_settings)` / `(validation_features)`; gate regexes match the prefix only. Test stays strict.
- Linux suite: 12/12 GREEN, DEBUG on lavapipe (layer live-object check), real Xlib Window/VisualID check, Xvfb
  present: all RUN, no SKIP. gpu_queue floor 570 → 571 (debug on/off same). golden 148 (off) / 151 (on): floor kept.
- Known, not gated: lavapipe + `RHIFT_TEST_INSTANCE_FLAGS=sync_validation` → 1.3.275 syncval reports
  SYNC-HAZARD-WRITE-AFTER-WRITE on readback buffer reuse (gpu_golden 4, gpu_command 1). Prior write is ordered by
  COPY_DST→HOST_READ barrier + timeline-semaphore host wait (`vkWaitSemaphores`, queue_wait); likely 1.3.275 syncval does not
  track host timeline waits → false positive (inferred, not bisected). Same tests clean under current layer on the 5090 (-Hardware sync run).
  GPU-AV on lavapipe via validation_features: no extra errors.

### 2.4e P (barrier family: B4 + F5 bits + F7 + F18 text; D3D12 legacy honours DISCARD)
- `RhiftBarrier` 56 → 64 B / align 8 in place (m3-t1 B4 order): … stages_after, `aspect` u32 @48, `split_id` u32 @52,
  `queue_before` u16 @56, `queue_after` u16 @58, `reserved0` u32 @60 (reserved0 moves 48 → 60; reserved1 gone). F5
  `queue_other` not added (superseded). Flags QUEUE_RELEASE 0x2, QUEUE_ACQUIRE 0x4. abi.py learns `uint16_t` (ushort).
- Open call (queue encoding): B4 text said "queues 0 = no transfer", but RHIFT_QUEUE_GRAPHICS = 0 → fields hold plain
  RHIFT_QUEUE_* types, meaningful only with a QUEUE_* flag (else both must be 0). No +1 bias: host writes the same
  constants it gives pool / device descs. Names `queue_before` / `queue_after` match access_ / stages_ siblings.
- Check order per barrier: reserved0 / unknown flag bits UNSUPPORTED → kind, RELEASE + ACQUIRE together, queue field
  ≠ 0 without a flag, queue > COPY, before == after with a flag, RELEASE on a list not of queue_before / ACQUIRE not
  of queue_after, aspect on buffer / GLOBAL → INVALID_ARG → aspect ≠ 0 / split_id ≠ 0 (M3) / any QUEUE_* flag (M4)
  UNSUPPORTED → existing access / range rules.
- Deviation from brief ("reserved → INVALID_ARG"): reserved0 stays UNSUPPORTED per rhift.h global rule (:10, "Reserved /
  unknown flag bits -> UNSUPPORTED") and 2.4d check order; INVALID_ARG is for malformed B4 / F5 combinations.
- F7: text "0 = every shader stage of the list's queue type"; core `queue_type_check` (COMPUTE lists: no COLOR / DEPTH
  / VERTEX_INPUT / INDEX / PRESENT, no VERTEX / FRAGMENT stages, stage 0 → COMPUTE; COPY lists: COPY_SRC / COPY_DST /
  HOST_READ only, stages 0). GRAPHICS stage 0 unchanged (backends' VERTEX | FRAGMENT default; D3D12 ALL_SHADER_RESOURCE)
  → goldens / syncval unchanged. Unreachable today (pools GRAPHICS only, `command.c3` pool create) → untested.
- F18 / H0-1 legacy DISCARD (`d3d12/barrier.c3`): when `after` maps to RENDER_TARGET, DiscardResource (whole
  resource) after the batch's ResourceBarrier call. Other after states: transition only (DiscardResource needs RT /
  DS / UAV state; no DS / storage textures in T0). Open call: NO aliasing barrier today: debug layer ERROR "Committed
  Resource cannot use aliasing barrier" (seen on WARP) → the null-before aliasing barrier lands with placed resources
  (1.4F / 4.5), gated on placement. rhift.h text says so.
- LOAD_OP_DONT_CARE (`d3d12/command.c3` begin_rendering): DiscardResource of the view's subresource (mip, one layer),
  rect = render area. `NativeView` now holds an AddRef'd resource + mip (released in view_destroy; swapchain image views
  die before ResizeBuffers, `swapchain.c3` frees views first). STORE_OP_DONT_CARE: D3D12 keeps contents (text says so).
  Vulkan unchanged (DISCARD = oldLayout UNDEFINED; load / store ops native).
- Tests: abi_test barrier block (unknown flag 0x8 / high bit; aspect / split_id UNSUPPORTED on texture; aspect
  INVALID_ARG on buffer / GLOBAL; split_id UNSUPPORTED there; RELEASE + ACQUIRE, queue fields without flag, queue 3 /
  0xFFFF, equal queues, wrong-side release / acquire INVALID_ARG; well-formed release / acquire UNSUPPORTED; reserved0
  and kind ordering). `gpu/command.c` frame 3: DISCARD COPY_SRC → COLOR_ATTACHMENT + DONT_CARE sub-area (8,8 48x48) +
  covering draw, area pixels read back (both backends). Goldens + present already DISCARD → COLOR_ATTACHMENT with CLEAR
  (now DiscardResource on D3D12, incl. swapchain back buffers): "5 compared" unchanged.
- Floors: abi_test 1239 → 1293 (check.ps1, check-linux.sh); command 132 → 149 (D3D12 + Vulkan steps, GPU-validation
  step, check-linux.sh). Gate -Hardware: all Windows steps PASS (WARP + 5090 D3D12 debug layer 0 errors, Vulkan
  syncval 0 errors, goldens 5 compared).
- Not this step: Linux suite FAILs at gpu_device line 198 (lavapipe SYNC_VALIDATION → UNSUPPORTED; WARNING
  "validation layer lacks VK_EXT_layer_settings"): identical at master 79e3b06 (WSL layer vs H0e test). Lavapipe
  command (149, DISCARD + DONT_CARE frame) and golden (151, 5 compared) run by hand on this branch: 0 failed, 0 errors.
- Untested: F7 COMPUTE / COPY rules (no such pools until M4); discard effect itself (pixels cannot show it; only
  legality + post-discard rendering checked).

### H0d P (present: modes, WAITABLE, DComp + premul, SwapchainImage tail; H0-20, H0-21)
- Create = query (rhift.h SwapchainDesc block): an optional shape the backend / window system cannot do →
  UNSUPPORTED, nothing made, reason at INFO ("swapchain_create UNSUPPORTED: ..."; INFO not WARNING: a refused query is
  expected traffic). Out of range stays INVALID_ARG. The core P refusal block is gone; core keeps: DCOMP with a non-HWND
  window kind → INVALID_ARG (shape error, checked before the kind's own UNSUPPORTED), unknown flag bits → UNSUPPORTED,
  max_latency rules. NONE accepts every in-range shape, no effect (its wait_handle → UNSUPPORTED).
- D3D12: FIFO Present(1); MAILBOX Present(0) no tearing; IMMEDIATE Present(0, ALLOW_TEARING) on an ALLOW_TEARING
  swapchain when IDXGIFactory5::CheckFeatureSupport(PRESENT_ALLOW_TEARING) says so, never with DCOMP. WAITABLE =
  FRAME_LATENCY_WAITABLE_OBJECT + SetMaximumFrameLatency(max_latency); handle closed at destroy; ResizeBuffers repeats
  the creation flags. PREMULTIPLIED needs DCOMP (HWND flip swapchains are opaque). DCOMP: dcomp.dll loaded lazily per
  instance (closed at instance close), DCompositionCreateDevice → CreateTargetForHwnd(topmost) → CreateVisual →
  SetContent(swapchain) → SetRoot → Commit; teardown SetRoot(null), SetContent(null), Commit + WaitForCommitCompletion,
  release visual / target / device, then the swapchain. Bindings from the generators only.
- Open call (WAITABLE double wait): the waitable object is a counting semaphore, so host + acquire both waiting =
  deadlock at latency 1. Rule: acquire waits (≤ timeout_ns → TIMEOUT, wait_ns reported) only when timeout_ns != 0; a
  host that waits on swapchain_wait_handle (e.g. MsgWaitForMultipleObjects) passes 0. No new entry: existing
  swapchain_wait_handle + acquire timeout / wait_ns. Occlusion TEST runs before the wait (never burns a slot).
- Open call (pacing, found by the demo): non-WAITABLE D3D12 MAILBOX / IMMEDIATE presenting faster than vblank block
  inside Present ~2 s at a time (measured: demo 640x480, RTX 5090 + WARP, HWND + DCOMP: mailbox 27 fps / immediate 20
  fps with 2.0 s Present stalls; an 8 ms host sleep or a frame-latency object removes them; image_count 3 does not).
  Fix: those modes always get an internal frame-latency object (PACE_LATENCY 2 frames) and acquire always waits on it,
  bounded by timeout_ns (TIMEOUT), wait_ns reported (header says so). After: mailbox 204 fps (DWM-paced), immediate
  3328 fps, DCOMP mailbox 5938 fps, WARP mailbox 5352 fps, 3000 frames each, 0 stalls.
- Vulkan: MAILBOX / IMMEDIATE only when vkGetPhysicalDeviceSurfacePresentModesKHR lists them; PREMULTIPLIED via
  compositeAlpha PRE_MULTIPLIED_BIT when offered; DCOMP + WAITABLE → UNSUPPORTED (WAITABLE = M1-OC8: no OS wait object;
  VK_KHR_present_wait is the follow-up, not built: needs present ids + a wait entry the C ABI does not have). "More
  images than RHIFT_MAX_SWAPCHAIN_IMAGES (3)" is now an INFO refusal (lavapipe X11 MAILBOX asks for 4+: refused there;
  raising the max is an ABI question, left open).
- H0-21 tail: RhiftSwapchainImage 32 → 40 B (`flags`, `image_count`); sized out struct, so a 32-B host gets the first
  five fields and nothing past 32 (abi_test canary). SUBOPTIMAL: core latch set by present (Vulkan SUBOPTIMAL_KHR at
  present, or the TEST hook), reported at the next acquire, cleared then and by resize; an acquire-time SUBOPTIMAL is
  reported at once. Vulkan INFO line kept, re-armed per extent (once-only removed). image_count = real count (D3D12 /
  NONE = asked; Vulkan = driver's).
- Test hook: SwapchainDesc.flags 0x80000000 TEST_SUBOPTIMAL (bit table row), needs INSTANCE_FLAG_TEST_HOOKS (else
  UNSUPPORTED; SUBMIT_FLAG_TEST_HOLD precedent): every present reports suboptimal.
- PAL: pal::handle_wait / handle_close (win32 WaitForSingleObject / CloseHandle; POSIX stubs). event_wait reuses
  handle_wait.
- Tests: abi_test (H0d shapes OK on NONE + wait_handle rules, DCOMP non-HWND INVALID_ARG, max_latency 17, TEST flag
  without hooks; new test_swapchain_tail: sizes / offsets, 32-B canary, 48-B zeroed, latch + resize clear, NOT_READY
  zero tail, WAITABLE acquire at 0 / finite / infinite). gpu/present.c test_h0d (instance now DEBUG | TEST_HOOKS):
  modes OK-or-UNSUPPORTED-with-reason (FIFO + D3D12 MAILBOX must be OK; OK → 30 frames + resize there and back),
  WAITABLE latency 1 (D3D12: acquire waits 30 frames, host WaitForSingleObject + acquire(0) 30 frames, resize; Vulkan
  UNSUPPORTED), premul without DCOMP, DCOMP + premul on a fresh WS_EX_NOREDIRECTIONBITMAP window, TEST_SUBOPTIMAL,
  image_count. P "MAILBOX / IMMEDIATE → UNSUPPORTED" expectations replaced (contract change, not a loosened gate).
- Measured (gpu_present): D3D12 WARP + 5090: 2382 checks, all modes OK, waitable latency 1 = 30 frames 165 ms, avg
  wait 5.2 ms; Vulkan 5090: 1720 (FIFO / MAILBOX / IMMEDIATE OK; premul refused); lavapipe X11: 1403 (MAILBOX refused
  by the image cap, IMMEDIATE OK). Demo -Waitable (5090): 157 fps, avg wait 5.7 ms; -DComp -Waitable -Present mailbox
  1707 fps.
- Floors: abi_test 1194 → 1288 (Windows + Linux); present 700 → 2050 (D3D12), 1090 (Vulkan Windows + lavapipe):
  measured minus each optional mode's run (305 checks) a machine may refuse (D3D12 IMMEDIATE; Vulkan MAILBOX /
  IMMEDIATE) and minimize-path slack.
- Pre-existing, not H0d: the FIFO present in gpu_present intermittently blocks ~2 s per present (header: covered
  flip-model window); master's own exe measured frames 6154 / 10133 / 155 ms over 3 runs. Linux gpu_device line 198
  (lavapipe sync validation UNSUPPORTED in WSL) red on master too.
- Lead: re-run `python tools/bindings/abi.py` after merging with 2.4d (both touch rhift.h pins).
- Untested: Vulkan WAITABLE / present_wait (not built); a real (not forced) SUBOPTIMAL on Windows; tearing-unsupported
  refusal path; DCompositionCreateDevice failure path; IMMEDIATE on a display without independent flip; multi-monitor.
- Manual demo (user, morning sign-off; each prints `demo: N frames (... fps) ... 0 failed calls, 0 errors`; all ran
  once here with `-Frames 120`/`3000`):
  - `pwsh -NoProfile -File tools/demo.ps1` (FIFO baseline; resize / minimize the window)
  - `pwsh -NoProfile -File tools/demo.ps1 -Present mailbox` and `-Present immediate` (no 2 s hitches; immediate fps
    far above refresh)
  - `pwsh -NoProfile -File tools/demo.ps1 -Waitable` (prints acquire wait avg / max ms; resize while running)
  - `pwsh -NoProfile -File tools/demo.ps1 -DComp` (half-transparent dark clear: desktop shows through around the
    triangle; resize)
  - `pwsh -NoProfile -File tools/demo.ps1 -DComp -Waitable -Present mailbox`
  - `pwsh -NoProfile -File tools/demo.ps1 -Backend vulkan -Present mailbox` and `-Present immediate`
  - `pwsh -NoProfile -File tools/demo.ps1 -Backend vulkan -Waitable` / `-DComp`: expect exit 1 with
    "swapchain_create UNSUPPORTED" + INFO reason (create = query)

### 2.4f P (B5 colour target 40 B; D6 = full 40 B)
- `RhiftColorTarget` 12 → 40 B / align 4 in place (m3-t1 B5 order): format @0, blend @4, src_color @8, dst_color @12,
  color_op @16, src_alpha @20, dst_alpha @24, alpha_op @28, write_disable @32, reserved0 @36. Pipeline desc 216 → 440.
  New `RHIFT_BLEND_CUSTOM` 3; presets NONE / PREMULTIPLIED / ALPHA keep meaning (blend golden byte-identical).
- Open call (enum zero): factors AND ops 1-based (`RHIFT_BLEND_FACTOR_ZERO` 1 .. `SRC_ALPHA_SATURATE` 11,
  `RHIFT_BLEND_OP_ADD` 1 .. MAX 5) → under CUSTOM a forgotten field = INVALID_ARG, never a silent ZERO / ADD; presets
  keep all six 0 (any nonzero → INVALID_ARG). Same rule for factors and ops = one thing to remember.
- Open call (reserved factors): 12 CONSTANT / 13 ONE_MINUS_CONSTANT → UNSUPPORTED (no set-blend-constant command;
  D3D12 / Vulkan default constants differ); 14-17 SRC1_* dual source → UNSUPPORTED (needs feature + 1-target rule).
  Values > 17 → INVALID_ARG. No separate CONSTANT_ALPHA (optional on D3D12: ALPHA_FACTOR needs alphaBlendFactorSupported).
- Open call (alpha slots): *_COLOR factors (incl. SRC1_COLOR) in src_alpha / dst_alpha → INVALID_ARG (D3D12 refuses
  them; Vulkan would take them) → one portable rule in core.
- Open call (MIN / MAX): factors still checked, backends then pass ONE / ONE (both APIs ignore them; D3D12 debug layer
  warns on others).
- `write_disable` (R1 G2 B4 A8, same bits as both APIs' write masks): legal with any blend mode incl. NONE and
  non-blendable formats (G-buffer UINT targets); bits > 0xF → UNSUPPORTED.
- Check order per used target (rhift.h): reserved0 / unknown write_disable bit → UNSUPPORTED; format, blend > CUSTOM,
  blend on non-blendable format, preset with factor / op set, CUSTOM factor / op 0 or out of range, colour factor in
  alpha slot → INVALID_ARG; reserved factor → UNSUPPORTED. Unused entries (≥ color_count): all 10 fields 0, else
  INVALID_ARG.
- Core normalises (`rhift/pipeline.c3` color_target_check): PREMULTIPLIED / ALPHA → CUSTOM with their factors before
  the backend call → backends map NONE (off) or CUSTOM only (D3D12 `D3D12_RENDER_TARGET_BLEND_DESC`, Vulkan
  `VkPipelineColorBlendAttachmentState`; table switches, write mask = ~write_disable & 0xF).
- INDEPENDENT_BLEND: Vulkan backend compares full per-target state (blend, 6 factor / op fields, write_disable; format
  may differ) → UNSUPPORTED without independentBlend. D3D12 + NONE always have it.
- Golden `additive` (6th): triangle scene + blend quad, CUSTOM colour ONE / ONE ADD, alpha ONE / ZERO ADD,
  write_disable B; quad colour (64, 32, 128, 128)/255 → integer sums, red saturates over the triangle, blue keeps dst,
  alpha 128. Recorded on WARP (RHIFT_GOLDEN_RECORD=1), = analytic exactly (0 px differ) on WARP, 5090 D3D12, 5090
  Vulkan, lavapipe → tol 0. Other 5 goldens byte-identical to the WARP re-record. Gate expects "goldens 6 compared, 0
  recorded" (check.ps1 D3D12 + Vulkan steps, check-linux.sh).
- Tests: abi_test blend block (preset + any factor / op → INVALID_ARG ×3 presets ×6 fields; CUSTOM 0 / out of range /
  0xFFFFFFFF per field; all 17 factors × 4 slots with expected status; all ops; write_disable unknown bits; check
  ordering; CUSTOM on R32_UINT INVALID_ARG; write_disable alone on R32_UINT OK; unused entry new fields; 2 mixed
  targets). `gpu/pipeline.c`: 36 real CUSTOM pipelines (every supported factor in every legal slot, ops + write masks
  rotated), SRC1 / CONSTANT UNSUPPORTED, 2 targets differing only in write_disable vs caps INDEPENDENT_BLEND (WARP,
  5090 both backends, lavapipe: debug layer / validation 0 errors).
- Floors: abi_test 1293 → 1475 (check.ps1, check-linux.sh); pipeline 52 → 132 (D3D12 + Vulkan steps, check-linux.sh);
  golden 152 → 173 (D3D12), 151 → 172 (Vulkan, check-linux.sh). Gate + `-Hardware` GREEN 22/22 (incl. WSL lavapipe).
- Untested: INDEPENDENT_BLEND = 0 path (every device here has it); pixels for factors other than ONE / ZERO /
  ONE_MINUS_SRC_ALPHA (SRC_ALPHA = ALPHA preset: no pixel check) and for MIN / MAX /
  SUBTRACT / REVERSE_SUBTRACT direction (creation only); write_disable pixels only for B (additive golden); demo
  (`tests/c/demo/triangle_window.c`) source-compatible, not built here (H0d lane owns it).
### H0b P (D3D12 enhanced barriers auto + `RHIFT_DEVICE_FLAG_LEGACY_BARRIERS` 0x2; H0-1, X2)

- ABI: `RHIFT_DEVICE_FLAG_LEGACY_BARRIERS 0x2u` (0x1 stays reserved for NO_ROBUST: refused like any unknown bit;
  `DEVICE_FLAGS_ALL` mask in `abi.c3`). Caps `ENHANCED_BARRIERS` = active model, not adapter support. Vulkan / NONE:
  flag accepted, no effect, bit 0.
- D3D12 open: `OPTIONS12.EnhancedBarriersSupported` + QI `ID3D12Device10` → enhanced unless flag; INFO line names the
  model and reason. Lists QI `ID3D12GraphicsCommandList7` (failure = INTERNAL + ERROR). Bindings already generated
  (no generator change).
- Mapping (`barrier.c3 cmd_barrier_enhanced`, one `Barrier` call, up to 3 groups: texture / buffer / global):
  - sync from access + stages (shader-visible access with stage 0 → `ALL_SHADING`: legacy meaning "any shader"); sync
    NONE → access `NO_ACCESS`.
  - access bits → `D3D12_BARRIER_ACCESS_*` (buffer STORAGE_READ alone → SHADER_RESOURCE, as legacy); texture layout by
    priority: storage → UNORDERED_ACCESS, RT, DS write, DS read, sampled → SHADER_RESOURCE, copy src / dst, else
    PRESENT.
  - texture `before` 0 → layout UNDEFINED, access-before forced NO_ACCESS. DISCARD → layout-before UNDEFINED +
    `D3D12_TEXTURE_BARRIER_FLAG_DISCARD` when after is RT / DS write / UAV (the layouts the flag allows).
  - buffers: whole range (offset 0, size `UINT64_MAX`); UPLOAD / READBACK buffers skipped (no state on either model).
- Resources: enhanced path creates textures via `CreateCommittedResource3`, initial layout COMMON (call: same start as
  legacy COMMON, so the tracking rules match); buffers keep `CreateCommittedResource` (buffers have no layout).
- Open call: shared native device per adapter fixes the model at first open; a later device asking for the other model
  → UNSUPPORTED + one WARNING (not a second D3D12 device: live-object check across devices gave false leaks).
- WARP supports enhanced barriers (this box): both models run there too; gate accepts legacy + SKIP line if a WARP lacks
  it. Tests print `barrier model: enhanced|legacy|native`; `RHIFT_TEST_DEVICE_FLAGS=legacy_barriers` ORs the flag.
- Measured (debug layer, 0 errors, all goldens compared, both models, WARP + 5090): command 151, golden 154 (5 goldens),
  present 2384, device 129; GBV (5090) command clean both models. Vulkan 5090 (sync validation): device 104, command 151.
- Gate: D3D12 step runs command + golden + present (static) again under LEGACY on each adapter and asserts each run's
  model; GBV step adds a D3D12 LEGACY row. Floors = measured: abi_test 1293 → 1367; D3D12 device 129, command 151,
  golden 154; Vulkan device 104, command 151, golden 153; GBV 132 → 151; lavapipe (gate's WSL run) device 103, command
  151, golden 153. D3D12 present 2050 → 2052: measured 2384 (+2 model checks) minus H0d's optional-mode + minimize
  slack.
- Lead: 2.4f merged meanwhile (golden count 6, `additive`): golden floor + `goldens 5 compared` strings need the merge
  bump; re-run `python tools/bindings/abi.py` after merge (both touch rhift.h).
- `committed_create` is the only D3D12 resource-create path (grep: no placed / reserved), so every enhanced-path
  texture starts in layout COMMON.
- Untested: an adapter without enhanced barriers (only via the flag); enhanced aliasing / split barriers (not in the
  ABI); buffer barriers on sub-ranges.

### 2.4g P (contracts + reserves text: F1-F4, F6, F8, F13-F15, F17, B8, B11, H0-15/29/31-34)
- Renames, same layout (abi.py regen; pin diff = these only, no offset change): `RhiftFenceOp.reserved0` u64 @16 →
  `stages` u32 @16 + `reserved0` u32 @20 (F2); `RhiftBufferDesc.reserved0` @20 → `flags` (F6). New defines:
  `RHIFT_BUFFER_FLAG_CONCURRENT 0x1` / `DEDICATED 0x2`, `RHIFT_TEXTURE_FLAG_CONCURRENT 0x1` / `DEDICATED 0x2`,
  `RHIFT_DEVICE_FLAG_NO_ROBUST 0x1` (all reserved → UNSUPPORTED; existing checks already refuse them: buffer
  `d.flags`, texture `TEXTURE_FLAGS_ALL`, device `d.flags`). `RHIFT_MAX_SWAPCHAIN_IMAGES` 3 → 8.
- Code: `MAX_IDLE_QUEUES` 8 → 12 (`queue.c3`, F1 / X8); `backend_device_open` + the 4 backend `device_open`s take
  `DeviceDesc* desc` after `adapter_index` (F8; after the H0b merge D3D12 reads `desc.flags` LEGACY_BARRIERS). Swapchain arrays (core `Swapchain`, Vulkan images /
  present semaphores / ACQUIRE_RING 9) follow the constant; D3D12 bufferCount ≤ 8 < DXGI max 16.
- Header texts: F1 + F3 (queue block), F2 + F4 (FenceOp block), F6 (flag block), F8 bit ranges + F17 (device flags
  block), F13 + H0-34 (DeviceDesc capacity comment), F14 / F15 / H0-15 / H0-32 + allocator thread safety (top rules;
  "first waits (bounded)" → "may wait (bounded)" ×6), H0-29 (frames_in_flight), H0-31 (UB bind entry), H0-33 (pool
  block), B8 (pipeline blob block). B11 in m1-d3d12-t0.md 1.13 + §Format.
- Open call (F4 shape): text only; `RhiftFenceDesc` is a new struct with a new entry (4.3 appends both post-freeze), so
  nothing to reserve now. `max_timeline_delta` named as a 4.3 caps tail (u64: does not fit today's u32 reserved0).
- Open call (F2 signals): `stages` must be 0 on a signal (stricter now, can relax later).
- Open call (F13 / H0-34 wording): D3D12 heap pair is per NativeDevice = per adapter per INSTANCE
  (`NativeInstance.devices[]`); the ID3D12Device itself is per process, so two instances share it (removal = LOST for
  both) but each has its own heap pair / queues / objects. Text says exactly that.
- Open call (H0-31): Vulkan has no 256-B rounding and no robustness, so "reads past range stay inside the buffer" is
  D3D12-only; header states host contract (read inside `range`) + the D3D12 guarantee, Vulkan past-range = OOB until
  ROBUST.
- Open call (B8): no blob feature scan exists (`pipeline.c3` checks the container only); text = rule + "lands M3 3.2";
  NONE runs the same scan then (NONE tests catch feature leaks too).
- Open call (B11): 96-B header had 4 B pad, a u64 does not fit → v1 header 104 B, `features` @24 (8-aligned after
  driver version), rest shifted; 1.13 unbuilt so still v1.
- Open call (F8 device_open arg): `DeviceDesc*` (not just flags) so features / later tails reach backends with no
  further signature change. H0b (parallel) changes the same signature to `uint flags` + `device.c3:15`
  `DEVICE_FLAGS_ALL`: lead merge = keep `desc`, H0b reads `desc.flags`; `DEVICE_FLAGS_ALL` must exclude 0x1.
- Tests: abi_test: features bit 0 / 15 / 16 / 21 / 31 / 32 / 47 / 48 / 62 / 63 → UNSUPPORTED; NO_ROBUST + unknown
  device flag → UNSUPPORTED; buffer flags 0x1 / 0x2 / 0x4 → UNSUPPORTED + offset; texture flags via the new names;
  FenceOp offsets + stages ≠ 0 (UNSUPPORTED, but any fence op is until 4.3: not a real proof of the stages check);
  NONE swapchain image_count 8 OK (acquire reports 8), 9 INVALID_ARG. gpu/present.c: MAILBOX must be OK on Linux
  software Vulkan (lavapipe X11) as well as D3D12.
- Measured: lavapipe X11 MAILBOX now OK (frames + resize; was refused by the cap of 3): gpu_present 1403 → 1709
  checks, IMMEDIATE OK too. abi_test 1572 (Windows + Linux). Gate 20/20, `-Hardware` 22/22 GREEN (incl. WSL lavapipe).
- Floors: abi_test 1475 → 1572 (check.ps1, check-linux.sh); lavapipe present 1090 → 1400 (check-linux.sh: measured
  minus the optional IMMEDIATE run, 305). Windows Vulkan present floor unchanged (5090 MAILBOX stays optional).
- Untested: `stages` check alone (masked by fence ops UNSUPPORTED); 8-image swapchain on real D3D12 / Vulkan (NONE
  only).
- Follow-up (self-review): FenceOp `stages` bits named as pipeline stages defined with fences (not RHIFT_STAGE_*
  shader stages); F14 text no longer lists bind group entries (groups are checked refs: STALE_HANDLE at draw /
  submit); §Threading bullet now carries the requirements rules it lacked (submit / present host-synchronized per
  queue, no library threads). layout_abi floor 160 / 10 / 40 → 974 / 46 / 243 (check.ps1). m3-t1 B11 "fits in the
  pad" corrected.
- Merge with H0b (master 5678b5f): device_open keeps `desc`, D3D12 reads `desc.flags`; one device-flags block (NO_ROBUST 0x1 reserved, LEGACY_BARRIERS 0x2); `DEVICE_FLAGS_ALL` = LEGACY_BARRIERS only. Merged counts: abi_test 1584 (floor 1572 → 1584), layout_abi 975 / 46 / 244 (floor raised), lavapipe present 1711. `-Hardware` 22/22 GREEN.

### 2.4h P (B6 draw ids exclude base, B7 Vulkan T0 floor, F12 heap probe, base_vertex golden)
- B6: `SV_VertexID` / `SV_InstanceID` exclude `first_vertex` / `first_instance` on every backend (rhift.h `cmd_draw`
  text); streams still fetch WITH the base. Lane S: `VERTEX_ID` key maps to `SV_VertexID` on SPIR-V too (Slang lowers
  it to `VertexIndex - BaseVertex`); `fixups.check_draw_ids` refuses a SPIR-V blob reading VertexIndex / InstanceIndex
  without its BaseVertex / BaseInstance (raw `SV_Vulkan*ID` = red, `<file>:<entry> [spirv]: SPIR-V: ... id read
  without its base`). D3D12 excludes natively: confirmed by the golden's analytic compare on WARP + 5090.
- B7: `t0_floor(T0Facts*, missing)` pure (unit `tests/unit/vk_floor_test.c3`: met, each piece alone, queue family):
  Vulkan11 `shaderDrawParameters`, 1.0 `fullDrawIndexUint32`, `viewportBoundsRange` covers [-32768, 32767] (NaN
  refused), `maxViewportDimensions` ≥ 16384, a graphics|compute queue family (graphics-only fallback dropped). Both
  features enabled at device creation. D3D12 side: `$assert`s on D3D12 viewport bounds = `RHIFT_VIEWPORT_MIN/MAX` and
  render-to-buffer width ≥ 16384. 5090 + lavapipe still FLAG_T0.
- F12 probe (`probes/f12_heap_coexist/run.ps1`, throwaway): spec = heap mode is a per-pipeline / shader-object flag
  (`*_DESCRIPTOR_HEAP_BIT_EXT`, null layout), no `VkDeviceCreateInfo` rule, draw / dispatch VUIDs keyed on the bound
  pipeline. Runtime: RTX 5090 (621.14, 1.4.357) set, heap, set dispatches on one device + one command buffer, 0
  validation errors → coexistence YES. lavapipe (LLVM 20.1.2, 1.4.318): extension absent (descriptor_buffer only),
  tier 2 skipped. F12 answer: per-layout flag stands.
- Golden `base_vertex` (tolerance 0): `cmd_draw(3, 3, 5, 7)`, junk vertices outside 5..7, `vs_ids` compares vertex id
  vs uv.x and shifts per instance id. Identical on WARP, 5090 D3D12 + Vulkan, lavapipe. Goldens 6 → 7.
- Floors (measured): golden 172 / 173 → 193 (check.ps1 D3D12 + Vulkan, check-linux.sh). Others unchanged.
- Open call (S key): kept the `vertex_id_semantic` key (now `SV_VertexID` on both targets) instead of removing it:
  no consumer churn.
- Open call (viewport floor): bounds checked as ≥ 32767 high end (Vulkan reports the range max as float, spec minimum
  is [-32768, 32767] for 16384 dims); low end ≤ -32768.
- Untested: viewport widths between 16384 and 65535 (core accepts up to 65535, floor only promises 16384: no test
  asks for more); `vkCmdBindResourceHeapEXT` + a real heap-bound shader in the probe (empty shader only); lavapipe
  heap coexistence (no extension).
