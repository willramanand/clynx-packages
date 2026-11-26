# Blend modes and compositing layers — W2.5B

Status: design 2026-11-13 (research lane). Goes beyond pinned GPUI `f0d896f2`, which has no blend modes; its scene
layers only order draws. Covers part of RENDER-09 (opacity/blend layers). Follow-up phase B2 adds backdrop blur and
filters on the same layers, with its own doc.

## Problem
- There is no `mix-blend-mode`.
- Opacity multiplies each primitive (`src/ui/opacity.c3:1-17`, `src/ui/elements/tree.c3:859,873,911,922`), so
  overlapping children of a faded element show through each other. CSS group opacity does not.
- The renderer has one render pass and no offscreen targets.

## Source facts (checked 2026-11-13)
Renderer:
- The surface format is `*8_UNORM_SRGB` (`src/render/wgpu/renderer.c3:16-24,374`). The alpha mode is premultiplied
  when offered (`:14-15,375`).
- The content pipeline blends SRC_ALPHA / ONE_MINUS_SRC_ALPHA, alpha ONE / ONE_MINUS_SRC_ALPHA (`:201-205`), so
  blending happens in linear light. On a target cleared to transparent, this blend accumulates premultiplied color,
  so layers can reuse the existing content pipelines.
- The subpixel pipeline uses dual-source SRC1 (`:284-285`) and needs an opaque backdrop (`:431`).
- The fragment shader returns straight linear RGB plus alpha (`shaders/quad.wgsl:303-346`).
- Fragment masks compare `in.position` (framebuffer pixels) with shape fields in client pixels, in 13 places in
  `quad.wgsl` and 1 in `subpixel.wgsl:61`.
- There is one bind group layout (`renderer.c3:256-258`). The image atlas already uses an sRGB texture with a UNORM
  view format (`:231-233`).
- `encode_pass` is one render pass. It splits runs only when the page or subpixel mode changes (`:528-563`).
  `stage_scene` converts client pixels to clip space using the full surface size (`:474-504`).
- The scene is a flat `Quad[8192]` in paint order, with no z or layer field. Quad is 132 B with eight float4
  attributes, and the size is asserted (`src/render/primitives.c3:23-35`, `src/ui/scene.c3:12-27`).
- `scale_output` maps logical to device pixels when paint ends (`tree.c3:938`, `src/ui/scene_scale.c3:11`).
- Cached views replay a recorded quad range (`src/ui/views/cache_paint.c3:3-13`). Deferred nodes paint after the tree
  (`tree.c3:935`).
- `Offscreen` renders to RGBA8UnormSrgb (`readback.c3:56,98-105`). Pixel tests select DX12 and Vulkan explicitly
  (`tests/renderer/backend_pixels.c3:23-24`).

Pinned:
- `push_layer` / `pop_layer` only affect draw order (`scene.rs:75-85`). Opacity is multiplicative
  (`window.rs:4461-4476`).
- The Windows target is B8G8R8A8_UNORM, so pinned blends in gamma space (`gpui_windows/src/directx_renderer.rs:27,1500`).
  C3 already differs: it blends in linear light.

## Semantics (W3C Compositing and Blending Level 1)
Adopted:
- Sixteen `mix-blend-mode` values: normal, multiply, screen, overlay, darken, lighten, color-dodge, color-burn,
  hard-light, soft-light, difference, exclusion, hue, saturation, color, luminosity. Plus `plus-lighter` from
  Compositing Level 2.
- An element with a blend mode other than normal is drawn as an isolated group: its own shadows, background, text,
  children and focus ring. The group blends with the backdrop, which is the content of the nearest enclosing group
  (or the window).
- `isolation: isolate` creates a group without blending. Group opacity uses CSS `opacity` semantics.
- Math comes from the spec's "Blending" section: separable B(cb,cs), and non-separable Lum/ClipColor/SetLum/Sat/SetSat
  with weights 0.3/0.59/0.11. Then "Simple alpha compositing":
  - cs' = (1−αb)·cs + αb·B(cb,cs)
  - co = αs·cs' + (1−αs)·αb·cb, premultiplied out
  - αo = αs + αb·(1−αs)
  - Group opacity scales αs first.
- B, the mixing step and the group's composite run on sRGB-encoded values, as browsers and design tools do. All other
  compositing stays linear (D1).

Not adopted:
- Implicit groups (in CSS, opacity below 1, transforms and filters create them). `opacity()` stays per primitive (D3).
- `background-blend-mode`, `plus-darker`.
- Deferred and anchored descendants escape the group, because they paint after the tree (D6).
- ClearType inside groups: a transparent layer has no opaque backdrop, so glyphs there use grayscale AA.

## Approach
1. Scene: a `gpu::Group { uint first, end, parent; BlendMode mode; float opacity; bool isolate, fast; Rect bounds }`
   array next to the quads. Cap is 64 groups, nesting depth 8.
   - `paint_node` pushes the group after `begin_cache_paint` (`tree.c3:857`), so cached records contain it, and pops
     it after the focus ring (`:922`).
   - Bounds are the union of the group's already-clipped quads. `scale_output` converts them to device pixels; they
     are rounded outward and clipped to the parent group and the target.
2. Frames without groups (and, per [engine-materials.md](engine-materials.md), without backdrops: a backdrop also
   triggers the frame texture) take today's single pass, unchanged (zero-overhead invariant). Frames with groups
   render the root into a frame texture: surface format, UNORM view format, RENDER_ATTACHMENT | TEXTURE_BINDING |
   COPY_SRC. One blit pass then copies it to the surface.
3. Layer path, per group:
   - end the pass;
   - clear a pooled layer texture to 0 and render the range into it recursively, using that target's origin;
   - if the mode is not normal, copy the backdrop region (`copyTextureToTexture`, same format);
   - start a pass on the parent target (LOAD, scissor = bounds) and draw one composite quad that samples the layer and
     the backdrop.
   - Blend modes write with blending off, because the shader computes the whole result. Normal groups (opacity,
     isolate) blend ONE / ONE_MINUS_SRC_ALPHA.
4. Origin: a new bind group 1 holds a uniform with a dynamic offset. `frag_xy(in) = in.position.xy + origin` replaces
   the 14 uses of `in.position`. `stage_scene` converts each quad using its own group's origin and extent.
5. `composite.wgsl` steps:
   - sample premultiplied linear values (the sRGB view decodes);
   - un-premultiply, encode, apply B for the mode, mix;
   - composite in encoded premultiplied values, decode, write linear premultiplied.
   - plus-lighter computes min(1, Cs + Cb) on encoded premultiplied values.
   - Normal groups write layer × opacity in linear.
6. Fast path (pipeline variants, no layer):
   - Conditions: top-level group, opaque window background, a leaf with exactly one primitive (background, gradient,
     image or SVG sprite; no text), mode multiply, screen or plus-lighter.
   - Draw on the frame texture's UNORM view. The `fs_encoded` variant outputs encoded premultiplied color.
   - Color blend: multiply DST / ONE_MINUS_SRC_ALPHA; screen ONE / ONE_MINUS_SRC; plus ONE / ONE.
     Alpha: ONE / ONE_MINUS_SRC_ALPHA.
   - With αb = 1 and a single primitive, the result matches the layer path exactly.
   - Darken and lighten stay on the layer path. MIN/MAX ignore coverage, which leaves dark or light fringes on every
     antialiased edge (D2).
   - The UI marks candidates, and the renderer checks the conditions again; otherwise it uses the layer path.
7. Texture pool:
   - Textures use the surface format and are keyed by size rounded up to 64 px.
   - Live textures ≤ 2 × depth. Textures idle for 120 frames are evicted.
   - Byte cap defaults to 64 MiB. Over the cap, or at depth > 8, the group is flattened to normal per-primitive drawing
     and `Renderer.layer_fallbacks()` is incremented; never silent (D5).
   - The pool is released on device loss and recovery.
8. UI:
   - Nodes inside any group get a grayscale glyph context (`subpixel_text.c3:35`, or the 2A context once it lands).
   - `CacheAncestor` gains `blend_mode`, `isolate` and `group_opacity`, so reflection keys them.
   - Cache records store group ops relative to `record.first`.

## API
- `enum gpu::BlendMode : uint { NORMAL, MULTIPLY, SCREEN, OVERLAY, DARKEN, LIGHTEN, COLOR_DODGE, COLOR_BURN, HARD_LIGHT,
  SOFT_LIGHT, DIFFERENCE, EXCLUSION, HUE, SATURATION, COLOR, LUMINOSITY, PLUS_LIGHTER }`; ordinals fixed.
- `Element.blend_mode(gpu::BlendMode)`, `.isolate(bool=true)`, `.group_opacity(float)` in [0,1]. Normal mode, opacity 1
  and no isolation means no group. Refinement uses extended bits 37-39 (13-35 belong to 2.5A/C, 36 to 2A);
  provisional, see the extended-bit registry in [engine-materials.md](engine-materials.md) §Conflicts (2.5A/C
  reservation moved to 15-39; numbers assigned at landing).
- `Group[]` travels in `gpu::FrameTables.groups` (C-E3, [engine-css-transitions.md](engine-css-transitions.md)), not a
  separate `gpu::draw(..., groups)` / `Offscreen.capture(..., groups)` parameter. `Tree.groups()`,
  `Renderer.layer_fallbacks()`. Raw wgpu stays private.

## File map
Existing:
- `src/render/primitives.c3`
- `src/render/wgpu/`: `renderer.c3`, `readback.c3`, `device_recovery.c3`
- `src/render/wgpu/shaders/`: `quad.wgsl`, `subpixel.wgsl`
- `src/ui/`: `scene.c3`, `scene_scale.c3`, `opacity.c3`
- `src/ui/elements/`: `tree.c3`, `subpixel_text.c3`
- `src/ui/views/`: `cache_paint.c3`, `cache_values.c3`, `cache_key.c3`
- `src/ui/style/`: `values.c3`, `builders.c3`, `element.c3`
- `src/runtime/`: `window_backend.c3`, `modal.c3`; `src/testing/inspection.c3`

New:
- `src/render/wgpu/`: `layers.c3` (pool and recursive encode), `layer_pipelines.c3`, `shaders/composite.wgsl`
- `tests/unit/scene_groups.c3`, `tests/focused/blend_tree.c3`
- `tests/renderer/`: `blend_reference.c3` (CPU, double precision), `blend_pixels.c3`, `blend_perf.c3`
- `tools/check-blend-pixels.ps1`

## Steps (cap 8; one session each)
1. [O] Scene groups on the CPU only: values, push/pop, validation, scaling, cache replay, `Tree.groups`. The renderer
   still draws flattened.
   - Check `scene_groups.c3`: `rejects_crossing_ranges`, `rejects_depth_9`, `rejects_count_65`, `rejects_mode_17`,
     `rejects_nonfinite_opacity`, `bounds_round_out_150pct`, `cache_replay_keeps_groups`.
   - Security review at the end of this step.
2. [O] Layer infrastructure and normal groups: frame texture and blit, origin uniform, pool, normal composite.
   - Check `blend_pixels` on D3D12 and Vulkan:
     - `group_opacity_overlap_uniform`, shown failing on the per-primitive path;
     - `opacity1_group_matches_flat` (±1);
     - `nested_groups_150pct_edges`;
     - `no_groups_byte_identical` (A/B against master captures);
     - pool reuse and evict counters.
3. [O] Composite shader for every mode, plus the CPU reference.
   - Check `blend_pixels::mode_<name>` within ±2/255 of `blend_reference.c3`, on both backends. Grid: backdrop ramps ×
     source colors × α {1, .5, .25}, including a transparent backdrop under `isolate`.
   - `isolate_confines_backdrop`.
4. [S] Fast-path pipeline variants.
   - Check `fast_equals_layer_{multiply,screen,plus}` (±1), `fast_rejected_transparent_window`,
     `fast_rejected_two_primitives`.
5. [S] Element API, Refinement bits, grayscale text inside groups, cache key.
   - Check `blend_tree.c3`: `blend_element_emits_group`, `group_opacity_one_no_group`, `text_in_group_grayscale`,
     `view_cache_misses_on_ancestor_mode_change`, `deferred_child_outside_group`.
6. [S] Limits and performance: flatten on cap or depth, counter, `blend_perf`.
   - Check: frames without groups stay within 2% of master CPU p50/p95.
   - Check: 10 groups of 400×300 at 150%, p95 delta ≤ 1 ms recorded (budget default).
   - Check `over_cap_flattens_and_counts`. Security review here too.
7. [S] Docs, 4A workbench brief, human check Q11.
   - Check `pwsh tools/check-blend-pixels.ps1` plus the frozen suites.

## Format bump, security
- No persisted format. Quad stays 132 B (assert unchanged). `groups` rides in the one
  `gpu::FrameTables {paint; curves; groups; backdrops}` struct (no separate defaulted `draw`/`capture` slice), created
  by whichever of E-CSS A3 / 1.5P step 5 / 2.5B lands first
  ([engine-css-transitions.md](engine-css-transitions.md) C-E3). The in-memory cache record gains group ops. New
  WGSL. No layout ABI change.
- Security review at the end of steps 1 and 6. Group ops are validated when the renderer admits them:
  - ranges nest inside the quad count;
  - depth ≤ 8, count ≤ 64, enum ≤ 16;
  - opacity finite in [0,1];
  - bounds finite and inside the surface.
  The pool cap bounds GPU memory. Each mitigation has a test. No new untrusted parser.

## Risks
- Pass breaks: each layer group costs 2-3 passes plus a copy. Groups are opt-in, and step 6 sets the budget.
- 8-bit sRGB layer storage may band at low alpha. The D4 alternative is RGBA16F layers plus an RGBA16F frame texture,
  so formats still match for copies.
- Grayscale text inside groups is a visible change, but only for elements that opt in.
- BGRA window vs RGBA `Offscreen`: the pool always follows the target's format, so copies never mix formats.
- Off-by-one scissor at fractional DPI: covered by the step 2 test.
- Device loss with layers alive: the pool is released in `device_recovery.c3`.

## Interactions
- 2A: the grayscale override applies after inherited rendering-mode resolution; the group flag stays in
  `CacheAncestor`.
- W1.5B content mask: group bounds are also clipped to the mask once it lands. 4B profiles the new path.
- B2 follow-up (backdrop blur, brightness, saturate): superseded by [engine-materials.md](engine-materials.md)
  (`Element.material`, dual filter + residual Gaussian, no brightness consumer); engine-materials.md wins. It still
  reuses the backdrop copy and the pool. Transform layers (rest of RENDER-09) can reuse groups.

## Verification
- Every step: its focused test with `-Fast`, then without; `check-portable`.
- Renderer steps: `check-blend-pixels.ps1` on DX12 and Vulkan. A missing adapter is an explicit skip, never a pass.
- Merge: frozen suites, `build-prototype --headless --hidden-verify`; all pixel suites byte-identical for scenes
  without groups. Each new guard is shown failing on old code.
- Human check Q11 (`docs/human-check-backlog.md`). At 100/150/200%, in the 4A workbench blend panel:
  - all 17 modes over a photo and a gradient, side by side with browser reference screenshots;
  - group opacity on overlapping cards;
  - text in a multiply group.

## Open calls (defaults taken)
- D1: B, mixing and the group composite use sRGB-encoded values (browser-like); everything else is linear. The
  alternative is all linear.
- D2: Darken and lighten use the layer path, not fixed-function MIN/MAX (fringes). Overrules the wave note.
- D3: `opacity()` stays per primitive (pinned parity, keeps ClearType); group opacity is opt-in.
- D4: Layer format = surface format (8-bit sRGB); RGBA16F only if banding shows.
- D5: Over the cap, flatten and count; no error.
- D6: Groups include the element's own shadows and focus ring; deferred and anchored descendants escape.
- D7: The fast path covers only top-level single-primitive leaves.
