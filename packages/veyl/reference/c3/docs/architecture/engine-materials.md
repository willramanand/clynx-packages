# E-M: materials (backdrop blur/saturate, fallback, reduced transparency)

Status: design 2026-11-13 (research lane, master bbe833d). Roadmap E3 box E-M (G-W); `two-track-plan.md:209` E-M ←
2.5B. This doc is the follow-up phase that `blend-layers.md:4-5` and §Interactions call "B2". Pinned GPUI `f0d896f2`
has no backdrop sampling. All new code is original (§Attribution).

## Problem (evidence)
- Nothing reads the scene drawn so far. One render pass (`renderer.c3:528-563`), surface = `RENDER_ATTACHMENT` only
  (`:372-381`), no intermediate textures (`blend-layers.md:22`). Shadows are analytic erf, not a texture blur
  (`quad.wgsl:123-179`) → no blur path to reuse.
- Window level already exists: `BackgroundAppearance {OPAQUE,TRANSPARENT,BLURRED,MICA,MICA_ALT}`
  (`platform/window_background.c3:5`). DWM attribute 38 = `DWMWA_SYSTEMBACKDROP_TYPE`, values 2/4, build ≥ 22621.
  BLURRED uses the accent API (`windows/native/window_background.h:20-33`). No Acrylic (`DWMSBT_TRANSIENTWINDOW` = 3).
  The HWND surface reports PREMULTIPLIED on the dev box (`docs/validation-window-backgrounds.md:58-59`). Not visually
  qualified.
- No transparency preference. The snapshot has `high_contrast` and `reduce_motion` only (`platform/preferences.c3:6-8`).
  The packet flags have bits 1 and 2 only (`windows/native/preferences.h:37`).
- Framework contract waits on this. `material:` = ✗, and the fallback is always taken (D9)
  (`framework-language.md:186,371`). Material token = `{tint, blur, saturate, edge, rim, fallback}` (`:212`). The
  engine takes the fallback when there is no capability, transparency is reduced, or the budget is exceeded, and it
  reports which. Layout never changes (`:217-218`). `transparency: full|reduced` → "OS preference not read" (`:215`).

## Consumers
- Lumen (`docs/reference/veryaos`):
  - Frost = `blur(24px) saturate(1.5)` and Clear Glass = `blur(36px) saturate(1.8)` (`components/bundle.css:20-21,64`,
    `tokens/tokens.css:88-89`).
  - Lite / reduce transparency → `glass-solid`, `backdrop-filter: none`, rim kept (`bundle.css:22,65`,
    `docs/Materials.md:35`, `tokens.json:19`).
  - Glass is never stacked on glass. One blur per window plus one per open flyout (`Materials.md:8-9,32`).
  - "Lite by default, rich when it can", including low-end hardware (`README.md:15`).
  - Frost = window chrome, Clear Glass = floats over everything (`README.md:10`).
- Ember: first-class backdrop blur primitive, downsample + Kawase/dual filter, built into pass order from the start
  (`docs/reference/native-ui-framework-design.md:25,95,136`). Milestone 6 "glass panel over animated content, no
  artifacts" (`:255`).

## Approach
### 1. Window material vs in-app backdrop (recommendation: both, distinct roles)
- **Window-level = DWM.** The app can't read other windows or the desktop; screen capture is out (privacy, latency,
  cost). DWM costs 0 app GPU and handles transparency-off, inactive window and energy saver itself. Append
  `BackgroundAppearance.ACRYLIC` (ordinal 5) → attribute 38, value 3, build ≥ 22621. Below that build: existing
  BLURRED accent path or opaque.
- **Wayland (os-shell.md R-6).** Window-level = compositor blur via ext-background-effect-v1 region from
  BEHIND_WINDOW records; client draws tint / rim / edge / shadow; saturation + strength = compositor policy
  (`verya_shell_v1`). Embedded hosts: BEHIND_WINDOW samples nothing Ptah owns → host composites or solid fallback.
- **In-app backdrop = `Element.material`.** For content over in-window content: menus, flyouts, the Shelf, sidebars
  over scrolled content.
- **Composition is free.** On a MICA window the clear is 0 (`window_background.c3:8`). A blur of transparent
  premultiplied pixels stays transparent, so glass shows tint + blurred app content + DWM material through the
  remaining alpha.
- Framework policy (FW side): root/window `material` token → `set_background_appearance`; element `material` → engine
  material. Lumen windows are opaque (`README.md:10` "Mica role = opaque surface-base") → in-app does the heavy work.

### 2. Scene records (UI)
- `ui::Material {float blur /*CSS σ, logical px*/; float saturate /*1 = none*/; float noise /*0..0.1*/;
  Color tint; Color fallback; MaterialPolicy policy {AUTO, FALLBACK, FULL}}`.
  - `Element.material(Material)` is stored in the cold-ext pool (`node-storage.md` §Approach 1,6); NodeData `$assert`
    unchanged.
  - Refinement extended bit 40 `MATERIAL`. Tint is painted by the material quad, not the element background, so the
    fallback replaces the tint as Lumen Lite does.
- `paint_node` (`elements/tree.c3:866-939`):
  - capture index = `own_first` (`:874`), before own outer shadows → own shadow excluded from the backdrop, as in
    Chromium;
  - composite quad emitted first inside the clip body (`:891`), before background (`:892`) → covers the shadow interior
    where the backdrop is opaque.
  - Deferred / anchored menus paint after the tree (`:950`) → their backdrop is the whole tree.
- `gpu::Backdrop {uint capture, quad, target_group; Rect sample; float sigma, saturate; uint flags}`. Frame array, cap 16.
  - The composite quad is a normal `Quad` (132 B, `primitives.c3:34` assert kept) with `image_mode 10`. Modes 0-8 are in
    use (`quad.wgsl:306-332`) and 1.5P takes 9.
  - Lanes:
    - rect = bounds ∩ clip; shape = bounds; radii = corner radii;
    - color0 = tint (linear straight), color1 = fallback;
    - payload = (backdrop index, saturate, opacity, flags {fallback=1});
    - gradient = (sample.x, sample.y, 2^-k, noise).
- `scale_output` (`scene_scale.c3`): sample rect and σ × device scale. Sample = bounds expanded 3σ, clipped to the target
  and snapped outward to a 2^k-px grid in target space → no shimmer when a panel moves.
- `fade_quads` (`opacity.c3:8`): mode 10 scales the opacity lane (payload.z) plus tint.a and fallback.a.
- Cache replay rebases capture/quad (`views/cache_paint.c3:3-15`). Records live in `FrameTables.backdrops` (C-E3).

### 3. Renderer chain
- Any backdrop (or 2.5B group) in the frame → frame texture path (2.5B step 2: surface format, UNORM view,
  RENDER_ATTACHMENT | TEXTURE_BINDING | COPY_SRC, one blit). Frames without either keep today's single pass
  (zero-cost invariant). Offscreen uses the same path.
- At each capture index: end pass → chain → resume pass with LOAD.
  - Chain reads the frame/layer texture directly (pass ended → bindable). No level-0 copy, except σ < 0.5:
    `copyTextureToTexture` region, nearest sample.
- Filter math (shared pure module `render/material_math.c3`, used by renderer and CPU twin):
  - σ_d = σ_css × scale, clamped ≤ 128 device px (`material_clamped` counter). k ≥ 0:
    - σ_d < 1.756 (σ_d² < V(1) + 0.25·4) → k = 0: Gaussian at device resolution, composite reads the texel directly
      (V_up(0) = 0). The k = 1 chain alone spreads σ 1.44, so σ 1 needs this tier (M2).
    - else k ≥ 1 = smallest level with σ_d / 2^k ≤ 4.
  - Down passes 1..k: dual-filter downsample (Bjørge 2015), 0.5·S(c) + 0.125·Σ four diagonal half-texel bilinear taps.
  - Residual Gaussian at level k: σ_r² = (σ_d² − V_down(k) − V_up(k)) / 4^k.
    - V = effective variances of the chain and of the upsample: V_down(k) = (4^k − 1)/4, V_up(k) = 4^k/3 (k ≥ 1),
      re-derived by the twin and re-checked by a test.
    - Separable H+V passes, linear-sampling pairs (Rákos 2010), radius ⌈4σ_r⌉ (σ_r ≤ 4 → ≤ 8 pair weights in a
      uniform; 3σ cut the tail, 2.7 codes near black at σ 128), weights variance-matched to σ_r².
    - σ_r² < 0.25 → skip the Gaussian passes (no plan() result above the copy floor hits this).
  - Composite (`fs_backdrop`, own pipeline, same vertex layout and blend as `renderer.c3:201-205`):
    - cubic B-spline upsample of level k via 4 bilinear taps (Sigg & Hadwiger 2005);
    - saturate on straight encoded sRGB (Filter Effects 1 matrix, browser-like), clamp, decode;
    - tint src-over in linear light;
    - interleaved-gradient noise (Jimenez 2014): ±0.5/255 dither always, + `noise`;
    - rounded mask (`quad.wgsl:135`) × opacity.
  - flags.fallback → fallback colour × mask, no texture read.
- Blur runs in linear light: storage has an sRGB view that decodes and filters correctly (M-2).
  Storage = pool textures in the target format (2.5B D4). The twin quantises to 8-bit sRGB at every level, matching the
  GPU.
- Bindings:
  - `material.wgsl`: fullscreen triangle, entries `down`, `gauss_h`, `gauss_v`. Group 0 = source texture + linear clamp
    sampler + uniform with dynamic offset.
  - Composite: group 2 = backdrop level-k texture + sampler. Group 1 = 2.5B origin.
  - Pipelines and bind groups are created lazily on the first backdrop frame and released in `device_recovery.c3`.
  - Pool = 2.5B pool (64 px buckets, 120-frame idle evict, shared 64 MiB cap).

### 4. Batching, nesting, groups
- Hoist: backdrop j shares the pass break of an earlier backdrop i (same target group) if no quad in
  [capture_i, capture_j) intersects sample_j. Rect test is O(range) with ≤ 16 × 8192 tests.
  - Lumen titlebar + sidebar → 1 break.
  - All hoisted chains run in that break; composites stay in paint order. Batch splits at each mode-10 quad
    (bind group 2).
- Nesting: a material inside a material reads the current target (it sees the parent's glass). Depth ≤ 2, deeper →
  fallback. The spec "Backdrop Root" isolation is LATER (R3, M-4).
- Inside a 2.5B group: capture reads that group's layer texture = Filter Effects 2 Backdrop Root. Outside the layer's
  content it is transparent.
- Damage: the engine redraws whole frames, so the GPU work is bounded only by the sample rect. Reusing the blurred
  result while content is static = R1.

### 5. Fallback + reduced transparency
- UI-decided (no record, no pass break): emit a solid rounded quad (paint_mode 0) in the fallback colour.
  Reasons: REDUCED (OS or manual), CONTRAST (high contrast), POLICY (FALLBACK). Layout untouched.
- Renderer-decided (flag bit patched in staging, never silent): COUNT (> 16), POOL (cap), SIZE (> device
  `maxTextureDimension2D`), CPU_ADAPTER (`wgpuAdapterGetInfo` type CPU, unless policy FULL), LOST.
  `Renderer.material_stats() {backdrops, hoisted, passes, fallbacks[reason], pool_bytes}`.
- No compute shaders and no optional features → no capability-tier split. The software adapter is the "low end".
- OS read:
  - `IUISettings4::get_AdvancedEffectsEnabled` = Settings "Transparency effects", inside the existing scoped WinRT
    read (`preferences.h:23-48`). QueryInterface on the same instance; no registry (`preferences.h:1`).
  - QueryInterface fails (pre-18362) → `transparency_known = false` → full.
  - Packet flags: bit 4 reduce_transparency, bit 8 known. Packet abi 1 → 2.
- Change notification: `ImmersiveColorSet` WM_SETTINGCHANGE → PREFERENCES_CHANGED (`window_preferences.h:6-8`). M5
  records whether a transparency toggle fires it. If not, re-read on activation; no retained subscription.
- `FrameScheduler.reduce_transparency / set_reduce_transparency / transparency_policy` mirror motion
  (`core/frame_scheduler.c3:23-30`, `system_preferences.c3:14,19-29`).
  - The framework theme mode `transparency` reads it.
  - The view cache key gains a transparency bit.
  - Inspection reports the UI reason per element (`testing/inspection.c3`).

## Budgets (estimates from bandwidth arithmetic; M7 measures, else records "unmeasured")
- Unused: no records → no frame texture, pool, pipelines or uploads. Byte-identical captures. CPU cost = one count check.
- GPU traffic:
  - frame texture + blit = 2 × 8.3 MB at 1080p, 2 × 33 MB at 4K;
  - chain ≈ 6.7 B per sampled px;
  - k = 0 tier (σ_d < 1.756): no down passes, but H runs at full resolution into a full-region intermediate
    (≈ 8 B per sampled px: write + read) with ≤ 4 pairs per pass; V fused into `fs_backdrop` (M3) saves the second
    store.
- Targets:
  - Lumen 1080p (titlebar + flyout): ≤ 0.5 ms iGPU, ≤ 0.15 ms dGPU;
  - full-window 4K σ 54: ≤ 3 ms iGPU, ≤ 0.6 ms dGPU;
  - CPU hoist + admission ≤ 0.05 ms typical, ≤ 0.2 ms at caps.
- Memory: chain ≈ region px × 4 B / 3 (full 4K ≈ 11 MB, Lumen flyout at 150% ≈ 0.6 MB). Frame texture 8.3 / 33 MB is
  shared with 2.5B. Total under the shared 64 MiB pool cap.

## Format / bump plan
- Nothing persisted. Quad stays 132 B. New `image_mode 10`. `FrameTables` gains `backdrops` (C-E3).
- New WGSL `material.wgsl` + `fs_backdrop`. Bind groups 0 / 1 (2.5B) / 2.
- Preferences packet abi 1 → 2. C and C3 change in the same commit, `Snapshot.equals` updated.
- `BackgroundAppearance` append ACRYLIC = 5:
  - bounds `>4` → `>5` at `platform/window_background.c3:7,14`, `render/wgpu/window_background.c3:12`,
    `window_background.h:18`;
  - fact[4] 4 → 5 (`window_background.h:53`).
- Public C3 is appends only. If the E-A3 snapshot exists, `config/engine-public-api.txt` is updated in the same commit.

## Security review
- No net and no persistence. Untrusted-ish input: framework bundles feed material values. Admission caps, each shown
  red without its check:
  - backdrop count 16; σ finite, 0..128 device px (clamp + counter); saturate finite, 0..8; noise 0..0.1;
  - capture ≤ quad < count; quad is mode 10; payload index matches;
  - sample finite and inside the target; depth ≤ 2.
- Review points (reviewer high):
  - M1: UI admission;
  - M3: renderer admission, since an out-of-bounds texture region means a validation error or device loss;
  - M5: WinRT QueryInterface / Release paths.

## File map
- New:
  - `src/ui/material.c3`, `src/render/material_math.c3`, `src/render/wgpu/materials.c3` (chain encode, pipelines,
    stats), `src/render/wgpu/shaders/material.wgsl`;
  - `tests/unit/{scene_backdrops,material_math}.c3`, `tests/focused/material_tree.c3`,
    `tests/data/material_reference.c3` (twin; `tests/data` compiles in portable and Windows test builds),
    `tests/renderer/{material_pixels,material_perf}.c3`;
  - `tools/check-material-pixels.ps1`, `docs/materials.md`.
- Edit:
  - UI: `src/ui/{scene,scene_scale,opacity}.c3`, `src/ui/elements/tree.c3` (`:874-892`),
    `src/ui/views/{cache_paint,cache_values,cache_key}.c3`, `src/ui/style/{values,merge,element,builders}.c3`;
  - render: `src/render/primitives.c3`, `src/render/wgpu/{renderer,layers (2.5B new),readback,device_recovery,
    window_background}.c3`, `shaders/quad.wgsl`;
  - platform + core: `src/platform/{preferences,window_background,desktop}.c3`,
    `src/platform/windows/native/{preferences.h,window_background.h}`,
    `src/core/{system_preferences,frame_scheduler,frame_values}.c3`, `src/testing/inspection.c3`;
  - docs: `window-backgrounds.md`, `port-map`.
- Lead-only: `tests/unit/runner.c3`, `ROADMAP.md`, `framework-language.md:186,217,371` (lift D9),
  `blend-layers.md` §Interactions, `docs/validation-*`.

## Steps: Phase M1 (cap 7, one session each)
M1 [O] Scene + UI, CPU only.
   - Work: `Material`, `Element.material`, `Backdrop` records, mode-10 quad, validation, scale/snap, fade lane, cache
     rebase, FrameTables. The renderer draws mode 10 as fallback for now, so the screen stays correct.
   - Check `scene_backdrops.c3`:
     - rejects count 17, capture > quad, non-mode-10 quad, σ NaN/−1, saturate 9, sample outside target;
     - 150%: σ 24 → 36, origin snapped to 16 px;
     - replay rebased (skip → red); fade scales payload.z (skip → red); capture == own_first (after shadows → red).
   - Security review.
M2 [O] Math + CPU twin.
   - Work: `material_math.c3` (k chooser, V table, pair weights, saturate matrix, B-spline weights),
     `material_reference.c3` (double precision, 8-bit sRGB quantised per level). Can run in any lane; no shared files.
   - Check `material_math.c3`:
     - weights sum 1 ± 1e-6;
     - twin impulse σ_eff within 3% for σ {1,4,8,24,36,54,128} (drop variance subtraction → 24/36 red);
     - step edge vs erf ≤ 2/255;
     - saturate(1) = identity, saturate(0) = FE1 luma; k table.
M3 [O] Renderer chain (needs 2.5B step 2).
   - Work: `material.wgsl`, `fs_backdrop`, lazy pipelines, group 2, pass break, recovery release.
     - k = 0: uniform branch in `fs_backdrop` (direct texel read, no B-spline); fuse the V Gaussian pass into
       `fs_backdrop` (skip the second full-res store).
     - `material_pixels` must compile `tests/data/material_reference.c3` (focused script lists it, like
       `font_fixture.c3`).
     - Twin is RGB only: assert opaque backdrop alpha in the pixel cases, or compare alpha separately.
   - Check `material_pixels` on DX12 + Vulkan:
     - GPU vs twin ±2/255 for stripes / checker / photo × σ {0,4,24,54} × 100/150%;
     - r 12 corners, window-edge clamp, saturate 1.5/1.8, Lumen glass-pane tint;
     - `no_material_byte_identical` vs master; `resources_zero_without_material`.
   - Mutations: blur in encoded domain → red; drop grid snap → moving-panel diff red.
   - Security review, reviewer high.
M4 [O] Batching, nesting, groups, deferred.
   - Check:
     - titlebar + sidebar → `passes` = 1 break;
     - intersecting range → 2 breaks (hoist ignoring intersection → pixel red vs twin);
     - nested sees parent composite; depth 3 → fallback + counter;
     - inside isolate group → transparent outside layer;
     - anchored flyout over text = twin.
M5 [O] Fallback + reduced transparency.
   - Work: packet abi 2, IUISettings4 read, scheduler policy, tree fallback quad, renderer reasons, stats,
     inspection, cache bit.
   - Check:
     - `tests/unit/preferences.c3` fake api: AdvancedEffects false → reduce; QueryInterface fail → known false + full;
     - `material_tree.c3`: reduced → 1 solid quad, 0 records, layout boxes identical; toggle → cached view misses
       (drop key bit → red); 17th → fallback ±1 + counter; forced CPU adapter → fallback;
     - record whether WM_SETTINGCHANGE fires on toggle.
   - Security review.
M6b [S] Blur-region hook (os-shell.md R-6).
   - Work: `WindowServices.blur_region_set(window, RoundedRect[] ≤ 16)` from BEHIND_WINDOW records; Windows = no-op
     (DWM unchanged). M5 Linux source later: portal contrast / reduced-motion + VeryaOS reduce-transparency key;
     host-driven apps: host sets.
   - Check: 3 glass elements → 3 rounded rects; reduced transparency → empty region; 17th → capped.
M6 [S] Window ACRYLIC.
   - Work: append ordinal 5 → value 3, gate ≥ 22621, bounds, fact, docs.
   - Check:
     - native fake-api test: attribute 38 gets 3; ordinal 6 rejected; old packets unchanged; ACRYLIC → 2 mutation red;
     - pixel `material_over_transparent_window`: clear 0 → output α = tint α ±1.
M7 [O] Gate.
   - `material_perf`: 1080p/4K, Lumen pair + full-window worst, timestamp queries if the adapter exposes them, else
     "unmeasured"; CPU hoist; pool peak.
   - `docs/materials.md`; lead lifts D9.
   - Human check Q-M (user-run): Lumen flyout/Shelf vs browser at 100/150/200%, OS transparency toggle, Mica window +
     glass.
   - `check-runtime`, `check-portable -Unchecked`, `build-prototype --headless --hidden-verify`, all pixel suites;
     implementation notes.

## Steps: Phase M2 follow-up (cap 4; each kept only if A/B wins)
R1 [O] Reuse the blurred result when pre-capture quads intersecting sample (hash) + text atlas / image page generations
   are unchanged.
   - Check: static wallpaper → 0 chain passes on frame 2; atlas slot reuse → invalidates (drop generation → red).
     A/B GPU.
R2 [O] Direct-surface path when surface caps carry TEXTURE_BINDING, or every backdrop is reused → no blit.
   - Check: byte-identical vs frame-texture path; A/B iGPU 4K.
R3 [O] Spec Backdrop Root for nested materials (material = isolated 2.5B group), on a consumer trigger.
   - Check: nested child sees only parent content, vs twin.
R4 [S] RGBA16F chain (if banding is shown) + mirror edge mode.
   - Check: gradient-banding metric; edge test vs twin.

## Verification
- Unit + focused (`check-focused-runtime -Fast`, then full) per step.
- Headless offscreen GPU vs CPU-twin goldens on DX12 + Vulkan. A missing adapter = explicit skip, never pass.
- Every guard shown red on old code or mutation.
- Full frozen suites at M7.
- Live presentation, DWM visual effect, cross-GPU, perf qualification and OS-toggle behaviour are not run by agents;
  never reported passed.

## Order
- M1 ← 1.5H3 (Scene arrays) + 1.5H2 step 6 (cold-ext) + FrameTables owner (A3, 1.5P step 5 or 2.5B, whichever is
  first).
  - `tree.c3` paint_node only at a sync point; serial with E-CSS A5/A6, GAP-S4, 2.5B step 5.
- M2 any time (free lane).
- M3 ← M1, M2, 2.5B step 2. `renderer.c3` / `quad.wgsl` have one owner at a time: after E-CSS A3, 1.5P step 5 and
  2.5B step 3.
- M4 ← M3 + 2.5B step 3. M5 ← M1; its native/preferences part is independent. M6 any time, serial with 2B-2 native
  window edits. M7 last. R* after M7.

## Conflicts (flagged; default in brackets)
- `blend-layers.md` §Interactions B2 = "brightness + separable Gaussian + `backdrop_blur`" ↔ `Element.material`,
  dual-filter + residual Gaussian, no brightness consumer. [this doc wins; lead edits]
- 2.5B "no groups → single pass" ↔ backdrops also trigger the frame texture. [extend the trigger]
- Refinement bits: E-CSS bit 14 ↔ 2.5B's "13-35 = 2.5A/C". MATERIAL takes 40. [lead owns the table]
  **Decision:** E-CSS `BORDER_COLORS` = 14 and S4 `SHADOW` = 13 stay; the 2.5A/C reservation moves from 13-35 to
  15-39 (both postponed per K10, nothing in code carries the old numbers). Registry below (extended word, `ulong
  extended_fields`; today `EXTENDED_FIELDS` = bits 0-12, `src/ui/style/values.c3:27`). Bit numbers in the owning docs
  are provisional; the lander assigns at landing and whichever of two claimants lands second renumbers
  (`api-gaps-w15.md` S4/2A rule).
- C-E3 `FrameTables {paint; curves; groups; backdrops}`: `backdrops` added; one struct, created by whichever of E-CSS
  A3 / 1.5P step 5 / 2.5B lands first (`engine-css-transitions.md` C-E3; `path-coverage.md`, `blend-layers.md` now
  point here). The 2.5B frame-texture trigger ("frames without groups → single pass") also fires for backdrops.
- `blend-layers.md` B2 note = superseded by this doc (`Element.material`, dual filter + residual Gaussian, no
  brightness consumer); pointer applied.
- `framework-language.md` D9 note "lifted after E-M M5" added at the D9 lines; not lifted yet.

Extended-bit registry (Refinement `extended_fields`):

| bits | owner | source doc | status |
|---|---|---|---|
| 0-12 | existing fields (`EXTENDED_FIELDS`) | `values.c3:27` | landed |
| 13 | S4 `SHADOW` | `api-gaps-w15.md:58` | planned |
| 14 | E-CSS `BORDER_COLORS` (E-CSS bits 14+) | `engine-css-transitions.md:80` | planned |
| 15-39 | 2.5A/C reservation (moved from 13-35): direction + logical edges (`layout-direction.md`, 21 bits), writing modes (`writing-modes.md`, 2 bits) | K10, postponed | reserved |
| 36 | 2A `rem_size` | `text-style-cascade.md:101` | planned, inside 15-39: assign at landing |
| 37-39 | 2.5B `blend_mode` / `isolate` / `group_opacity` | `blend-layers.md:117` | planned, inside 15-39: assign at landing |
| 40 | E-M `MATERIAL` | §2 above | planned |

Open overlap, flagged: 2.5A/C need 23 bits, 2A + 2.5B need 4 more, i.e. 27 in a 25-bit block (15-39). The owning docs
still carry the old numbers (13-35 / 36 / 37-39). The extended word has 64 bits, so overflow goes above 40 at landing
(first free after MATERIAL = 41). The table is the registry: update it in the same commit that lands a bit.

## Open calls (defaults taken)
- M-1: both window DWM and in-app material, roles as §1 [both].
- M-2: blur in linear light (deviation from browser encoded blur), saturate encoded [yes].
- M-3: own outer shadow excluded from the backdrop and covered inside the box [yes].
- M-4: nested reads current target, depth ≤ 2 [yes; spec root = R3].
- M-5: caps 16 / σ 128 device px clamp / saturate 8 / shared 64 MiB pool.
- M-6: high contrast → fallback [yes].
- M-7: CPU adapter → fallback unless policy FULL [yes].
- M-8: composite = src-over, not replace [src-over; equal on opaque backdrops].
- M-9: edge clamp [mirror = R4].
- M-10: inactive window keeps glass (Fluent goes solid; Lumen silent) [keep].
- M-11: noise 0 by default, dither always.
- M-12: hardware bilinear in chain [yes; manual taps if GPU vs twin > ±2].
- M-13: packet abi bump [yes].

## Attribution
- Original Ptah code. Algorithms from:
  - W3C Filter Effects 1 (blur σ, saturate matrix) and Filter Effects 2 (backdrop-filter, Backdrop Root);
  - Bjørge, "Bandwidth-Efficient Rendering", SIGGRAPH 2015 (dual filter);
  - Rákos 2010 (linear-sampled Gaussian);
  - Sigg & Hadwiger, GPU Gems 2 ch. 20 (B-spline via bilinear);
  - Jimenez 2014 (interleaved gradient noise).
- Microsoft DWM / UISettings: API use only.
- No Skia or Chromium code.
- Edited files keep their Zed Apache-2.0 headers: `device_recovery.c3:1-3`, `opacity.c3:1-2`,
  `platform/window_background.c3:1-2`, `window_background.h:1-3`, `platform/preferences.c3:1-2`, `quad.wgsl:123`.
- Any copied code → lead adds a notice (`third-party-notices.md`).

## Implementation notes
- M2 (`render/material_math.c3` module `render::material`, twin `tests/data/material_reference.c3`, checks
  `tests/unit/material_math.c3`, focused `tests/focused/material_math.c3`):
  - V table = closed forms V_down(k) = (4^k − 1)/4, V_up(k) = 4^k/3; twin (double, phase-averaged impulse) re-derives
    them to 1e-9.
  - Deviations, each measured in the twin:
    - k = 0 tier for σ_d < 1.756 (k = 1 chain floor is σ 1.44; σ 1 was unreachable with k ≥ 1). At k = 0 the
      composite reads the texel directly, V_up(0) = 0 (B-spline at integer phase gave σ 1 error 18.5%). M3 needs a
      uniform branch in `fs_backdrop`.
    - Gaussian radius ⌈4σ_r⌉, not ⌈3σ_r⌉: still ≤ 8 pairs (σ_r ≤ 4). 3σ cut the tail; 8-bit step edge reached
      2.74/255 encoded near black at σ 128, 4σ gives ≤ 0.93.
    - Pair weights are variance-matched (spread solved so the truncated discrete kernel variance = σ_r² exactly).
  - Step-edge gate: encoded sRGB units vs Φ with Sheppard-corrected σ (√(σ² − 1/12), since σ = discrete kernel
    variance). Linear light is only gated unquantised (≤ 0.5/255): near white one 8-bit sRGB code = 2.27/255 linear.
  - Measured (8-bit per level; σ over up to 8 phases, edge over up to 4): σ error ≤ 0.33%; edge ≤ 0.93/255 encoded, ≤ 2.01/255 linear.
    Dropping the variance subtraction → 24: 3.34%, 36: 5.58% (red; in-suite guard).
