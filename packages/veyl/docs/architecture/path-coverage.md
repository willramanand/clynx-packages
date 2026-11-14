# Path coverage: winding-number tiles (upstream #66809) — 1.5P

Status: design 2026-11-13 (research lane). Ports Zed PR [#66809](https://github.com/zed-industries/zed/pull/66809)
"gpui: Improve path rendering", merge `ffe0fa29e41ee16c948ccbc312edd304b9bf7a3f` (2026-11-12, base `0913021a`).
Pinned whole tree stays `f0d896f2`. Closes the path edge-AA gap (`docs/port-inventory.md:81`) and the undocumented
path-AA divergence (`docs/reviews/upstream-drift-2026-11-13.md` §Undocumented divergences 2).

## Problem
- Two path modes, neither matches upstream:
  - `Scene.path` = binary triangle coverage: 1 quad per Lyon triangle, mode 2, edge test `quad.wgsl:39-54,310-317`,
    CPU twin `src/ui/path/coverage.c3:3-14`. Aliased edges.
  - `Scene.path_aa` = opt-in CPU A8 mask (`src/ui/path/aa_scene.c3:34-101`): tiny-skia at 4x, 4x4 resolve → 16x16
    effective (`native/path/src/aa.rs:6-46`).
    - Key = scale + fractional phase (`aa_values.c3:9`) → sub-pixel scroll/animation re-rasterizes.
    - Cache 8 masks / 4 MiB per Path (`aa_values.c3:5-6`); temp up to 32 MiB (`aa.rs:37`).
    - Mask ≤ 2048x1024 (`aa.rs:16`, `aa_backend.c3:7`) → large paths cannot be AA'd.
    - Shares text A8 atlas, 64 placements (`aa_scene.c3:4,80`) → competes with glyphs.
- Tessellation: Lyon 1.0.16 behind private ABI 2 (`native/path/src/lib.rs:38-113`); 256 commands, 8192 triangles
  (`lib.rs:12-13`, `src/ui/path/builder.c3:4-6`); pin `native/path/pin.json` (lyon_tessellation 1.0.16, lyon_geom 1.0.17).
- Upstream (after pin) dropped Lyon tessellation + 4x MSAA for analytic winding coverage. Our pin and
  `docs/paths.md:47-60` describe neither. Drift grows with each upstream path change.

## Upstream algorithm (at `ffe0fa29`; blob ids in §Pin plan)
Outline `crates/gpui/src/path_builder.rs`:
- `build` → `outline` → `(Vec<PathCurve>, FillRule)` (`:284-304`). Fill: lyon events → `Outline` (`:367-385`).
- Stroke: lyon path → `tiny_skia_path` (`:559-577`) → optional dash `StrokeDash::new(array,0)` → stroke → outline;
  stroke rule always NonZero (`:306-365`); `STROKE_RESOLUTION_SCALE = 2` (`:556`). Odd dash arrays repeated once
  (`:149-162`); invalid dash strokes undashed (`:316-318`).
- `Outline` (`:414-490`): any non-finite point fails whole path (`:423-428,483-489`); cubic → quadratics at fixed
  tolerance 0.25 logical px (`:455-475`); `move_to` and `into_curves` close every contour.
- `PathCurve::push_monotone` (`:518-541`): split at extrema (`for_each_monotonic`), clamp control into endpoint box,
  orient downward with `sign` ±1 (`downward` `:543-549`), keep horizontal curves.
- Curve form `p0,p1` + power basis `a = p0-2c+p1`, `b = 2(c-p0)` (`:492-516`); lines `a = 0`.
- Options now GPUI types (`:22-60`): `StrokeOptions{line_width, line_cap (single), line_join, miter_limit}`,
  `FillOptions{fill_rule}` (default EvenOdd). No tolerance.
- `Path{curves: Arc<[PathCurve]>, even_odd}`; `bin(scale)` (`:387-411`).

Binning `crates/gpui/src/path_winding.rs` (842 lines; module doc `:1-26`):
- `MARGIN = 0.5 + 1/256` (`:34`). `bin(curves, even_odd, scale)` (`:101-133`), thread-local `Binner`:
  - `scale`: curves → device px; min/max/length (`:221-237`).
  - `Grid::covering`: floored at min − MARGIN; non-finite → skip + `log::warn` (`:486-501`).
  - `cell_size`: power of two ≥ 16, grid ≤ 4096 cells; cost `listings*(320+area) + empty*95` (`:135-178`).
  - `find_spans`: each curve listed in every row/column span within MARGIN; key = `ordered_bits(min_x) << 32 | idx`;
    backdrop step goes to first cell right of span when curve crosses row top (`:239-276`).
  - `fill_cells`: counting sort, per-cell keys sorted by min x (`:278-307`).
  - `merge_cells`: row prefix-sum backdrop; cells without curves solid if filled; else `Measure` trims quad to
    curves ± MARGIN (`:550-623`); equal (backdrop, list) runs merge across row then down; each tile copies curves
    once, curve box dilated `MARGIN + 1/16` (`:309-423`).
- `PathTiles.retain_visible(mask)` culls (`:89-98`). `PathCurve::{crosses (half-open), endpoints, x_range, x_at_y}`,
  `monotone_quadratic_root` (`:625-703`).
- Tests (`:705-842`): `rectangle_is_nine_tiles`, `huge_path_paints_only_visible_tiles`, `overflowing_paths_are_skipped`,
  `non_finite_point_fails_path`, `endpoints_balance` (shared endpoints bit-identical, else streaks).

Scene + shader:
- `scene.rs:781-883`: `PathCurve` 40 B (`p0, p1, a, b: vec2`, `sign: f32`, pad); `PathPaint{bounds, content_mask,
  color: Background, even_odd}`; `PathTile{paint, curve_start, curve_count, backdrop: i32, top_left, bottom_right,
  reference, curves_top_left, curves_bottom_right}`; `PaintedPath::new` bins each paint, culls by content mask,
  dilates bounds by MARGIN; `append_to` rebases `curve_start`.
- `window.rs:5098-5111` `paint_path`: scale, content mask, element opacity; re-bins every paint (caching deferred in PR).
- `crates/gpui_wgpu/src/shaders.wgsl:1059-1222` (storage buffers; `path_paint_base`/`path_curve_base` `:80-84`):
  `vs_path_tile` clamps tile quad to content mask; `fs_path_tile`: center outside curve box + solid → full fill; else
  backdrop + loop listed curves (early exit when sorted min x ≥ center + 0.5); `add_curve_winding` leftward + upward
  rays, crossing within ½ px counts fractionally; `correct_for_endpoint` moves backdrop from reference corner to pixel.
  Coverage = `max(|winding·weight| / Σweight, min(|wx|, |wy|))` → even-odd triangle wave or saturate.
- Coverage math adapted from Eric Lengyel's Slug shader. HLSL twin `gpui_windows/src/shaders.hlsl:1019-1110`.
- Cargo: drop lyon (tessellation); add `lyon_path = 1.0.19`, `tiny-skia-path = 0.11`. Lock: lyon_path/lyon_geom
  1.0.19, tiny-skia-path 0.11.4.
- PR: GPU time −79–81% vs MSAA (HD 4600); fill build ≈ same; strokes build 2–8x slower (1000-pt scribble 1.5 ms vs 0.2).

## Our pipeline (file:line)
- Builder `builder.c3:4-72` (256-command array, start/end caps, tolerance, ±1e6) → `backend.c3:14-33` → `raw.c3:2-12`
  (ABI 2) → `lib.rs:38-113` Lyon fill/stroke + own dashes `dashes.rs` (lyon_algorithms) → triangles + bounds →
  `Resource{triangles, bounds, aa}` (`ownership.c3:3`).
- Paint `paint.c3:4-31` (1 Quad/triangle, mode 2); `aa_scene.c3` mask → atlas → 1 device Quad (mode 0,
  `quad.wgsl:330-331`); custom `elements/custom.c3:161-167`, `elements/path_aa.c3:3-8`.
- Renderer: one instanced quad pipeline; 132 B `Quad` = 8 float4 (`render/primitives.c3:23-33`); 3 bindings
  (`renderer.c3:242-258`); batch split by image page (`renderer.c3:558`). `Scene` 8192 quads + `device_quads`
  (`ui/scene.c3:12-27`). View cache replays copied quads (`ui/views/cache_paint.c3:11`).

## Options
| | A: port winding tiles (CPU bin + WGSL) | B: keep CPU masks, improve | C: CPU bin + CPU winding → A8 masks |
|---|---|---|---|
| Upstream parity | Same algorithm; drift ports directly | Divergent; drift grows | Binning matches; raster divergent |
| Quality | Analytic per device px, any size, no atlas cap | 16x16 SSAA; 2048x1024 cap | As A, capped |
| CPU | Bin per scale (cacheable); translation free | Raster O(area·16) per scale+phase | Bin + per-pixel CPU eval |
| GPU | Per-pixel loop over listed curves | Atlas sample | Atlas sample |
| Memory | 40 B/curve + bins; no atlas | ≤4 MiB/Path + 32 MiB temp + atlas | Masks + bins |
| F15 sameness | CPU part bit-stable; GPU f32 ±1–2/255 at edges by vendor | Byte-identical all OS | Byte-identical |

**Recommendation A**, plus a C3 CPU twin of `fs_path_tile` as test oracle / golden source only.
- Parity is the point of 1.5P. Large paths get AA; no phase re-raster (sub-pixel scroll/animation free); path masks
  leave glyph atlas; memory drops by orders of magnitude.
- F15 = same *look*, not byte identity: edge LSB invisible; text raster already OS-specific; binning CPU-side
  deterministic per binary; cross-OS goldens vs CPU twin with tolerance.
- C keeps atlas + phase costs for unneeded determinism. Runtime C fallback only if an adapter lacks fragment storage
  buffers (D3D12/Vulkan/Metal have them) → deferred.

Beyond upstream (D8): cache bins per (Path, scale) in Path resource; curves + tiles in path-local device space;
shader subtracts paint offset from pixel center (CPU grid-vs-curve comparisons stay bit-identical); offset passed
split integer + fraction for precision at large window coordinates. Upstream re-bins every paint.

## Approach
1. **Outline (native Rust).** ABI 3 `ptah_path_outline(commands, options) → curves`, mirrors `path_builder.rs:284-577`
   with attribution. lyon_path 1.0.19 (arcs, transform, cubic→quad 0.25, monotone split), tiny-skia-path 0.11.4
   (stroke, dash). Output 40 B `Curve`. Caps checked while emitting before growth: curve count; finite + |v| ≤ 1e6 on
   every emitted point (stroke outline can exceed input: width × miter). `catch_unwind` as today. `Builder.build` →
   `Resource{curves, bounds (monotone extents), even_odd, bins}`.
2. **Binning (C3).** `src/render/path/winding.c3` faithful port of `path_winding.rs:28-703`. `Binner` scratch per
   Registry (main thread) replaces thread-local; `fast_*` semantics kept. Added: listing cap checked after
   `find_spans` counts, before `keys` alloc; over cap → double cell size, retry ≤ 4, else `CAPACITY`. Overflow →
   `CAPACITY` + counter (upstream silent skip + warn).
3. **Bin cache.** `src/ui/path/bins.c3`: per Path ≤ 4 scales / 4 MiB, LRU; replaces `AAStorage`
   (`aa_values.c3:12-15`). Hit allocates nothing.
4. **Scene** `Scene.path(path, origin, color, scale)`: fetch/bin; cull by clip (`retain_visible`); preflight caps;
   atomic append: curves → `Scene.path_curves` (frame array); each tile → one device Quad mode 9 (new; in use 1, 2,
   5–8). Mapping: rect = tile + offset ∩ clip; color × opacity; uv = (curve_start, curve_count, backdrop, even_odd)
   exact f32 ints < 2^24; shape = curve box (local); style = (ref.x, ref.y, 9, paint_mode); radii = (offset_int.xy,
   offset_frac.xy); color1/gradient reserved for gradient paths. Quad stays 132 B (`$assert`).
5. **Renderer.** Binding 3 = read-only storage buffer of `Curve` (frame cap), lazy, recreated in
   `device_recovery.c3`. `fs_path` separate fragment entry in `quad.wgsl`, own pipeline, same vertex layout; batch
   splits on path/non-path transitions (D7); paint order kept. Port `add_curve_winding`, `correct_for_endpoint`,
   coverage formula, `monotone_quadratic_root` verbatim with Slug + GPUI credit. `curves` rides in the one
   `gpu::FrameTables {paint; curves; groups; backdrops}` struct (no separate defaulted `draw`/`capture` slice), created
   by whichever of E-CSS A3 / 1.5P step 5 / 2.5B lands first
   ([engine-css-transitions.md](engine-css-transitions.md) C-E3).
6. **Replace/remove.** `Scene.path_aa`/`CustomContext.path_aa` thin aliases one phase, then deleted (D4). Then delete
   binary mode 2 + `coverage.c3` (→ CPU twin), `aa.rs`, `aa_*.c3`, `PathAAPlacementCache`, Lyon tessellation ABI 2,
   `lyon_tessellation`/`lyon_algorithms`/`tiny-skia` from `native/path`.
7. **View cache.** Replay records copy curves, rebase `uv.x` on replay (`cache_paint.c3:11`, `cache_values.c3`).

## Pin plan (path files only; default)
- Partial pin now (whole bump = 60 commits / 274 files, unscheduled, blocks AA gap). PR self-contained.
- `native/path/pin.json` new `upstream_path` block: commit `ffe0fa29…`, PR 66809. Blobs: `path_builder.rs`
  `0e54d0bfd3d3afa9de69891eb55e3b118c4d67e0`; `path_winding.rs` `5fe10dc197a24e57956ee0907115227922c11543`;
  `scene.rs` `458301fdcf5b4d85af4b1a5d636154439790bba7`; `window.rs` `c6c2eab384d8fe71b2e3c2a2a247eff7d1ff447e`;
  `gpui_wgpu/src/shaders.wgsl` `f62cf8240eb6145ea41fbdef7578873bcc430aac`; `gpui_windows/src/shaders.hlsl`
  `90136902c5510f15de538e13f0f096238a3df3ac`. Packages: lyon_path 1.0.19 (`5c463f9c…`), lyon_geom 1.0.19
  (`4336502e…`), tiny-skia-path 0.11.4 (`9c9e7fc0…`, unchanged); transitive arrayvec 0.7.6, euclid 0.22.14,
  num-traits 0.2.19, arrayref, bytemuck, strict-num (as upstream lock). Retire f0d896f2 `path_builder_blob`.
- `docs/port-map.md`: section "Path coverage (partial pin ffe0fa29)": ranges, SHA256 of reference copies,
  divergences (bin cache + shader offset, CAPACITY not silent skip, dash reject, 256 commands, solid color only).
- 1.5U drift manifest: per-module `"pin":"ffe0fa29…"` on `render/path`; dropped when whole pin ≥ ffe0fa29.

## Licensing / attribution
- GPUI Apache-2.0 (`third_party/gpui/LICENSE-APACHE.txt`). Headers on `winding.c3`, `fs_path` section of `quad.wgsl`,
  native outline glue: "Adapted from Zed GPUI `crates/gpui/src/path_winding.rs` (or `path_builder.rs` /
  `gpui_wgpu/src/shaders.wgsl`) @ ffe0fa29, Copyright Zed Industries, Apache-2.0; modified" + change notice (§4(b)).
- Slug (verified 2026-11-13 at `EricLengyel/Slug@be3c13eb7d63f9e8aa5c583e42d92c374cb91d98` = HEAD, 2026-04-15):
  repo LICENSE MIT OR Apache-2.0; adapted file `SlugPixelShader.hlsl` header says MIT only → we take MIT
  ("Copyright (c) 2017 Eric Lengyel"; full MIT text in `docs/third-party-notices.md`). README: "The code in this
  repository may be freely used by anyone for any purpose. The patent has been dedicated to the public domain. If you
  do use this code in software that gets distributed in any way, then you are required to give credit." → credit in
  shader comment + `winding.c3` header + notices. Patent US 10,373,352: terminal disclaimer (USPTO SB/43) effective
  2026-03-17 per https://terathon.com/blog/decade-slug.html; no commercial-use or other conditions.
  Shader comment: `// Coverage estimate adapted from https://github.com/EricLengyel/Slug/blob/be3c13eb7d63f9e8aa5c583e42d92c374cb91d98/SlugPixelShader.hlsl`
  / `// Slug algorithm and reference shader by Eric Lengyel. Copyright (c) 2017 Eric Lengyel. Licensed under the MIT license.`
  / `// Via Zed GPUI crates/gpui_wgpu/src/shaders.wgsl @ ffe0fa29, Copyright Zed Industries, Apache-2.0; modified.`
- lyon_path / lyon_geom 1.0.19 MIT OR Apache-2.0; archives omit license files → texts from lyon 1.0.19 tag, record blob
  ids (method of `pin.json:110-112`). tiny-skia-path 0.11.4 BSD-3-Clause already noticed
  (`third_party/path-dependencies.md`). Drop removed packages from notices.

## Security caps (trust boundary = Builder push + native outline + bin + frame admit)
| Cap | Default | Where | Over cap |
|---|---|---|---|
| Commands | 256 (unchanged) | `builder.c3:4` | CAPACITY |
| Input/emitted coords finite, \|v\| ≤ 1e6 logical | — | push + Rust emit | INVALID_PATH whole path |
| Dash work admission | existing `dashes.rs` policy → tiny-skia dash | native | INVALID_PATH |
| Curves per Path | 32768 (1.25 MiB) | counted while emitting | CAPACITY before growth |
| Scale | (0, 8] | bin | INVALID_PATH |
| Device extent finite after scale | — | `Grid::covering` | CAPACITY + counter |
| Grid cells | 4096 (upstream) | `cell_size` | — |
| Listings per bin | 1,048,576 (8 MiB) | after `find_spans` counts | coarsen ×2 ≤ 4 tries, then CAPACITY |
| Curves per tile | 4096 | merge | CAPACITY (bounds shader loop) |
| Bin cache per Path | 4 entries / 4 MiB | `bins.c3` | LRU evict |
| Frame curves | 131072 (5 MiB GPU) | Scene admit | SCENE_FULL atomic |
| Frame shading work Σ(visible tile px × curve_count) | 2^28 | Scene admit | CAPACITY atomic + counter (prevents GPU TDR) |
| Tile/curve index | curve_start + count ≤ frame curves | renderer validation | reject frame |

Each cap tested, shown failing without the cap. Security review end of steps 2, 3, 5.

## Format bump
- No persisted format. Native path ABI 2 → 3 (`ptah_path_outline`); ABI 2 + AA ABI 1 deleted step 7. `raw.c3`
  `$assert` `Curve` = 40 B, offsets 0/8/16/24/32/36 = WGSL storage stride 40.
- Quad 132 B unchanged; bind group gains binding 3; curves in `gpu::FrameTables` (C-E3).
  `pin.json` gains `upstream_path`.
- Public API: `Options.start_cap/end_cap` → `cap` (D5); `tolerance` removed (D6); `triangle_count`/`copy_triangles`/
  `Triangle.covers` → `curve_count`; `path_aa` deprecated then removed (D4); `aa_cache_info`/`clear_aa_cache` →
  `bin_cache_info`/`clear_bin_cache`.
- `Scene.path` pixel goldens change intentionally (binary → AA); regenerated from CPU twin, never GPU output.

## File map
Modify: `native/path/{Cargo.toml, Cargo.lock, pin.json, src/lib.rs, src/dashes.rs, src/tests.rs}`;
`src/render/path/{raw.c3, backend.c3}`; `src/ui/path/{builder.c3, ownership.c3, coverage.c3 (→ CPU twin), paint.c3}`;
`src/ui/{scene.c3, scene_scale.c3}`; `src/ui/elements/{custom.c3, path_aa.c3}`; `src/ui/views/{cache_paint.c3,
cache_values.c3}`; `src/render/primitives.c3`; `src/render/wgpu/{renderer.c3, readback.c3, device_recovery.c3,
shaders/quad.wgsl}`; `tools/{bootstrap-path.ps1, check-path-shader.ps1}`; `docs/{paths.md, port-map.md,
port-inventory.md:81, third-party-notices.md, human-check-backlog.md}`; `third_party/path-dependencies.md`.

New: `src/render/path/winding.c3`, `src/ui/path/bins.c3`; `tools/path-reference/` (offline Rust harness, never
linked; upstream files fetched by blob id into ignored cache, glue committed); `tests/fixtures/path-coverage/`;
`tests/unit/path_winding.c3`; `tests/renderer/{path_winding_pixels.c3, path_perf.c3}`; `tools/check-path-pixels.ps1`.

Delete (step 7): `native/path/src/{aa.rs, aa_tests.rs}`; `src/render/path/aa_backend.c3`;
`src/ui/path/{aa_scene.c3, aa_cache.c3, aa_values.c3}`; `tests/unit/path_aa.c3`; `tests/renderer/path_aa_pixels.c3`
(its 16x16 double oracle moves into `path_winding_pixels.c3`).

## Steps (one session each)
1. [O] **Reference harness + baseline.** `tools/path-reference` builds upstream outline + `path_winding.rs` verbatim at
   ffe0fa29 (Point/Bounds shims) + CPU `fs_path_tile`. Corpus: upstream test shapes; `path_aa_pixels` kinds 0–3;
   `paths_bench` star; 255-pt scribble stroke; dashed arc; ±20000 square under clip; scales 1, 1.25, 1.5, 2, 3;
   fractional origins. Fixtures: curves, tiles, coverage. Baseline on master (old `path_aa`): exact-area error,
   raster ms, private bytes, atlas bytes. Re-verify Slug/lyon license texts.
   Check: reruns byte-identical (hash); upstream `#[test]`s pass in harness; baseline table in Implementation notes.
2. [O] **Native outline ABI 3** alongside ABI 2; dependency swap; `pin.json` `upstream_path`; notices.
   Check (cargo): `endpoints_balance`, `non_finite_point_fails_path` ported; curves = harness fixtures bit-exact;
   `rejects_emitted_coordinate_over_limit` (miter blow-up); `rejects_curve_33k_before_growth`; `odd_dash_repeats`.
   Security review.
3. [O] **C3 binning, bin cache, CPU twin.** Check `path_winding.c3`: `rectangle_is_nine_tiles`,
   `huge_path_visible_tiles_lt_20`, `overflow_capacity_counted`; tiles/curve lists = fixtures exactly, floats ≤ 1 ulp;
   `far_pixels_exact` (500 seeded random paths; every pixel ≥ 1 px from any curve exactly 0/255 per winding rule in
   double — catches backdrop streaks); `listing_cap_coarsens_then_rejects`; `cache_hit_zero_alloc` (tracking
   allocator). Security review.
4. [O] **Renderer**: storage binding, `fs_path` pipeline, batch split, offset split, capture param.
   Check: `check-path-shader.ps1` validates WGSL + pipeline; `path_winding_pixels` DX12 + Vulkan: GPU vs CPU twin
   ±2/255 at 100/150/200% and phases {0, .25, .5, .99}, offset 1e5; `no_path_scenes_byte_identical` (A/B vs master).
   Missing adapter = explicit skip.
5. [S] **Scene/API integration**: `Scene.path` → tiles; `path_aa` alias; CustomContext; clip culling; element opacity;
   view-cache replay rebase; frame caps + counters; `cap`/tolerance API change.
   Check: `scene_full_atomic`, `work_cap_rejects_dense_cell` (65k curves one cell), `replay_rebases_curves`,
   `clip_culls_tiles`, `mismatched_caps_rejected`, `path_facade_pixels` regenerated from twin. Security review.
6. [O] **Quality + perf gate.** vs 64x64 double exact-area oracle: winding mean |err| ≤ old-mask mean + 1/255, p99
   recorded, no far-pixel mismatch. `path_perf` A/B vs step-1 baseline: 2000-star warm paint CPU p95 ≤ old
   `path_aa`; no-path frames within 2% p50/p95; GPU frame time recorded (timestamp queries if available); private +
   atlas bytes recorded; shared-fs vs separate-pipeline A/B decides D7.
7. [S] **Removal + docs.** Delete ABI 2, AA mask path, mode 2, `path_aa`; native drops lyon_tessellation/
   lyon_algorithms/tiny-skia; update `paths.md`, port-map, `port-inventory.md:81`, notices; human check Q14.
   Check: `rg "path_aa|aa_backend|lyon_tessellation|image_mode=2"` empty; `check-path-pixels.ps1`, frozen suites,
   `check-portable`; `build-prototype --headless --hidden-verify`.

## Verification
- Every step: focused test `-Fast` then full; `check-portable`. Linux lane (1.5L) runs `path_winding.c3` once it exists.
- Renderer steps: `check-path-pixels.ps1` DX12 + Vulkan; skip ≠ pass.
- Every new guard shown failing on old code; every cap test failing without its cap.
- Merge: frozen suites, `build-prototype`; all non-path pixel suites byte-identical.
- Human check Q14 at 100/150/200% in workbench: star field, scribble stroke, dashed arcs vs upstream `painting`
  example screenshot; sub-pixel scroll of large filled path without shimmer; Vulkan vs DX12 parity.

## Risks
- Slug coverage is an estimate: sharp corners/slivers err more than 16x16 SSAA; adjacent paths show conflation seams
  (PR notes it). Measured step 6; upstream accepted.
- MARGIN assumes 1/256 rasterizer snapping; Vulkan guarantees only 4 subpixel bits → rare 1 px speckles. Step 4 Vulkan
  run checks; fallback widen to `0.5 + 1/32` (recorded divergence).
- c3c fp-math (verified 0.8.5_1 / d1b1e445): default strict at -O0..-O3 (`builder.c:189`), -O4 → relaxed, -O5 → fast;
  explicit `--fp-math` overrides. Strict = no fast-math flags, no fmuladd, backend no contraction (native asm
  `vmulss,vaddss`). Relaxed/fast emit `llvm.fmuladd` + reassoc → fused on FMA CPUs (`--x86cpu=native`, all aarch64),
  vectorized reductions. Flag is build-global; no per-module/function attribute. `$$fmuladd`/`math::mad` fuse per CPU
  even under strict → banned in `winding.c3`; `math::fma` (`llvm.fma`) deterministic. Pin `--fp-math=strict` in every
  compile line (`tools/build/windows.ps1` CompilerOptions + build-project/check-portable/check-taffy); guard = IR grep
  of winding module for `fmuladd|contract|reassoc|fast` + source grep, shown failing under relaxed. Cost: no float
  reduction vectorization. GPU shader compilers contract independently → GPU goldens keep tolerance.
- GPU f32 vendor differences ±LSB at edges → goldens vs CPU twin with tolerance.
- Strokes build 2–8x slower (upstream); bins + curves cached per Path → paid once per scale.
- Partial-pin skew: ffe0 `PathPaint.color` is `Background` (gradients); we keep solid color, fields reserved. 1.5U
  must honor module pin override.
- Path tiles share 8192-quad budget (usually fewer than old 1 quad/triangle). See 1.5H3.
- W4B renderer-perf ports (#66806/07/10/11/98) touch `renderer.c3`: sequence after step 4 or rebase.

## Interactions
- Blend layers: groups contain path quads, no special case. W1.5B content mask = clip for culling/clamping.
  1.5U per-module pin field. SVG (resvg) unaffected.
- Follow-ups: gradient/pattern paths via color1/gradient attributes (upstream `Background`); heap command list (cap
  16384) for painting-app scribbles; research: glyph outlines (skrifa, text-stack) through same tiles — Slug was built
  for glyphs → OS-independent text raster for F15; hinting/ClearType trade-off to evaluate, not assume.

## Open calls (defaults taken; user approved 2026-11-13)
- D1: Approach A (GPU winding + CPU twin oracle) vs B (CPU masks) / C (CPU winding masks).
- D2: Binning ported to C3 (GPUI code → C3; native only wraps third-party crates, `lib.rs:1`) vs vendor
  `path_winding.rs` in native for bit-exact parity.
- D3: Partial pin ffe0fa29 for path files now vs wait for whole bump.
- D4: `Scene.path` becomes AA (parity); `path_aa` alias one phase, then deleted; binary mode 2 removed.
- D5: Single `cap` (upstream; tiny-skia one cap); `start_cap != end_cap` → INVALID_PATH during transition.
- D6: Tolerance dropped (upstream fixed 0.25 logical, stroke resolution 2); backlog scale-aware tolerance for scale ≥ 4.
- D7: Separate `fs_path` pipeline; step 6 A/B may switch to shared fs branch.
- D8: Bin cache per (Path, scale) + shader-side offset (beyond upstream).
- D9: Cap values per §Security; over cap → error + counter, never silent skip.
- D10: Invalid dash → reject (ours), not undashed (upstream). Recorded divergence.
- D11: Command limit stays 256 this phase.
- D12: Reference harness compiles upstream Rust offline; nothing links into product.

## Implementation notes
(empty until built)
