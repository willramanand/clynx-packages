# E-CSS + E-T: CSS paint/layout gaps, style transitions

Status: design 2026-11-13 (research lane, master 9dcbaa0). Roadmap E3 boxes E-CSS, E-T (G-W). Beyond pinned GPUI
`f0d896f2`: upstream = 2-stop linear only (`.local/gpui-pinned/crates/gpui/src/color.rs:779-787`), one border colour
(`scene.rs:541`), measure without baselines, no style transitions. All new code original (§Attribution).

## Problem (evidence)
- Gradient = angle + exactly 2 stops (`src/ui/gradient.c3:7-8`); both colours in instance lanes color0/color1, stops in
  gradient.zw (`gradient.c3:71-73`); shader mixes 2 straight-alpha colours (`render/wgpu/shaders/quad.wgsl:59-67`).
  → no 3rd stop, no radial, fade to `rgba(0,0,0,0)` darkens midpoints (CSS = premultiplied); GPUI short-axis mapping
  (`gradient.c3:38-50`) ≠ CSS gradient line (`docs/gradients.md` "not a claim of complete CSS gradient geometry").
- One fill per Element (`elements/tree.c3:109-110,175-176`), `style::Fill` one LinearGradient (`style/values.c3:13-14`)
  → no layered `background`.
- One border colour (`tree.c3:108`, paint `:921`); `Scene.border` colour in color0 (`corners.c3:74-84`); `border_mask`
  = coverage only (`quad.wgsl:256-279`).
- `Justify {START,CENTER,END,SPACE_BETWEEN}` (`tree.c3:24`, bound `:444`, map `layout_style.c3:58-64`); bridge already
  has SPACE_EVENLY/AROUND (`ui/layout/style.c3:13`, `native/layout/src/rich.rs:69`).
- `Align` lacks BASELINE (`tree.c3:21`, bounds `:439,441`, `style/element.c3:93`); bridge has it (`ui/layout/style.c3:12`,
  `rich.rs:66`) but leaf output = `Baselines::NONE` (taffy 0.15.1 `compute/leaf.rs:107,179`; pin =0.15.0, re-check) and
  measure returns size only (`native/layout/src/lib.rs:64`, `src/layout/taffy/raw.c3:33`) → flex falls back to box
  bottom (`compute/flexbox.rs:2113-2115`) → text baselines never align.
- No transitions. Pieces exist: Timeline (`animation/timeline.c3`), easing w/o cubic-bezier (`easing.c3:6`), springs
  (`spring_values.c3`), keyed state + frame-request draft + cache volatility (`elements/animation.c3:18-72`,
  `element_state.c3:154-159`), reduce-motion (`core/frame_scheduler.c3:23`). State styles (GAP-S) not in src yet.
- Renderer: Quad 132 B = 8 float4 (`render/primitives.c3:23-33`), uber fragment per mode (`quad.wgsl:303-345`), bind
  group = 3 textures, no buffers (`renderer.c3:242-271`).

## Consumers (C17 trim check)
Lumen `docs/reference/veryaos/components/bundle.css`: `.vy-desktop` = 3 × `radial-gradient(circle at x% y%, c 0,
rgba(0,0,0,0) R%)` over solid (`:12-16`); transitions background/border-color/width/margin/transform, `cubic-bezier(0.2,
0.8,0.2,1)` (`:27,40,41,81,85,99`); reduced-motion (`:89`); per-side only `border-bottom`, same colour (`:64`); justify
center, align center/flex-end only. Ember: `transition: background 120ms` (`docs/reference/native-ui-framework-design.md:137`).
→ per-side colours, around/evenly, baseline: no reference consumer. Kept (C-E1), ordered last.

## Approach A: E-CSS
### Paint table (shared by gradients + side colours)
- Quad stays 132 B (`$assert` kept). New `paint_mode 8` = table paint. Lanes: color0 = tint (rgb 1, a = opacity;
  `fade_quads` scales `.a`); color1 = (word base, count, flags, 0), exact f32 ints < 2^24; gradient = unitless geometry.
  flags: kind (0 solid probe, 1 linear, 2 radial, 3 border colours) | space<<2 | dither<<4.
- `Scene.paint`: frame array of `PaintWord {float x,y,z,w}` (16 B) on `ui::stable` (1.5H3). Cap 1,048,576 words
  (16 MiB) → `SCENE_FULL`, atomic. Emitters reserve, then bump.
- Renderer: binding 4 = read-only storage `array<vec4f>`, fragment (binding 3 = 1.5P curves). Lazy pow2 buffer (min
  4 KiB, ≤ cap ≤ `maxStorageBufferBindingSize`), 256 B placeholder; recreated in `device_recovery.c3`. Upload used
  words only; 0 words → no write.
- `validate_scene`: mode 8 only with image_mode 0 (fill) / 5 (border); base+len ≤ paint.len; finite words; colours
  0..1; known flags.
- View-cache replay copies words, rebases color1.x (`views/cache_paint.c3:3-15`; same pattern as 1.5P curves).
- `fade_quads` (`opacity.c3:14`) skips color1 for paint_mode 8. `scale_output` (`scene_scale.c3:26-38`) untouched.
### Gradients: multi-stop, radial, layers
- `ui::Gradient {kind LINEAR|RADIAL; space SRGB|OKLAB|SRGB_LINEAR (appended, legacy rejects); angle; corner
  NONE|TL|TR|BR|BL; shape CIRCLE|ELLIPSE; size FARTHEST_CORNER (default)|CLOSEST_SIDE|FARTHEST_SIDE|CLOSEST_CORNER|
  EXPLICIT; center, radii (px | fraction each); GradientStop[16] stops; uint count; bool dither}`, `GradientStop {Color;
  float position; bool auto}`. Inline (Style stores no slices), ≈ 360 B.
- CPU resolve at emit (box known): CSS Images 3 stop fix-up (ends default 0/1, clamp to previous max, spread autos) →
  premultiplied colours in interpolation space. Words: n colours, then positions packed 4/word (n + ⌈n/4⌉ ≤ 20).
  - Linear: CSS θ (0 = up, clockwise; corner keyword → direction ⟂ diagonal, (±H, ±W)/√(W²+H²)); L = |W sinθ| +
    |H cosθ|; lanes (W sinθ/L, −H cosθ/L). Shader: p = (pos − shape.xy)/shape.zw; t = dot(p − 0.5, g.xy) + 0.5.
  - Radial: centre c, radii (rx, ry) per CSS ending-shape rules → lanes (c.x/W, c.y/H, W/rx, H/ry);
    t = length((p − g.xy)·g.zw). rx or ry = 0 → solid quad of last stop (simplified, documented).
- WGSL `table_gradient`: clamp t to [p0, pn], scan ≤ 16 stops, equal positions = hard edge (second wins, as
  `gradients.md`), mix premultiplied, unpremultiply, space → linear (reuse `srgb_decode` + Oklab, `quad.wgsl:56-76`),
  dither = interleaved-gradient noise ±0.5/255 in encoded domain. Then the existing rounded/stroke/corner tail
  (`quad.wgsl:333-344`).
- CPU twin `Gradient.sample(original,x,y)` same math incl. dither → GPU vs twin ±2/255 (`tests/renderer/pixels.c3:140-162`).
- Legacy `LinearGradient` (paint_mode 1/2) unchanged → old goldens stable. Framework compiles all CSS gradients to `Gradient`.
- Layers: `ui::Background {SOLID|GRADIENT; Color; Gradient}`; `Element.backgrounds(Background[])` ≤ 8, CSS order (first
  = top) painted bottom-up; copied at admission into per-frame cold-ext pool (`node-storage.md` §Approach 1, 6; NodeData
  `$assert` unchanged). Refinement FILL gains `FillKind.CSS` + inline `Gradient`; FILL patch replaces the whole list
  (CSS shorthand). Legacy hover/pressed colour still wins at paint (`tree.c3:897-900`).
- Types in `ui` (scene layer); `ui::style` aliases + builders → framework imports allowlisted `ui::style` only
  (`engine-abi.md:42,51-52`).
### Per-side border colours
- `ui::BorderColors {top,right,bottom,left}`; `Scene.border_colors(original, colors, widths, radii, style)`: all equal →
  existing mode 5 quad, 0 words; else mode 5 + paint_mode 8 kind 3, 4 straight-linear words (t,r,b,l).
- Shader: quadrant picks vertical (left/right) + horizontal (top/bottom) side. Join = line outer corner O → inner corner
  O − (bx,by) (CSS Backgrounds 3 §4.4). q = |point|; d = (by·(O.x − q.x) − bx·(O.y − q.y))/|(bx,by)|; w_h = clamp(0.5 + d,
  0, 1); bx = 0 → w_h = 1, by = 0 → w_h = 0; colour = premultiplied mix(vertical, horizontal, w_h). Coverage + dashes
  unchanged. One quad → no conflation seam (split-quad rejected).
- CPU twin extends `BorderWidths.coverage` (`corners.c3:39-63`). Element `border_colors(t,r,b,l)`; Refinement extended
  bit 14 `BORDER_COLORS` (S4 takes 13); `BORDER_COLOR` (`merge.c3:42`) clears the override; later of the two wins.
### Justify + baseline
- `Justify` append SPACE_AROUND, SPACE_EVENLY; bound `tree.c3:444`; map `layout_style.c3:58-64`. No native change.
- `Align` append BASELINE; bounds `tree.c3:439,441`, `style/element.c3:93`; `layout_align` (`layout_style.c3:26-36`).
- Native `MeasuredSize {width,height,baseline}` (< 0 = none) → layout ABI v5 (`raw.c3:33,46`, `lib.rs:64`, retained v4
  callers). Leaf closure (`lib.rs:160-180`): after `compute_leaf_layout`, `baselines.first = Some(padding.top +
  border.top + baseline)`; `MeasureMeta` static leaves carry baseline. C3: private `MeasureCall` (`ui/layout/compute.c3:7`)
  returns size + baseline; text leaves (`taffy_layout.c3:74`) report half-leading + first-line ascent; boxes none →
  Taffy synthesizes border-box bottom (CSS-compatible). Baseline = flex rows only (`flexbox.rs:2053`); grid LATER.

## Approach B: E-T transitions
- Spec `ui::style::Transition {props mask; delay_ms, duration_ms, reduced_ms; Timing}`; `Timing {LINEAR|CUBIC|SPRING;
  x1,y1,x2,y2; stiffness,damping,mass}`; presets ease/ease-in/ease-out/ease-in-out. `Element.transitions(Transition[])`
  ≤ 8; later entry wins per prop.
- Interpolated: BACKGROUND (solid↔solid), BORDER_COLOR (4 sides), TEXT_COLOR, OPACITY, SHADOWS (S4 list; CSS pads
  shorter list with transparent zero shadows; inset mismatch → discrete), CORNERS; layout WIDTH, HEIGHT, PADDING, MARGIN,
  INSETS, GAP, BORDER_WIDTH (same kind lerp, rem↔px via rem size; px↔%/auto discrete); ALL. Discrete = instant:
  gradients, enums. Colours: premultiplied encoded sRGB (CSS legacy colours). Element `transform` ✗ → framework maps to
  insets.
- Hook: `Frame.add` right after `resolve_state_styles` (H0, `api-gaps-w15.md:111`), before validation. prev target =
  running entry.to, else committed displayed value for the PathId (`node-storage.md` step 4 PathTable). No committed
  node → no transition. Change → entry from current value (running entry sampled at now, else committed). Element gets
  interpolated values; layout props → normal layout that frame.
- Retarget: new target == running from → CSS reversing shortening (factor = |eased progress| × old factor + 1 − old
  factor; duration × factor). Spring: velocity carried × old/new span (L∞), no kink.
- Store: `TransitionTable` per tree State, stable buffer, cap 4096, entry ≤ 384 B (`$assert`), PathId open-address index,
  `path_retain`/`path_release`. Commit sweep drops done + unseen paths. Over cap → jump + `transitions_dropped`. Not the
  element-state store (`element_state.c3:14` LIMIT 256 too small for lists).
- Clock + frames: `app.clock()` as `sample_animation` (`animation.c3:51-56`). Running → `request_animation_frame_draft(
  state, epoch, DEFAULT_FRAME_INTERVAL_MS)` + `mark_animation_cache_volatile` (`animation.c3:18-31,66-69`). Delay-only →
  wait_ms = remaining delay (one timer). Empty table → no request → zero wakes. Element without specs: one empty test.
- Reduced motion (`frame_scheduler.c3:23`) → `reduced_ms` (framework passes token `reduced`, default 0 = instant, no entry,
  no frame). Toggle mid-run → entries finish next frame.
- Cached views: transitions slice cloned/compared in `dynamic::Description` (S3, `api-gaps-w15.md:139-146`); running →
  cache volatile; settled → replay hits.
- Legacy paint-time hover/pressed/focus (`tree.c3:897-900`) never transition (documented).
- `EasingKind.CUBIC_BEZIER` appended (`easing.c3:6`, canonical `:21`): original Newton (8 iterations) + bisection, ε 1e-6;
  x1,x2 ∈ [0,1] else INVALID_EASING; y unbounded. `with_animation` gains it too.

## Budgets
- Quad 132 B. Words 16 B; gradient ≤ 20 words; border 4. Frame cap 16 MiB; no-table frame 0 B upload.
- Shader: legacy modes same path; mode 8 ≤ n + ⌈n/4⌉ loads, radial +1 length, dither ≈ 12 ALU; side colours +2 loads +
  1 distance per border pixel. GPU time measured at A7 (timestamp queries if exposed, else recorded "unmeasured").
- Baseline: +4 B/measure packet; Taffy baseline pass only for rows with ≥ 2 baseline items.
- Transitions: table ≤ 1.5 MiB reserved, committed on use; target 1k concurrent sample+apply ≤ 0.5 ms (-O2, B5).
  Layout transitions re-layout per frame (`layout_transitions` counter); paint-only no-rebuild path LATER [4B over budget].

## Format / bump plan
- Nothing persisted. Bundle style tables = FW-C.
- Layout kernel ABI v4 → v5 (`gpui_c3_layout_compute_cached_v5`, MeasuredSize 12 B, `abi()` facts); private, v4 removed
  in the same commit.
- Renderer: Quad 132 B; bind group +binding 4; WGSL mode 8; `draw`/`capture`/`Driver.draw_scene` (`desktop.c3:8-9,40`)
  gain the side table (C-E3). Old goldens unchanged; new goldens from CPU twin, never GPU output.
- Public C3: appends only (enum values at end, types, fns, Refinement extended bits 14+). If E-A3 snapshot exists,
  `config/engine-public-api.txt` updated in the same commit.

## Security review
No net, persistence or untrusted parsing in the engine here. Caps at admission, each tested red without its cap: stops 16,
layers 8, transitions 8/element, table 4096, words 1 Mi. Review point A3 (reviewer high): renderer admission of mode-8
base/count (OOB storage read). E-A3 sweep re-checks, since framework bundles feed these values.

## File map
- New: `src/ui/{paint_table,gradient_css,border_colors}.c3`, `src/ui/elements/{backgrounds,transitions,
  transition_values}.c3`, `src/ui/style/transition.c3`, `src/ui/animation/cubic_bezier.c3`, `tests/unit/{justify_space,
  align_baseline,paint_table,gradient_css,backgrounds,border_colors,cubic_bezier,transitions,transition_layout,
  transition_cache}.c3`, `tests/renderer/css_paint_pixels.c3`, `tools/check-css-paint-pixels.ps1`.
- Edit: `src/ui/elements/{tree,layout_style,taffy_layout}.c3`, `src/ui/style/{values,merge,element,builders}.c3`,
  `src/ui/{scene,opacity,gradient,corners}.c3`, `src/ui/views/{cache_paint,cache_values}.c3`, `src/render/primitives.c3`,
  `src/render/wgpu/{renderer,device_recovery,readback}.c3`, `shaders/quad.wgsl`, `src/platform/desktop.c3`,
  `src/layout/taffy/{raw,backend}.c3`, `src/ui/layout/{compute,measured}.c3`, `native/layout/src/{lib,retained}.rs`,
  `src/ui/animation/easing.c3`, dynamic Description/cache key, docs (`gradients`, `corners`, `layout-style`, `port-map`,
  `framework-language.md:172,173,179,180,187`).
- Lead-only: `tests/unit/runner.c3` registration, `ROADMAP.md`, `docs/validation-*`.

## Steps: Phase A E-CSS (cap 7, one session each)
A1 [S] Justify around/evenly. Enum append, bound, map, Refinement range. Check `justify_space.c3`: row 200 px, 3 × 20 px
   → AROUND x 23.33/90/156.67, EVENLY 35/90/145 (±0.01); column on y; one child centred; negative free space = Taffy
   oracle via `ly` directly (value in layout-style.md); ordinal 6 rejected. Mutation AROUND→SPACE_BETWEEN red.
A2 [O] Baseline. Enum + bounds + native v5 + leaf baselines + text ascent + MeasureMeta. Check: cargo `baseline_leaves_align`
   (baselines 10/24, heights 30/40 → y diff 14), red without `baselines.first`; `align_baseline.c3`: labels 12 + 24 px
   baselines equal ±0.01, box bottom on baseline, column ignores, retained second solve equal; v4 symbol gone, `abi()`
   facts updated.
A3 [O] Paint table + binding 4. Scene array, validate, replay rebase, fade skip, Driver/capture param, kind-0 probe.
   Check `paint_table.c3`: cap +1 → SCENE_FULL, scene unchanged; reject base+count>len / count 0 / NaN / unknown kind
   (each red with its check removed); replay rebase (skip → red); opacity keeps color1 (remove skip → red); probe
   GPU = CPU ±2; no-mode-8 frame `paint_uploads` 0; device recovery rebinds. Security review, reviewer high.
A4 [O] `Gradient` + WGSL `table_gradient` + `Scene.paint_gradient`. Check `gradient_css.c3`: fix-up cases (`red, blue 30%,
   green 20%` → green at 30%; autos spread), linear lanes 0/45/90°/`to top right` 300×100 vs hand values, 4 radial sizes
   circle+ellipse at (18%,28%) of 200×100, degenerate → solid, 17 stops rejected. Pixels: 3-stop, hard stop, corner
   keyword, Lumen 3 radials over solid, ellipse closest-side, OKLab, clip + corners + stroke, GPU vs twin ±2. Mutation:
   straight-alpha mix → Lumen midpoint red. Reviewer high.
A5 [O] Layers + Refinement FILL CSS (`tree.c3` paint `:895-908` at sync point). Check `backgrounds.c3`: Lumen 4 layers →
   4 quads bottom-up; FILL patch → 1 quad; 9 → CAPACITY, commit intact; caller buffer overwritten → unchanged (red if
   borrowed); cached replay identical; NodeData `$assert` unchanged; round trip.
A6 [O] Side colours (`tree.c3:917-923`). Check pixels widths (10,4,10,4), r 12, solid/dashed/clipped vs twin ±2; join
   midpoint 50/50 ±2; zero-width side no tint (remove rule → red); uniform → paint_mode 0, 0 words (remove fast path →
   red); BORDER_COLOR ↔ BORDER_COLORS order. Reviewer high.
A7 [O] Gate. Docs + CSS-table rows; human-check backlog (Lumen desktop vs browser screenshot, user-run); `check-runtime`,
   `check-portable -Unchecked`, `build-prototype --headless --hidden-verify`, all pixel scripts, cargo test, api-surface if
   present; GPU timing per §Budgets; implementation notes.

## Steps: Phase B E-T (cap 7)
B1 [S] Cubic-bezier + `Timing`. Check `cubic_bezier.c3`: ease, ease-in-out, Lumen (0.2,0.8,0.2,1) at x 0.1..0.9 vs offline
   bisection constants (≤ 1e-5); endpoints exact; overshoot (0.3,−0.5,0.7,1.5) ok; x1 1.2 rejected; Timeline CUBIC stage.
   Mutation: drop bisection → flat-slope case (0.9,0,0.1,1) red.
B2 [O] Table + hook + paint props. Check `transitions.c3` (injected clock): bg 120 ms ease at 0/60/120 ±1e-4; frame
   request while running, none after; retarget at 60 ms = no jump + reversing duration; delay → wait_ms 50, no early
   frames; reduce motion instant, no request; first appearance none; removed node → dropped, refs 0; 4097th → jump +
   counter. Mutations: no frame request → red; start from target → jump red.
B3 [O] Shadows + lengths. Check `transition_layout.c3`: 1→2 shadows padded; inset mismatch discrete; width 100→200 child x
   monotonic per frame; % → px discrete; rem↔px lerp; padding + margin (Lumen `:85`); `layout_transitions` only then.
B4 [O] Springs + Description. Check `transition_cache.c3`: spring (170,26,1) settles, request stops; retarget velocity
   continuous ≤ 1e-3; cached hover transition animates without notify; 3 replays after settle → 0 rebuilds; caller
   buffer overwritten → unchanged; TrackingAllocator 0 live.
B5 [O] Gate. 1k concurrent cost (-O2, mean of 5); post-settle 0 wakes (`check-native-idle.ps1` or counter test); docs
   (row 187, motion); human-check backlog (hover feel, OS reduced-motion); full suites; implementation notes.

## Verification
Unit + native cargo + headless offscreen GPU vs CPU-twin pixels; focused (`check-focused-runtime -Fast`, then full) per
step; full frozen suites at A7/B5. Every new guard shown red on old code or mutation. Live presentation, cross-GPU, perf
and a11y qualification not run; never reported passed.

## Order
- A1/A2: after E-R + H0, at a sync point (`tree.c3` enum lines); not concurrent with E-A3 steps 8-9 or 2A (`style/*`).
- A3 after 1.5H3; `renderer.c3`/`quad.wgsl` one owner at a time, serial with 1.5P step 5 and 2.5B renderer step.
- A4 ← A3; A5 ← A4 + 1.5H2 step 6; A6 ← A3, serial with A5 (`style/*`).
- B1 any time; B2 ← H0 + S1 + 1.5H2 step 4; B3 ← S4; B4 ← S3. Lane B: GAP-S → GAP-S4 → E-T (two-track :181).
- E-A3: new public types go in `ui::style` (aliases), snapshot updated in the same commit.

## Conflicts (flagged; default in brackets)
- `path-coverage.md` §Approach step 5 and `blend-layers.md` §Format bump, security added separate defaulted
  draw/capture slices ↔ third slice here. [C-E3; both docs now point here]
- C17 trim ↔ roadmap box + CSS-table rows + global no-cut rule. [keep, C-E1]
- `gradients.md` straight alpha (GPUI policy) ↔ CSS premultiplied. [legacy keeps, CSS path premultiplied]
- `framework-language.md:224` "or cross-fade" ↔ engine has no cross-fade. [framework-side LATER]

## Open calls (defaults taken)
- C-E1: keep around/evenly, baseline, side colours [keep; user may drop A1/A2/A6].
- C-E2: caps: stops 16, layers 8, words 1 Mi.
- C-E3: one `gpu::FrameTables {paint; curves; groups; backdrops}` (`backdrops` per engine-materials.md) instead of
  defaulted slices [struct, created by whichever of A3 / 1.5P step 5 / 2.5B lands first; lead edits the other docs].
- C-E4: dither on for CSS gradients, flag per gradient [on].
- C-E5: legacy LinearGradient path kept, not rerouted [keep].
- C-T1: transition colour space premultiplied encoded sRGB [yes; OKLab LATER].
- C-T2: reduced motion → `reduced_ms` for all props (default 0) [yes].
- C-T3: table overflow = instant jump + counter, not error [yes].
- C-T4: spring retarget velocity × L∞ span ratio [yes].
- C-T5: no `@starting-style`, `steps()`, transition events [LATER, no consumer].
- C-T8: E-T Element field + `resolve_transitions` stub folded into H0 if H0 not landed [fold; else B2 edits `tree.c3`
  at a sync point].

## Attribution
No upstream code ported: pinned GPUI lacks every feature here. Edited files keep their Zed Apache-2.0 headers
(`gradient.c3:1-2`, `corners.c3:1-2`, `quad.wgsl:56-57,78-79`, `easing.c3:1-2`, `style/merge.c3:1-2`,
`elements/animation.c3:1-7`, `opacity.c3:1-2`). New files: "Original Ptah code; semantics from W3C CSS Images 3,
Backgrounds 3, Transitions 1, Easing 1". Taffy (MIT) is API use only. No Chromium/WebKit UnitBezier or Skia code; any
copy → lead adds the notice (`third-party-notices.md` lead-only).

## Implementation notes
(filled when done)
