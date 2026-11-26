# ImageCache, Img states, ObjectFit, Svg element — W3B

Status: design 2026-11-13 (research lane). Ports pinned GPUI `f0d896f2` `elements/image_cache.rs`, `elements/img.rs`,
`elements/svg.rs`, `style.rs` ObjectFit and `asset_cache.rs` CachedLoad. Covers RENDER-10 (ImageCache) plus the
batch 3/4 fold-ins: image_cache (12 items), Img fallback/loading, ObjectFit ScaleDown/None, and Svg element
data/external_path/path/with_transformation. W4C later replaces the PNG/QOI decoders behind the seam defined here.

## Problem
- Images decode only through synchronous explicit calls: `image::decode(registry, bytes)` (`src/assets/decode.c3:92-108`),
  then `Element.picture(Owner)` (`src/ui/elements/tree.c3:181-184`). No keyed cache, no async load, no loading or
  failed state.
- `ImageFit` has only CONTAIN, STRETCH, COVER (`tree.c3:26,430`). Fit math inline in `src/ui/elements/image.c3:9-20`.
- No Svg element. Only `Scene.svg(cache, name, ...)` (`src/ui/svg_paint.c3:7-19`): named assets only, rejects rasters
  larger than 512 px (`:15`).

## Source facts (checked 2026-11-13)
C3:
- `image::Registry` and `rgba`/`from_frames` are main-thread bound (`src/assets/image.c3:31-36,55-68`,
  `animation.c3:17-41`). Limits: 4096 px per dimension, 256 frames, 64 MiB frame pixels, 80 MiB encoded
  (`image.c3:11`, `animation.c3:5-6`, `decode.c3:4`).
- Decoders: QOI original from-spec decoder (`qoi.c3`; std codec diverges from the spec), PNG/JPEG via WIC (`platform/windows/wic.c3:50-94`), GIF/WebP via native ABI
  (`codec.c3:11-35`, `native/image/src/lib.rs:4-7`).
- WIC keeps mutable globals `live_objects, live_com_scopes, fail_at` (`wic.c3:20,58-59`): not safe off main thread.
- Atlas rebuilt every frame: reset in `begin` (`tree.c3:604`), `prepare` at `Frame.add` (`:719`). 64 cached images per
  frame, 7 extra pages capped at 64 MiB (`assets/atlas.c3:12-24,58-97`). Tree drops its Owner after copying
  (`tree.c3:567`). No GPU texture to evict.
- `svg::Cache`: named-only LRU, max 32 documents + 32 rasters, synchronous main thread (`assets/svg/cache.c3:34-45,98-142`).
- SVG backend rejects DTDs, external hrefs, `image`, `text`, `filter`, `script`; limits input to 1 MiB, 16384 nodes,
  depth 128 (`native/svg/src/lib.rs:17-39`); rasters to 4096 (`render/svg/backend.c3:29-36`).
- Asset names reject `..`, `\`, `:` (`assets/source/names.c3:9-25`). `Source.load` is main-thread only
  (`source.c3:128-137`).
- Executor: shared pool 2 workers (`core/background.c3:73,93`); app-wide task limit 64 (`core/app.c3:15`); max 8
  Dedicated threads (`core/dedicated.c3:7,135`); jobs check `cancelled()` (`background_values.c3:132`);
  `App.invalidate` (`core/app.c3:212`); keyed element state + animation-frame wait
  (`ui/elements/element_state.c3:154,237,286`).
- Sampling bilinear, no mips (`render/wgpu/shaders/quad.wgsl:103-122`, 1C).
- `SpriteTransform` affine compose (`ui/sprite_transform.c3:8-22`).

Pinned:
- `ImageCache` trait: `load -> Option<Result<Arc<RenderImage>>>`, None = loading. `AnyImageCache` erases it.
  `image_cache(provider)` element pushes `window.with_image_cache` for children (`image_cache.rs:14-153`).
- `ImageCacheItem` wraps CachedLoad: decode on background executor, completion notifies views that called
  `use_image` (`image_cache.rs:155-185`, `asset_cache.rs:14-67`).
- `RetainAllImageCache`: HashMap keyed by u64 FxHash of Resource. Never evicts despite doc comment "LRU".
  API `new/load/clear/remove/len/is_empty`; `retain_all(id)` keeps it in element state (`image_cache.rs:213-322`).
- Img:
  - Sources Resource{Uri, Path, Embedded}, Render, Image, Custom (`img.rs:36-122`).
  - Cache choice: per-Img cache, else cache stack top, else global `use_asset` (`:304-310,523-542`).
  - Loading: nothing until `LOADING_DELAY` = 200 ms, then loading element as replacement child; timer task notifies
    view; needs global id (`:28,396-418`).
  - Error: fallback element (`:386-395`).
  - Auto width/height from image size + aspect (`:344-376`).
  - Animation advances by frame delays unless reduce-motion (`:312-342,378-384`).
  - Paint `paint_image(bounds, fit_bounds, radii, ...)`; visible region bounds ∩ fit bounds, sub-tile cropped
    (`:476-500`, `window.rs:5305-5401`).
- `Img::extensions` lists 22 formats (`img.rs:208-214`).
- SVG bytes inside Img rasterize at intrinsic × `SMOOTH_SVG_SCALE_FACTOR` 2 (`img.rs:665-668`,
  `svg_renderer.rs:81,195-229`), clamped to 8192 (`:270-293`).
- `ObjectFit::get_bounds` (`style.rs:29-139`): Fill, Contain, Cover; ScaleDown = Contain if either image side larger
  than bounds, else original size centred; None = original size at bounds.origin (top-left, not CSS-centred). Uses raw
  image pixels, not render size.
- Svg (`svg.rs:15-70,121-189`): `path` = asset name; `external_path` = `fs::read` via `use_asset`, async, any path;
  `data` keyed `__binary_svg__{hash}`; paints only if text color set; layout plain style.
- `Transformation{scale, translate, rotate}` → matrix around bounds centre; no effect on layout or hitbox
  (`svg.rs:204-277`).

## Approach
1. **Decode seam.** Split decode:
   - `image::decode_pixels(char[] bytes, Limits, Cancel*) -> Decoded{frames, density}`: pure, thread-agnostic, never
     touches a Registry.
   - `image::publish(Registry*, Decoded*) -> Owner`: main thread.

   `decode()` = `decode_pixels` + `publish` (byte-identical). Each format behind
   `fn Decoded? decode_<fmt>(bytes, Limits, Cancel*)`, chosen by magic bytes. W4C swaps `decode_png`/`decode_qoi` for
   stdx ByteCursor decoders with same signature + contract: check Limits before any allocation; output straight-alpha
   sRGB RGBA8; poll Cancel per row/chunk. WIC counters → atomics; `fail_at` → thread-local. Bytes matching no raster
   magic and starting with `<` (after optional BOM/whitespace) → svg backend at 2× intrinsic, clamped proportionally to
   4096, `density = 2` (D6).
2. **Loader.** One `gpui::Dedicated` decode thread per App, opened lazily (D3). Job = read (Path only) → decode_pixels
   → done. Embedded bytes read on main thread (`Source.load` main-thread only), moved into job. Completion collected on
   main thread: publish, update entry, `App.invalidate()` (D4).
3. **Cache** (`image_cache::Cache`):
   - Key = kind + exact bytes of name or absolute path. Inline bytes keyed by 64-bit hash + length, exact compare
     against retained copy (D2).
   - Phases LOADING, READY(Owner), FAILED(fault). LRU stamps + frame epoch.
   - Limits: entries (default 256, max 4096), decoded bytes (default 256 MiB), in-flight (default 4, max 8), encoded
     bytes per item (default 32 MiB), deadline (default 10 s).
   - LRU policy: on admission evict least-recently-used entries not used this frame; if still over cap, admit, count
     `overrun`, trim at next `end_frame`.
   - RETAIN_ALL policy (pinned parity): never evict; at cap new load → FAILED(CAPACITY) (D1).
   - LOADING entries count toward entry cap; encoded bytes count until decode finishes.
   - `remove`/`clear`/`close` cancel jobs; never publish after close. A job that sees the cancel before it ends
     disposes its pixels on the worker; a result that finished first is disposed on the main thread at harvest or
     close (task release), unpublished.
4. **Img** (`Frame.img(parent, Element, ImageSource, ImgOptions)`):
   - Resolve `opts.cache`, else `Frame.@with_image_cache` stack top, else App default cache.
   - READY: set picture; auto size/aspect from logical size (size / density).
   - LOADING: per-node keyed state `{started_ms, Player}`. Before 200 ms request animation frame at `200 - elapsed` ms;
     after, run `loading` builder under img node (D7, D8).
   - FAILED: run `fallback` builder.
   - Atlas prepare at `Frame.add` returns CAPACITY → node without picture, run fallback, increment `atlas_overflows`.
     Never fail the frame.
   - Animated images use `image::Player` with reduce-motion (`animation.c3:44-68`).
5. **ObjectFit.** Pure `fit_bounds(area, image_logical_size, fit)` in double; non-finite rejects. bw, bh = bounds;
   iw, ih = image; rb = bw/bh, ri = iw/ih:
   - Contain: rb > ri → (iw·bh/ih, bh), else (bw, ih·bw/iw), centred.
   - Cover: rb > ri → (bw, ih·bw/iw), else (iw·bh/ih, bh), centred.
   - ScaleDown: iw > bw or ih > bh → Contain; else (iw, ih) centred.
   - None: (iw, ih) at bounds origin (D5).
   - Stretch/Fill: bounds.

   Paint stays clip(area) + sprite/sprite_masked → visible region = pinned bounds ∩ fit.
6. **Svg element** (`Element.svg_path(name)`, `.svg_data(bytes)`, `.svg_external(path)`, `.svg_transform(SvgTransform)`):
   - Ink = `foreground` (2A cascade text color once merged); skip if alpha 0 (pinned skips with no color).
   - `path`, `data` rasterize synchronously via `svg::Cache` (D12); `data` gets BYTES key (hash + length, exact compare).
   - `external` loads bytes via image_cache loader (bounded read); parsed doc cached under EXTERNAL key; paint skipped
     while loading.
   - Transform → `SpriteTransform`: `translate(c + t)·rotate(r)·scale(s)·translate(-c)`, c = logical centre; no
     scale-factor term (logical coords). Layout and hit-testing untouched.
   - `Scene.svg` 512 px cap → 4096 with pinned-style proportional clamp (lazy extra pages).

## API (C3 values, typed handles; raw ABI private)
- `image_cache::Cache.init(app, &images, source, CacheLimits = {}, Policy = LRU)`; `.load(ImageSource)` →
  `LoadState{phase, Owner image /*clone, caller releases*/, fault error}`; `.peek` (pinned `get`, no subscription),
  `.remove`, `.clear`, `.len`, `.is_empty`, `.stats`, `.close`. `Handle` = checked weak ref (pinned AnyImageCache).
  `CustomLoad{fn, ctx}` stands in for pinned Custom / ImageCache trait.
- `ImageSource{EMBEDDED name | PATH abs | BYTES | OWNER}`: borrowed until `load` returns; BYTES copied.
- `Frame.@with_image_cache(Handle; body)`, `Frame.@retain_all_cache(node, key; body)` (cache in keyed element state,
  closed on state drop), `Frame.img(...)`, `ImgOptions{cache, fit, tint, grayscale, loading, fallback}`.
- `img_extensions()` → {png, jpg, jpeg, gif, webp, qoi, svg} (D10).
- `enum ImageFit { CONTAIN, STRETCH, COVER, SCALE_DOWN, NONE }`; ordinals 0-2 unchanged; `FILL` aliases STRETCH.
- `ui::SvgTransform{float sx, sy, tx, ty, radians}` + `svg_scale/svg_translate/svg_rotate` and `with_*` builders.

## File map (3B lane owns all; tree.c3 edits limited to enum, fields, validation, paint dispatch)
New:
- `src/assets/decode_pixels.c3`; `src/assets/image_cache/{cache,keys,loader}.c3`
- `src/platform/files.c3` (seam), `src/platform/windows/file_read.c3`
- `src/ui/elements/{image_fit,img,svg_element}.c3`
- Tests: `tests/unit/{decode_pixels,image_cache,object_fit}.c3`, `tests/focused/{img_tree,svg_element}.c3`,
  `tests/platform/windows/file_read.c3`, `tests/renderer/img_fit_pixels.c3`

Changed:
- `src/assets/{decode,codec,image(density)}.c3`, `src/assets/svg/cache.c3` (BYTES/EXTERNAL keys)
- `src/platform/windows/wic.c3`, `src/ui/svg_paint.c3`
- `src/ui/elements/{image,tree}.c3`, `taffy_layout.c3:60-63`
- `src/ui/views/cache_key.c3` (new Element fields), `src/ui/dynamic/element.c3` (clone svg bytes)

Lead-only: `tests/unit/runner.c3`, `tests/support/main.c3`, `config/targets.json`, `docs/port-progress.json`.

## Steps (one session each)
1. [O] Decode seam, WIC thread safety, svg-bytes path, density. Security review.
   Check `decode_pixels.c3`: `byte_identical_vs_decode_{png,jpeg,qoi,gif,webp}`, `runs_on_dedicated_thread`,
   `rejects_before_alloc_{dims,frames,bytes}`, `cancel_stops_qoi`, `svg_bytes_density2_clamped_4096`;
   `wic_counters_balanced_two_threads`; existing `images`, `image_decode`, `qoi`, `animated_images` stay green.
2. [O] Bounded file read. Security review.
   Check `file_read.c3` rejects relative paths, `..`/`.` segments, `\\?\`, `\\.\`, UNC, ADS `:`, DOS device names,
   trailing dot/space, directories, non-disk files, over-cap size, file growing past cap, junction escaping root
   (final-path check on open handle); accepts in-root file.
3. [O] Cache + loader on CPU, no UI.
   Check `image_cache.c3`: `load_pending_then_ready`, `exact_key_no_hash_collision` (forced equal hash),
   `lru_evicts_oldest_not_this_frame`, `byte_cap_counts_frames`, `retain_all_capacity_fails_new`,
   `in_flight_cap_queues`, `deadline_marks_timed_out_and_drops_late_result`, `remove_cancels_job`,
   `close_with_pending_no_publish`, `invalidates_app_on_complete`, `stats_never_silent_overrun`.
4. [S] ObjectFit SCALE_DOWN/NONE + `fit_bounds`; `image.c3` uses it.
   Check `object_fit.c3`: pinned table per fit × {landscape, portrait, smaller, larger, equal} + nonfinite rejection;
   `img_fit_pixels` on DX12/Vulkan; CONTAIN/COVER/STRETCH captures byte-identical to master.
5. [O] Img element: cache stack, retain_all provider, loading delay, fallback, auto size/aspect, atlas overflow, animation.
   Check `img_tree.c3`: `nothing_before_200ms`, `loading_after_200ms`, `fallback_on_corrupt`, `auto_width_from_height`,
   `explicit_aspect_kept`, `atlas_overflow_shows_fallback_no_frame_error`, `stale_frame_index_clamped`,
   `reduce_motion_holds_frame0`.
6. [O] Svg element: path/data/external, transform, color rule, 4096 clamp.
   Check `svg_element.c3`: `data_cached_by_exact_bytes`, `external_pending_then_paints`,
   `transform_not_in_layout_or_hitbox`, `no_ink_no_paint`, `rotate_90_matches_pinned_matrix`; `svg_large_pixels` green.
7. [S] Hostile corpus, perf, docs, 4A workbench brief, human check Q12.
   Check `image_cache_hostile`: truncated, oversized-header, frame-bomb, 1 MiB-SVG fixtures generated in code; 64-image
   cached grid frame p95 within 2% of explicit `picture`; focused runtime for every new entry + frozen suites.

## Format bump, security
- No persisted format. In memory: `image::Resource` gains `density`; ImageFit appends ordinals 3-4; Element gains
  svg/img fields (field-wise cache key updated). No change to Quad, WGSL, codec ABI v1, `native/`.
- Security review end of steps 1, 2, 7. Mitigations, each tested: per-item encoded cap (32 MiB, ≤ 80 MiB) checked from
  file size before read; 4096² dims, 256 frames, 64 MiB pixels checked before allocation; SVG 1 MiB / 16384 nodes / no
  external refs (existing); cache entry + byte caps; in-flight cap ≤ 8 (app has 64 task slots); decode deadline; step 2
  path rules.
- Cancel is cooperative: QOI polls per row, codec per frame, WIC/SVG between stages. It cannot interrupt the native
  GIF/WebP decode inside `codec::open`, the SVG parse/raster calls or WIC `CopyPixels`; those run under the hard caps
  (4096² dims, 256 frames, 64 MiB pixels, 1 MiB SVG) before tighter Limits apply.
- Hung decoder cannot be killed: deadline only fails the entry. Dedicated thread keeps shared pool free; queue cap
  prevents pile-up.

## Risks
- Atlas: 64 images per frame, 7 big pages. Image grids hit cap → fallback + counter. Real fix 3C/4B (atlas re-upload,
  more pages).
- Bilinear without mips aliases on big downscales. Mips out of scope.
- `App.invalidate` re-renders every window + invalidates cached views per completion; bursts coalesced per pump.
- One decode thread serialises loads; pool of 2 Dedicated if measured too slow.

## Interactions
W4C swaps decoders behind `decode_<fmt>`. 2A supplies inherited svg ink. 2.5B groups need no change. 4A workbench
image panel. 4B profiles load bursts.

## Verification
- Every step: focused test `-Fast` then optimized; `check-portable`.
- Steps 4, 6: pixel suites DX12/Vulkan; missing adapter = explicit skip, never pass.
- Merge: frozen suites, `build-prototype --headless --hidden-verify`. Each new guard shown failing on old code.
- Human check Q12 (4A workbench image panel, 100/150/200%): slow file shows loading ~200 ms; corrupt shows fallback;
  five fits on landscape/portrait/tiny; GIF reduce-motion on/off; svg path/data/external with rotation; small LRU budget
  no flicker on visible images.

## Open calls (defaults taken)
- D1: LRU default; RETAIN_ALL for parity, hard-capped, fails new loads at cap.
- D2: exact key compare (pinned hash-only u64).
- D3: one Dedicated decode thread per App (alt: shared pool LOW priority).
- D4: completion → `App.invalidate()` (pinned notifies using views only); per-tree only if 4B measures cost.
- D5: None = top-left (pinned), not CSS centre; ScaleDown pinned math.
- D6: SVG in Img at 2× with `density`; fit uses logical size (pinned raw pixels → 2× too large under None/ScaleDown).
- D7: loading delay via keyed state + animation-frame wait, no timer task, no explicit id needed.
- D8: loading/fallback = builder callbacks `fn void?(Frame, Node slot, void* ctx)`, not Element values.
- D9: external paths absolute local only, no UNC by default; optional root allowlist (off by default).
- D10: no URI/HTTP source (no HTTP client); extensions list only real decoders.
- D11: no GPU drop_image; atlas per frame → dropping = releasing Owner.
- D12: svg path/data rasterize synchronously at paint (pinned parity, bounded); only external async.

## Implementation notes
- Step 1 (decode seam): `image::decode_pixels(bytes, Limits, Cancel*) -> Decoded` + `image::publish(Registry*,
  Decoded*)` in `src/assets/decode_pixels.c3`; `decode()` = both. `image::magic(bytes)` names the format; clipboard
  PNG/JPEG entries must match it. Test hook `image::cancel_at_poll` (tlocal, wic `fail_at` pattern) cancels at an
  exact checkpoint. Deviations:
  - QOI rewritten from the spec (std codec diverges: index updates); std differential oracle dropped.
  - `publish` moves decoded pixels into the Resource (no copy); on failure the caller keeps ownership.
  - SVG clamp snaps the long side exactly to the limit and computes short = short × limit / long once; pinned
    multiplies both by a float scale and can truncate to limit − 1 (square 2215² → 4096×4095).
  - `Resource.density` set by every constructor (`rgba`, `from_frames` = 1; SVG bytes = 2).
  - Native GIF/WebP (Rust ABI), SVG and WIC decode inside the native call before Limits/Cancel apply; only C3
    output allocations are bounded by Limits first.
  - WIC `CopyPixels` stays one call (no striping); backlog: measure 4096² JPEG in step 7, stripe 256 rows if > 100 ms.
- Step 2 (bounded file read): seam `platform::files` in `src/platform/services/files.c3` (file map said
  `src/platform/files.c3`; services dir is already in common + portable source lists, so `config/targets.json`
  untouched). `Reader{ReadFn}.read(path, root = "", image::Limits, image::Cancel*, Allocator) -> char[]` (caller
  frees). Rules run in common code before dispatch; `Reader{}` → UNSUPPORTED (POSIX until a backend lands); Windows
  `files::system()` in `src/platform/windows/file_read.c3`. Cap `encoded_cap(Limits)`: 0 → 32 MiB, else
  min(value, 80 MiB). Mitigation → test (`tests/unit/file_read.c3` portable, `tests/platform/windows/file_read.c3`
  native temp tree, removed after; junctions via `cmd /c mklink /J`, no admin):
  - drive-absolute only (relative, `C:x`, `\x`, UNC, `\\?\`, `\\.\`), `.`/`..`/empty segments, ADS `:`, DOS
    devices (CON/PRN/AUX/NUL/COM0-9/LPT0-9/superscripts/CONIN$/CONOUT$, any extension, `NUL .png`), trailing
    dot/space, `*?"<>|`, control bytes, invalid UTF-8, > 4096 bytes → REJECTED table, INVALID_PATH, native never
    called; root same rules + one trailing separator → INVALID_ROOT.
  - one open (GENERIC_READ, FILE_SHARE_READ, no BACKUP_SEMANTICS, no OPEN_REPARSE_POINT: it only affects the last
    component and would read the reparse point); all checks on that handle, bytes from that handle.
  - every CreateFileW (file + root) via `open_handle` adds SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION: a
    junction + object-manager symlink (`\RPC Control`) can redirect the open to a named pipe, which connects
    before GetFileType rejects it; the pipe server gets identification only → test opens own pipe server through
    `open_handle`, ImpersonateNamedPipeClient level == SecurityIdentification; `read_validated` on the pipe →
    NOT_FILE.
  - GetFileType != DISK → NOT_FILE (`NUL` via private `read_validated`, rules bypassed); directory → NOT_FILE.
  - root opened by handle (attributes only; the handle does not pin its name, containment never relies on it);
    final paths of both via GetFinalPathNameByHandleW; file must be `\\?\X:\` (no UNC final) and strictly below
    root at a separator boundary → junction escape, sibling `rootx`, junction root, in-root junction, drive-root
    root (`X:\`, trailing-separator branch), file path in other case and 8.3 short name (accepted) tests.
  - exact (case-sensitive) compare: both sides are normalized handle paths; case-insensitive admitted `a` under
    `A` in a case-sensitive dir (fsutil test, explicit SKIP if unavailable). Deviation from "case-insensitive".
  - link count must be 1 under a root (hard link reports the in-root name) → hard-link test. Rootless: allowed.
  - size from handle before allocation (TrackingAllocator: 0 allocations) → 32 MiB+1 default and tightened cap.
  - any growth/shrink during read fails (TOO_LARGE past cap, else CHANGED); production share mode blocks the
    writer (asserted, error 32); tlocal `share_write_for_test` + `after_chunk` hook prove the check. Two
    redundant detectors: 1-byte probe read past the expected size and final GetFileSizeEx compare.
  - Cancel polled before open, before every 1 MiB chunk and after; partial buffer freed (`defer catch`).
  - Mutations (focused native run): no-op `check_path`, drop root compare, drop link check, drop boundary, drop
    GetFileType, drop size cap, drop both growth detectors (`if (extra || final_size != size)` → `if (false)`;
    dropping only one is still caught by the other), drop in-loop poll, case-insensitive compare, drop SQOS flags
    → each fails a check.
  - Residual: long paths > MAX_PATH fail (no `\\?\` prefixing); volumes without a drive letter fail closed;
    mapped network drives rejected (UNC final); a file whose sole link is inside root stays readable while held
    open by us even if moved (read is of the opened file); a planted junction + object-manager symlink aimed at
    `\??\UNC\host\share` makes CreateFileW contact the host and send outbound authentication (NTLM) before the
    UNC final-path rejection; CreateFile flags cannot stop that (needs host policy, e.g. outbound NTLM
    restriction, or a root the attacker cannot write to); a path outside root is opened (never read) before the
    containment check.
- Step 3 (cache + loader, CPU): `src/assets/image_cache/{keys,loader,cache}.c3`, module `image_cache`.
  `Cache.init(app, &images, source = {}, CacheLimits = {}, Policy = LRU, files::Reader reader = {}, root = "")`;
  `load/peek/remove/clear/len/is_empty/stats/pump/end_frame/close`, `Handle.get()`. Deviations / calls:
  - Completion: per-cache foreground collector future (`gpui::future`) woken by each job task
    (`Task.register_waker`); its poll harvests, publishes, applies deadline, dispatches queue, one
    `App.invalidate()` per poll. Completes when idle, respawned on next dispatch. `pump()` = same, explicit.
  - Decode thread: tlocal per-App table holds the one `Dedicated` lease, shared by caches; last cache close
    releases it (joins thread; stuck native decode blocks close).
  - Job input/cache share `JobShared` (atomic refcount: cancel token, encoded bytes, path/root copies); worker
    takes input, reads (PATH, `files::Reader`), decodes, disposes late result on worker if cancel requested.
  - Bytes charge = decoded bytes of every frame + BYTES key copy + encoded bytes until harvest (PATH: 0 until
    read). Orphaned job's encoded bytes leave the charge at drop (bounded by in-flight x encoded cap).
  - LRU entry overrun bounded: table = 2 x entries cap; past it load -> FAILED(CAPACITY) uncached, `rejected`.
    Completion re-checks bytes only (entry overruns counted once at admission).
  - Deadline from admission (queue wait included); checked in `load`, `pump`, collector polls. No timer: a hung
    job with no frame and no other completion stays LOADING until next load/pump (step 5 frames drive it).
  - Timed-out / removed jobs keep their in-flight slot until they really end (hung decoder cannot pile up jobs).
  - Per-App job cap (review fix): decoder table entry holds an atomic App job count (`APP_IN_FLIGHT` = 8), shared by
    every cache on the App through `JobShared`; dropped when the shared state is freed. Dispatch leaves loads queued
    while the App is at cap; when a harvest (or close) frees App jobs, `kick_waiting` starts other caches' queued
    loads. Worker drops its job reference before `complete_adopt`, so the count falls on the main thread. A job of
    a closed cache that ends later drops the count on the worker; waiting caches then start on their next
    load/pump/collector poll. Counter leaks (4 bytes) instead of freeing if non-zero after the lease joins.
  - Collector poll during a busy cache op sets `collect_pending`; the op's `end_busy` pumps. `load` harvests when
    its slots are full. Overruns counted only once the admission takes a slot.
  - Collectors are App tasks too: one per cache with work (plus <= 8 App jobs); many caches on one App still share
    the App's 64 task slots. Not capped here: when no slot is free the collector or job fails to start and the load
    fails (FAILED, counted), never silently.
  - Perf (step 7): linear key scan, `queued_count`/`oldest_queued` scans and `kick_waiting` table walk per pump;
    measure there before indexing.
  - Eviction/remove/clear never invalidate (evicted = unused this frame); timeouts/completions do.
  - Invalid inputs rejected before copy, uncached, counted: BYTES > encoded cap, PATH failing `files::check_path`,
    EMBEDDED name > 256 bytes. OWNER passes through uncached.
  - `peek` = no LRU touch; NOT_CACHED when absent. `set_clock` test hook; tlocal `force_hash` test hook.
  - `Cache` must be closed before its memory is freed; Handle cannot detect free-without-close.
  - `CustomLoad` not built: injectable `files::Reader` covers tests; add with Img (step 5) if needed.
  - Production PATH reader: portable module cannot name `files::system()`; app wiring (step 5) passes it.
  - Mutations (focused, each fails a check): exact byte compare dropped -> `exact_key_no_hash_collision`;
    this-frame protection dropped -> `lru_evicts_oldest_not_this_frame`; invalidate dropped ->
    `invalidates_app_on_complete`; first frame only charged -> `byte_cap_counts_frames`.
  - Review-fix mutations (focused, each fails): App cap gate dropped -> `app_in_flight_cap_shared`; `kick_waiting`
    dropped -> settle stall check; queue picked by slot -> `in_flight_cap_queues` order log; overrun counted
    before slot -> `stats_never_silent_overrun`; no decoder sharing -> `two_caches_share_decoder`; decoder
    release dropped -> App.close OWNERS_REMAIN; embedded encoded cap dropped -> `embedded_source_loads`.
