# Scene capacity — 1.5H3

Status: design 2026-11-13 (research lane). Builds on 1.5H (`w15/15h`: `src/ui/elements/storage.c3` stable VM
buffers, `TreeLimits`). Line refs = master unless marked 15h; builder re-greps after 1.5H merges. Starts after 1.5H merge.

## Problem
- `ui::Scene` = one flat paint-order array of 132 B `gpu::Quad` (`src/render/primitives.c3:23-33`). Every kind shares
  it: rect/rounded (mode 0), sprite (1), path triangle (2), shadow (3/4), border (5), underline (6), subpixel glyph (7),
  A8 glyph (8), pattern/gradient (paint_mode). Inline `Quad[8192] quads` + `bool[8192] device_quads` + `Element[64]
  elements` (`src/ui/scene.c3:12-27`) → 1.09 MB/Scene; 2 Scenes/Tree (`elements/tree.c3:390-391,485-486`, swap `:1009`).
- 100k-node frame (FW-D/FW-F target) paints > 8192 quads → `SCENE_FULL` → frame aborted every time.
- Inline `count == quads.len` checks in 17 files: `scene.c3:77,89,106,112,140,145,158,171`, `corners.c3:81`,
  `gradient.c3:67`, `pattern.c3:47`, `shadow.c3:103`, `underline.c3:43`, `path/paint.c3:25`, `path/aa_scene.c3:21,49`,
  `glyph_sprite.c3:39,119`, `line_glyphs.c3:64`, `styled_glyph_paint.c3:43`, `scene_scale.c3:14`, `cache_packets.c3:11`,
  `views/cache_paint.c3:10`.
- **Growth blockers** (also per-frame cost now):
  - `glyph_line` / `styled_glyph_line` / `glyph_sprite` heap-allocate a zeroed staging array of all remaining room on
    every call (`line_glyphs.c3:66`, `styled_glyph_paint.c3:53`, `glyph_sprite.c3:120`) → 1 MiB per text line today,
    ≈132 MB per line at 1M cap.
  - `batch.bytes = staged.len*132` charges that array to the 32 MiB emoji staging budget (`emoji_bitmap.c3:9,54`) →
    instant `TEXT_FULL` at large cap.
  - `reset` zero-fills full `device_quads`, O(cap) (`scene.c3:69`).
- Renderer: vertex buffer fixed `Quad::size * QUAD_CAPACITY` = 1,081,344 B (`render/wgpu/renderer.c3:291-295`);
  `validate_scene` rejects > 8192 (`primitives.c3:35,186`); CPU staging scratch already doubles (`renderer.c3:474-485`).
  One instanced pipeline + subpixel pipeline; batches split on page/subpixel change, paint order kept (`renderer.c3:547-560`).
- View cache: per-view `CACHE_QUAD_LIMIT 512`, patches 512 / 16 MiB (`views/cache_values.c3:9-12`), stack scratch
  (`cache_packets.c3:12,22,75`). Over limit = soft skip `QUAD_BUDGET`.

## Upstream (pin f0d896f2)
- `Scene` = one `Vec` per kind (shadows, quads, paths, underlines, mono/subpixel/poly sprites, surfaces) +
  `paint_operations` (replay), `BoundsTree` draw order, `layer_stack` (`crates/gpui/src/scene.rs:41-53`). `clear` keeps
  capacity (`:57-69`); `insert_primitive` culls empty clips (`:87-139`); `replay(range, prev)` (`:141-149`); `finish`
  sorts per kind (`:151-163`); `batches` merges by order (`:172-191`). No caps.
- DX renderer: per-kind instance buffers starting small (quads 64, mono/subpixel 512, poly 16, paths 32,
  shadows/underlines 4; `crates/gpui_windows/src/directx_renderer.rs:944-998`), grow `next_power_of_two`, capped
  `MAX_INSTANCE_BUFFER_SIZE` 256 MiB per kind (`:30,1130-1161`); over → `ensure!` error, draw fails. Never shrinks.
- Since pin (checked 2026-11-13, f0d896f2 → 83df5df6): scene.rs commits = #66809, #66810, #66811, #66898, #66896
  (#66806/#66807 shader-only).
  - #66809 path tiles: `paths` → `PaintedPath` {order, bounds, `Rc<PathTiles>`, paint}; `append_to` flattens to paints/
    curves/tiles (`scene.rs#L1063-L1153` @83df5df6). Port → separate growable arrays reserved together (1.5P), not Quad array.
  - #66810 batching: `Layer` ranges, `push_layer()` no bounds, primitives cloned into kind Vecs at outermost pop, one
    BoundsTree insert per layer, `max_shared_kind` order reuse (`#L41-L64`, `#L141-L198`). No cap impact (no BoundsTree here).
  - #66811 depth overdraw: `quad_depth` (≤ 2^24−1 quads, `#L345-L353`); `insert_quad` splits rounded/bordered quad into
    1 interior + 4 strips (window.rs `#L5078-L5165`) → up to 5 quads per paint_quad if ported; size `QUAD_LIMIT` then.
  - #66898 sort: `(u64 key, u32 index)` sort + cycle permute in `finish` (`#L247-L342`). No impact (paint order, no sort).
  - #66896 SVG animation: `animations` side table, `advance_animations` mutates presented sprites without rebuild
    (`#L86-L128`) → trim must never touch presented Scene (staging-only, §6 holds); replay must carry side table if ported.
  - Unchanged: `clear` keeps capacity; primitive stored twice (paint_operations + kind Vec); no Scene caps.
- gpui_wgpu (pin = head except path reserve): ONE shared instance buffer for all kinds (`wgpu_renderer.rs#L1592-L1630`),
  initial 2 MiB, max = min(`max_buffer_size`, `max_storage_buffer_binding_size`, 256 MiB) (`#L19`, `#L1227-L1245`);
  growth max(2×cap, pow2(req)) clamped, new buffer mid-frame, no copy (`#L2024-L2064`); path paints/curves/tiles
  reserved together (`#L1786-L1793`); over cap → `ensure!` error, frame not presented, fails every frame, not a device
  error (`#L1374-L1388`); never shrinks. WebGPU default `maxStorageBufferBindingSize` 128 MiB: our 132,000,000 B fits
  (matters if moving vertex → storage buffer).
- gpui_windows DX head: still per-kind pow2, 256 MiB/kind, `checked_mul` guard added (`StructuredBuffer::ensure_capacity`
  `#L1104-L1166`); path buffers → path_tile 64 / curves 256 / paints 64; opaque pass reuses quad buffer.
- Perf PR claims (not re-measured): #66806 vertex-shader clipping (no number); #66807 −15% M4 Max painting; #66810 batches
  20 → 4; #66811 HD 4600 GPU −47..−70%; #66898 `finish` −50..−55%; #66809 painting −79% GPU, strokes 2–8× CPU slower.
  → W4B candidates; #66811 biggest.
- Divergences kept: unified Quad array; paint order, no `BoundsTree`/sort; replay copies quads. Per-kind split/reorder
  → W4B only if measured.

## Approach
1. **Shared stable buffer** (node-storage D10): lift 1.5H `@stable_reserve/commit/ensure/clear/release` + commit
   counter (15h `storage.c3:31-78,286-299`) to `src/ui/stable_buffer.c3`, module `ui::stable`; neutral
   `stable::CAPACITY` mapped by callers (elements → `CAPACITY`, scene → `SCENE_FULL`).
2. **Scene storage**: `quads`, `device` (char flags), `elements` = stable slices reserving `limit` lazily on first emit
   (`limit` 0 → `gpu::QUAD_LIMIT`). Invariant `count ≤ quads.len (committed) ≤ limit`. `Scene.reserve(sz n) ->
   gpu::Quad[]?` = committed writable tail; over limit → `SCENE_FULL` before write. Emitters bump `count` only on
   success (atomic). Addresses never move → tail slices and `&quads[i]` (`shadow.c3:140`) survive growth. Glyph paths
   stage into tail, no heap staging; emoji budget counts pixels only. `reset` clears flags `[:count]`. `Scene.close()`
   releases buffers + `images`; `ui::new_scene(limit)` / `ui::free_scene`; `ui::scene_live_count()`.
3. **Tree**: `TreeLimits.quads` (default `QUAD_LIMIT`, legacy 8192) → both Scenes. Over → `SCENE_FULL` in paint;
   staging discarded, committed Scene/hits/text untouched (`tree.c3:940-955,1009`).
4. **View cache**: replay via `reserve` (`cache_paint.c3:10-11`); capture/import scratch heap by count;
   `CACHE_QUAD_LIMIT` 512 → 8192.
5. **Renderer**: `gpu::QUAD_LIMIT = 1_000_000` (`$assert` 132,000,000 B ≤ 128 MiB D3D12 floor and ≤ 256 MiB WebGPU
   default `maxBufferSize`). Per renderer `quad_limit = min(QUAD_LIMIT, maxBufferSize / 132)` via `wgpuDeviceGetLimits`
   (allowlist `tools/bindings/wgpu.py:20-37`, regen `generated/raw.c3`). `validate_scene` uses it; `QUAD_CAPACITY` 8192
   = initial GPU buffer. Growth: fallible `upload_scene` creates `pow2 ≥ n` buffer (min 8192, clamp limit) inside frame
   error scopes, validates, then releases old; failure → frame dropped, old kept, `out_of_memory_errors`++. Recovery +
   `Offscreen` restart at 8192 (`device_recovery.c3:20-24`, `readback.c3:57`). Diagnostics `quad_buffer_capacity`,
   `quad_buffer_grows`, `last_batches`.
6. **Trim** (beyond upstream): Scene or GPU buffer under 1/4 committed for 300 frames → shrink to
   `max(8192, pow2(peak))`; Scene decommit (staging Scene only, at `paint` start); GPU recreate between frames.

## Caps after 1.5H3
| Cap | Default | Over cap |
|---|---|---|
| Scene quads / elements | `TreeLimits.quads` ≤ 1,000,000 | `SCENE_FULL`, frame atomic |
| Renderer per draw | min(1M, maxBufferSize/132) | `INVALID_SCENE`, no upload |
| GPU buffer growth | pow2, OOM | frame dropped + counter, old buffer kept |
| VM commit (OS OOM) | — | vm fault propagated, frame atomic |
| View cache per view | 64 nodes / 8192 quads / 512 patches / 16 MiB | soft skip |
| Text atlas 2048×1024 A8 (`text/atlas.c3:6-7`) | — | `TEXT_FULL` (unchanged) |
| Image atlas 512² + 7 pages/64 MiB (`assets/image.c3:7-13`) | — | `image::CAPACITY` (unchanged) |
| Shaped glyphs/line 8192, layers/glyph 64, emoji 32 MiB | — | `TEXT_FULL` (unchanged) |
| Path triangles 8192/path, AA placements 64 | — | owned by 1.5P |

## Ownership + lifetime (main thread; explicit; no memory-safety claim)
Scene owns buffers; `close` releases; assignment never clones. `Tree.quads()` borrows committed Scene until next commit;
trim touches only staging Scene. GPU buffer replaced between frames; wgpu keeps old alive for in-flight commands.
Runtime bounds checks stay on in optimized builds.

## Format / API
No persisted format, no native ABI; Quad 132 B, WGSL unchanged; 1 private wgpu binding added. Public: `Scene.quads`
fixed array → slice (`.len` = committed; guard `rg "quads\.len" src/ui` empty); `Scene.limit`, `reserve`, `close`,
`new_scene`/`free_scene`; `gpu::QUAD_LIMIT`; `QUAD_CAPACITY` re-meant; `TreeLimits.quads`. Docs: SPEC §I, port-map divergence.

## Security review
Not required (app-authored, no parsing/persistence). Step 5 self-reviews size math (`n*132` overflow, pow2 loop ends at
limit, limit before alloc). FW-D review re-checks caps for bundle-authored trees.

## File map
New: `src/ui/stable_buffer.c3`; `tests/unit/{stable_buffer,scene_capacity}.c3`; `tests/focused/scene_capacity_perf.c3`;
`tests/renderer/scene_capacity_pixels.c3`; `tools/check-scene-capacity.ps1` (DX12 + Vulkan offscreen, after
`check-backend-pixels.ps1`; memory via `tests/platform/windows/process_memory.c`); `docs/scene-capacity-results.json`.
Modify: `src/ui/{scene,scene_scale,corners,gradient,pattern,shadow,underline,opacity,glyph_sprite,line_glyphs,
styled_glyph_paint,emoji_bitmap,cache_packets}.c3`, `src/ui/path/{paint,aa_scene}.c3`,
`src/ui/views/{cache_paint,cache_values,cache_piece_values}.c3`, `src/ui/elements/{tree,storage}.c3`,
`src/render/primitives.c3`, `src/render/wgpu/{renderer,frame_errors,device_recovery,readback,generated/raw}.c3`,
`tools/bindings/wgpu.py`; tests `tests/unit/{border_dash,corners,gradients,shadows,paths,path_aa}.c3`,
`tests/support/force_width.c3`, `tests/focused/renderer_staging.c3`, ~80 `mem::new(ui::Scene)` sites → `new_scene`/`free_scene`.
Lead registers tests in `tests/unit/runner.c3` + `tests/support/main.c3`.

## Steps (one session each)
1. [O] **Baseline + upstream check.** Harness N box quads 1k/4k/8192 + 64-label text frame; per phase -O1 best + mean
   of 5 warm frames (paint, `scale_output`, `validate_scene`, `stage_scene`, write, encode/submit, GPU wait); private
   bytes + working set; heap allocs per warm frame (expect 1 MiB/glyph line); batch count opaque ClearType frame; list
   5 post-pin scene.rs commits + gpui_wgpu buffer policy. Check: JSON committed; reruns within 10%.
2. [S] **Lift stable buffer** (skip if 1.5H2 did). Check: 1.5H suites unchanged; `stable_buffer.c3` at limit/limit+1 →
   `CAPACITY`, pointer stable across growth, zeroed first commit, release, commit counter.
3. [O] **Scene core + emitters.** Approach 2; 8 cap tests use small limits. Check: `scene_capacity.c3` per-emitter
   table (quad, rounded, sprite, shaped_run, shadow, border, gradient, pattern, underline, path, path_aa, glyph_line,
   styled_glyph_line, add) at limit 16/17 → `SCENE_FULL`, count + flags + bytes unchanged; glyph line beyond 8192
   succeeds; warm `glyph_line` 0 heap allocs (fails on old); emoji line no `TEXT_FULL` from quad bytes; `rg` guard;
   unit suites green.
4. [S] **Tree + view cache + migration.** `TreeLimits.quads`; cache via reserve + heap scratch; 80 test sites; runner
   asserts `scene_live_count()==0`. Check: limit 100k — frame A 100k commits, B 100k+1 → `SCENE_FULL` with committed
   hash/hits/text = A, C commits; cached view 2000 quads replays identically ×3; view-cache, anchored, deferred,
   internal_drag, opacity suites.
5. [O] **Renderer growth + 100k on DX12.** Approach 5 + diagnostics + growth-failure seam. Check:
   `check-scene-capacity.ps1` DX12 then Vulkan (no adapter = explicit skip): 316×316 boxes (3 px, distinct colors) →
   every 97th + last box exact, capacity 131072; `quad_limit+1` → `INVALID_SCENE`, buffer unchanged; injected growth
   failure → frame dropped, capacity kept, next capture equal; recovery restarts 8192 and regrows; `renderer_staging`,
   `backend-pixels`, `renderer_recovery`, `shared_devices` green; size-math self-review noted.
6. [O] **Trim.** Check: 1M spike then 300 small frames → scene + GPU bytes back to floor; no trim while ≥ 1/4;
   borrowed `Tree.quads()` valid until commit.
7. [O] **Measure + phase gate.** 1k/10k/100k/1M boxes + W2 100k if node-storage step 1 landed. Hard: 0 heap allocs +
   0 stable commits per warm frame (atlas upload excluded); ≤ 8192 quads p50 CPU within 5% of baseline; 100k bytes ≤
   3 × 132 × pow2(n) + 2 MiB; 100k paint→submit ≤ 1.2 × linear baseline or W4B item with numbers. Gates:
   `check-runtime`, `check-portable -Fast`, focused, `check-backend-pixels`, `build-prototype --headless
   --hidden-verify`. SPEC §I, port-map, implementation notes.

## Verification
Focused `-Fast` while editing, `-O1` full each step. Caps at limit and limit+1, frame intact. New guards fail on old
code. GPU claims only from DX12/Vulkan offscreen runs; skip ≠ pass. Memory = commit charge + working set. No
platform/IME/a11y qualification claimed.

## Risks
`quads.len` meaning flip (rg guard + per-kind table). D3D12 128 MiB floor / downlevel lower `maxBufferSize` → logged,
`INVALID_SCENE`. Upload 132 MB/frame at 1M, O(n) `validate_scene`, full atlas re-upload (`renderer.c3:508-523`) →
measured, W4B. ClearType interleave ≈ 2 draws/label (no reorder) → W4B. 132 MB address reservation per Scene (x64 fine;
note for 32-bit/wasm). 1.5H drift.

## Interactions
1.5H2: shares `stable_buffer.c3`, touches `tree.c3`/`storage.c3` → one lane at a time; reuse `process_memory.c`.
1.5P (`path-coverage.md:114-119,173,262-263`): path tiles via `reserve`; `Scene.path_curves` stable buffer (cap 131072,
`SCENE_FULL`); curve storage buffer pow2 growth ≤ `maxStorageBufferBindingSize`; 1.5P steps 4-5 after step 5 here.
2.5B (`blend-layers.md:67-68`): `Group[64]` ranges index grown array; after this phase. W4B: perf PRs, dirty-range
upload, atlas re-upload, per-kind buffers/reorder from step 7 numbers.

## Open calls (defaults taken; user approved 2026-11-13)
- D1 stable VM (address stability, shared primitive) vs realloc.
- D2 `QUAD_LIMIT` 1,000,000 = 132 MB, not upstream 256 MiB per kind.
- D3 `TreeLimits.quads` field. D4 GPU buffer starts 8192, pow2 growth.
- D5 unified Quad buffer; per-kind split only if W4B measures need. D6 trim after 300 frames under 1/4, floor 8192.
- D7 paint order, no `BoundsTree`. D8 `CACHE_QUAD_LIMIT` 8192.
- D9 glyph staging into Scene tail; emoji budget pixels only. D10 lazy reserve + `close` + live counter.
- D11 OS commit failure propagates vm fault. D12 no host clamp of `TreeLimits.quads` to renderer limit → `INVALID_SCENE` + log.

## Follow-ups (backlog)
Dirty-range / mapped upload; `validate_scene` cost; text atlas pages; per-kind buffers + reorder; view-cache node
limit; 1.5P curve buffer on this primitive.

## Implementation notes
(filled in when done)
