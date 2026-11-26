# Windows core API audit - selected contracts

Reference: [GPUI at `f0d896f2c18a543335eb155f729d36b624695591`](https://github.com/zed-industries/zed/tree/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src), inspected 2026-11-10. The [machine-readable ledger](api-audit.json) records exact Git blob identities, root reexports and the selected contracts below. This is the first audit slice, not an exhaustive enumeration of every transitive public API. No completion percentage is derived from it. The [full-port inventory](port-inventory.md) remains the broader behavior checklist.

## Scope and reporting

The root file has 41 top-level `pub use` statements, several exporting whole modules or other crates. This is a lexical statement count, not a symbol/feature count. The ledger records their conditions, including profiler, test-support, seeds, queue and non-wasm exports. Public modules, public extern crates and macro-generated APIs also contribute to the real facade. Wildcard targets outside the selected Element/View/Window/layout contracts are explicitly not fully enumerated. Existing entity/input/list work is not silently counted as whole-module coverage.

`Partial` below means an existing C3 behavior maps to part of the contract; it does not promise Rust syntax or signature compatibility. `Experiment only` means an isolated proof has run while the production path is unchanged. `Missing` means no matching public implementation. `Not audited` makes no completeness claim. The 57 rows group related contracts and cannot be used as an API denominator.

## Selected contracts

| ID | Upstream contract | State | Existing mapping and remaining behavior |
|---|---|---|---|
| CTX01 | `AppContext`: `new`, `reserve_entity`, `insert_entity` | partial | [src/core/entity.c3](../src/core/entity.c3); Explicit typed Store construction/reservation exists; common AppContext facade and arbitrary window-aware construction remain. |
| CTX02 | `AppContext`: `update_entity`, `as_mut`, `read_entity` | partial | [src/core/entity.c3](../src/core/entity.c3); Checked read/update scopes and explicit owned resource operations; no escaping Rust-style mutable borrow. |
| CTX03 | `AppContext`: `update_window`, `with_window`, `read_window` | partial | [src/ui/window/typed.c3](../src/ui/window/typed.c3); T93/T94 add retained typed root read/update scopes and native Host ownership/routing. Complete common AppContext facade, live multi-window/DPI and per-view cache invalidation remain. |
| CTX04 | `AppContext`: `background_spawn` | partial | [src/core/background_values.c3](../src/core/background_values.c3); CPU callbacks and explicit resumable futures exist; arbitrary Rust Future/Send facade intentionally differs. |
| CTX05 | `AppContext`: `read_global` | partial | [src/core/global_values.c3](../src/core/global_values.c3); Typed app global read/update scopes exist; full shared context facade remains. |
| CTX06 | `VisualContext`: `window_handle`, `update_window_entity`, `new_window_entity`, `replace_root_view`, `focus` | partial | [src/ui/window/registry.c3](../src/ui/window/registry.c3); T93/T94 add checked typed root contexts, replacement and retained native window identities. Window-aware new-entity construction and the full VisualContext/focus facade remain. |
| CTX07 | `BorrowAppContext`: `set_global`, `update_global`, `update_default_global` | partial | [src/core/global_values.c3](../src/core/global_values.c3); Typed set/ensure/update available; no blanket context abstraction. |
| CTX08 | `Reservation`: `entity_id` | partial | [src/core/entity.c3](../src/core/entity.c3); Checked Reservation.id plus explicit construction/cancel/transfer; assignment does not retain. |
| CTX09 | `EventEmitter`: `typed event relationship` | partial | [src/core/event_values.c3](../src/core/event_values.c3); Typed value/resource event registration and delivery exist; no full context/window-bound emitter facade. |
| CTX10 | `GpuSpecs`: `is_software_emulated`, `device_name`, `driver_name`, `driver_info` | not audited | Renderer implementation details are not evidence of the complete public reporting value. |
| EL01 | `Element`: `id`, `source_location` | partial | [src/ui/elements/tree.c3](../src/ui/elements/tree.c3); Keyed paths/generation checked IDs exist; source-location inspector and arbitrary user element identity remain. |
| EL02 | `Element`: `RequestLayoutState`, `PrepaintState`, `request_layout`, `prepaint`, `paint` | partial | [src/ui/custom/lifecycle.c3](../src/ui/custom/lifecycle.c3); T89/T92 add typed custom phase states, scoped request-time child builders, native subtree/own-intrinsic layout and final child bounds with reverse fault/commit cleanup. Full Window context, manual root lifecycle and accessibility remain. |
| EL03 | `Element`: `a11y_role`, `write_a11y_info`, `a11y_synthetic_children` | missing | No accessibility roles/properties/synthetic subtree or native adapter. |
| EL04 | `Element/IntoElement`: `into_any`, `into_element`, `into_any_element` | partial | [src/ui/dynamic/element.c3](../src/ui/dynamic/element.c3); T92 adds owned prepared AnyElement adapters for built-ins/custom/components/typed and erased views, copied descriptions/resource snapshots and one-shot attachment. Independent manual phase/root operations and complete IntoElement facade remain. |
| EL05 | `Render/RenderOnce`: `render` | partial | [src/ui/component/render.c3](../src/ui/component/render.c3); T90 adds consumed typed components and exclusive-context entity-backed view render callbacks building scoped subtrees. Eager uncached construction; complete ViewElement/window/reactive dependency behavior remains. |
| EL06 | `ParentElement`: `extend`, `child`, `children` | partial | [src/ui/elements/composition.c3](../src/ui/elements/composition.c3); Frame.add and checked ComposeContext builders compose built-ins, custom child graphs, components and views. T92 owned heterogeneous AnyElement collections attach through this path. Full ParentElement facade remains. |
| EL07 | `AnyElement`: `downcast_mut`, `request_layout`, `prepaint`, `paint`, `layout_as_root`, `prepaint_at`, `prepaint_as_root` | partial | [src/ui/dynamic/typed.c3](../src/ui/dynamic/typed.c3); T92 adds exact-type checked mutation scopes with explicit owned clone/adopt/take and prepared one-shot frame attachment. Independent request_layout/prepaint/paint, layout_as_root and offset/focus result APIs remain missing. |
| VIEW01 | `AnyView/AnyWeakView`: `cached`, `downgrade`, `downcast`, `entity_type`, `entity_id`, `upgrade` | partial | [src/ui/view/any.c3](../src/ui/view/any.c3); T91 adds AnyView/AnyWeakView metadata, heterogeneous mounts, checked typed/entity downcasts and explicit strong/weak control ownership. Weak upgrades follow underlying entity lifetime even after erased strong retirement. Cached ViewElement/reactive Window dependencies remain. |
| VIEW02 | `View/ViewElement/EmptyView`: `entity_id`, `render`, `new`, `cached`, `request_layout`, `prepaint`, `paint` | partial | [src/ui/view/view.c3](../src/ui/view/view.c3); T90 typed View owns checked entity/render callback and mounts through exclusive model Context into a scoped subtree; stateless consumed component path also exists. Full ViewElement phases, cached dependencies/invalidation, EmptyView and Window contexts remain. |
| LAY01 | `TaffyLayoutEngine`: `new`, `clear` | partial | [src/ui/layout/ownership.c3](../src/ui/layout/ownership.c3); T86 checked leases/epochs now back a Tree-owned default frame engine (T88), with reverse init/close cleanup. Native trees remain call-owned; incremental native cache/dirtying and full context facade remain. |
| LAY02 | `TaffyLayoutEngine`: `request_layout` | partial | [src/ui/layout/style.c3](../src/ui/layout/style.c3); T87 maps pinned layout fields; T88 uses copied Element descriptions for default text/image/mixed-container and list viewport/row layout. Full custom-element/style facade and broad qualification remain. |
| LAY03 | `TaffyLayoutEngine`: `request_measured_layout` | partial | [src/ui/layout/device.c3](../src/ui/layout/device.c3); T88 routes preflight text/image sizes and scoped list viewport measurement into the default engine, including max-content row samples. Rich text/window services and live DPI qualification remain. |
| LAY04 | `TaffyLayoutEngine`: `stretch_auto_size_to_fill` | partial | [src/ui/layout/ownership.c3](../src/ui/layout/ownership.c3); Standalone root auto fill preserves explicit dimensions. T88 frame roots and virtual rows use owner allocations; frame bridge currently uses 1x options. Real window DPI notifications remain. |
| LAY05 | `TaffyLayoutEngine`: `compute_layout` | partial | [src/ui/layout/compute.c3](../src/ui/layout/compute.c3); T88/T92 use checked Taffy for default frames, custom child/intrinsic graphs and commit-only scene/input/list publication. Incremental native dirtying/cache, Window/App text services and live DPI remain. |
| LAY06 | `TaffyLayoutEngine`: `layout_bounds` | partial | [src/ui/layout/compute.c3](../src/ui/layout/compute.c3); T87 publishes snapped absolute logical bounds and corresponding relative bounds, accumulating raw device-space parent origins before edge snapping. Explicit raw comparison mode exists; live DPI/GPU/performance qualification remains. |
| LAY07 | `AvailableSpace/LayoutId`: `Definite`, `MinContent`, `MaxContent`, `min_size`, `opaque layout identity` | partial | [src/ui/layout/measurement.c3](../src/ui/layout/measurement.c3); Checked LayoutIds and signed definite/min/max-content constraints now feed frame measurement and virtual samples. Broader context/graph-edit facade remains; no native ABI escapes. |
| BUILTINS | `element reexports`: `anchored`, `animation`, `canvas`, `container_query`, `deferred`, `div`, `image_cache`, `img`, `list`, `surface`, `svg`, `text`, `uniform_list` | not audited | Reexports recorded; prior scoped list/div/image evidence is in port inventory, not full module parity. |
| LAY08 | `Style layout fields`: `display`, `overflow`, `scrollbar_width`, `position`, `inset`, `size`, `min_size`, `max_size`, `aspect_ratio`, `margin`, `padding`, `border_widths`, `align_items`, `align_self`, `align_content`, `justify_content`, `gap`, `flex_direction`, `flex_wrap`, `flex_basis`, `flex_grow`, `flex_shrink`, `grid_cols`, `grid_rows`, `grid_location` | partial | [src/ui/layout/style.c3](../src/ui/layout/style.c3); Pinned layout fields map into the private kernel; T88 Element translation is the default frame route. Rich standalone Style/grid is not a full frame styling/refinement/paint/inheritance facade. |
| LAY09 | `Device-pixel helpers`: `round_half_toward_zero`, `round_to_device_pixel`, `round_stroke_to_device_pixel`, `ceil_to_device_pixel` | partial | [src/ui/layout/device.c3](../src/ui/layout/device.c3); T87 executes authored/stroke/measurement and final absolute-edge rules at 1x, 1.25x and 1.5x, including nested unrounded origins. Actual display/DPI/rendering and broader numeric/performance qualification remain. |
| LAY10 | `GridLocation/GridPlacement`: `row`, `column`, `Line`, `Span`, `Auto` | partial | [src/ui/layout/style.c3](../src/ui/layout/style.c3); T87 supports explicit/negative lines, spans and auto placement as copied C3 values with capacity limits. Full geometry API and broader grid qualification remain. |
| WIN01 | `WindowHandle/AnyWindowHandle`: `window_id`, `downcast`, `update`, `read`, `read_with`, `entity` | partial | [src/ui/window/typed.c3](../src/ui/window/typed.c3); T93/T94 supply copied nonowning identities, current-root type validation, typed scopes and a desktop Host bridge. Complete AppContext/window service breadth and live native qualification remain. |
| WIN02 | `Window`: `window_handle`, `refresh`, `remove_window` | partial | [src/ui/window/desktop_host.c3](../src/ui/window/desktop_host.c3); T93 retains root views/CPU trees; T94 Host attaches private per-window renderers, routes input/close fairly and retries presentation. Fake transport and full-adapter fake queue execute; real Windows/example compile. Live multi-window/GPU/DPI and complete Window services remain. |
| WIN03 | `WindowInvalidator/window dependencies`: `invalidate_view`, `is_dirty`, `set_dirty` | partial | [src/ui/window/context.c3](../src/ui/window/context.c3); T93 captures full entity and present/absent global reads, commits whole-window dependencies with scene and selectively invalidates matching windows including mid-render changes. Per-view dirty ranges/cached paint, native wakers and full invalidator breadth remain. |
| PATH01 | `PathBuilder`: fill/stroke, move/line/curves, polygons, transforms, arcs/dashes, build | partial | [src/ui/path/builder.c3](../src/ui/path/builder.c3); T95 adds pinned Lyon fill/stroke, caps/joins, quadratic/cubic/polygon paths and transform-before-tessellation, explicit immutable C3 mesh ownership and clipped scene/custom painting. SVG arcs, dashes, full canvas/gradients and smooth path edges remain; actual headless shader/pipeline validates, live visual/performance qualification remains. |

## Layout decision

The pinned GPUI root manifest selects **Taffy =0.15.0** without default features; its GPUI crate enables std, taffy_tree, flexbox, grid, block_layout, float_layout and content_size. The pinned lock checksum is `3c8480887e8803986d96a7173729565520d4bbb721ad6b7ad6941a22897207aa`. The downloaded package matches it. The shared production/proof kernel uses that version and those features, with slotmap 1.0.7, smallvec 1.16.1 and version_check 0.9.5 matching the compiled upstream supporting packages. The native/layout lock also resolves disabled optional Serde packages; those versions are not claimed to match the upstream resolution.

T86 promotes the private kernel into `native/layout` and selects its ABI adapter only in the Windows target. The production `ui::layout` engine now owns checked C3 leases and owner/epoch scoped node identities, admits copied forests/styles, fills root auto dimensions and computes flex/grid/intrinsic/measured geometry. Independent native rectangles and ownership/fault rollback pass headlessly. The original experimental C3 frontends stay excluded from production selection.

T87 adds the pinned layout fields and device-space rounding rules. T88 now selects
that checked engine for default element frames, including preflight text/image
measurement, mixed-content containers, list viewports, materialized row/decorative
subtrees and natural-width samples. Native rectangles enter the existing staged
prepaint/paint/commit path; failed frames preserve committed scene/input/list
state. A Tree owns and explicitly releases its engine/registry. The custom solver
and fake portable layout provider are removed; portable checks link CPU Taffy
while retaining fake window/text services. See [T88 evidence](validation-history.md#validation-t88)
and [layout styles](layout-style.md).

The frame bridge currently uses 1x logical coordinates and its existing Element
fields. Standalone rich Style/grid/fractional-scale engine evidence does not
supply a complete frame styling/refinement API or actual monitor/GPU evidence.
Incremental native cache/dirtying, retained per-view ranges, rich text/window
services, packaging/performance and other-platform execution remain open.

## Next breadth priorities

T89 adds the first typed custom leaf phase contract with explicit owned state and checked cleanup. T90 adds consumed components and typed entity-backed view rendering with scoped subtree and identity boundaries. T91 adds checked AnyView/AnyWeakView erasure/downcasts with entity-aware weak lifetime. T92 adds prepared AnyElement collections, checked payload mutation scopes and custom request-time child graphs. T93 connects retained CPU window identities to committed entity/global dependencies and selective redraw. T94 connects desktop renderer ownership and per-window native routing with fake-transport execution and a compiled two-window example. Next expand Window/AppContext services, DPI and manual AnyElement phase/root APIs; live native/GPU review remains pending. Retained per-view cache ranges remain open. Then address rich text and path drawing, multiple-window lifecycle, desktop services and accessibility. T95 adds solid path geometry/painting with pinned Lyon and actual headless shader validation. Product-driven typography/assets and ordered backdrop materials follow. Kit is excluded except justified reuse; macOS/Linux remain in the full GPUI core objective. Further root exports and nested public modules need additional audit slices as those areas are built.

## Evidence and limits

See [T84 validation](validation-history.md#validation-t84), [T85 validation](validation-history.md#validation-t85), [T86 validation](validation-history.md#validation-t86), [T87 validation](validation-history.md#validation-t87) [T88 validation](validation-history.md#validation-t88), [T89 validation](validation-history.md#validation-t89), [T90 validation](validation-history.md#validation-t90), [T91 validation](validation-history.md#validation-t91), [T92 validation](validation-history.md#validation-t92), [T93 validation](validation-history.md#validation-t93), [T94 validation](validation-history.md#validation-t94), [T95 validation](validation-history.md#validation-t95) and [bridge instructions](../experiments/taffy-bridge/README.md). Default frame integration is executed at 1x. These checks do not establish general CSS/GPUI layout parity, native macOS/Linux support, real IME/accessibility behavior or broad performance qualification. The public C3 ownership model remains explicit clone/take/release and checked weak upgrades; no implicit retain, compiler-enforced moves, Arc semantics or memory-safety claim follows from this dependency.

## Selected text contracts (T96–T98)

Exact sources are in the machine-readable ledger. This extends the selected audit;
the transitive text facade remains incomplete and the audited percentage is unset.

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| TEXT01 | `Font/FontWeight/FontStyle` | partial | [src/text/font.c3](../src/text/font.c3); T96/T97 copied family/weight/slant/stretch and checked borrowed bundled source exist; float weights, FontFeatures/FontFallbacks, virtual system aliases and full facade remain. |
| TEXT02 | `FontMetrics/TextSystem metric helpers` | partial | [src/text/metrics.c3](../src/text/metrics.c3); T98 copied design values, checked at_size scaling and signed baseline/underline formulas execute with real DirectWrite. Retained TextSystem/FontId cache and other OS backends remain. |
| TEXT03 | `TextSystem character measurements` | partial | [src/text/metrics.c3](../src/text/metrics.c3); T98 primary character_metrics returns ideal advance, baseline bounds and explicit missing-glyph diagnostics; shaped Atlas.measure is separate. Convenience em/ch wrappers, stable glyph facade and broader fallback/shaping services remain. |
| TEXT04 | `TextSystem font providers` | partial | [src/text/font_file.c3](../src/text/font_file.c3); T97 immutable copied single-file collections, family enumeration and source-specific selection execute. Global sorted system enumeration, combined font sets, registration-generation invalidation, prewarm and full resolution/fallback remain. |

See [T96](validation-history.md#validation-t96), [T97](validation-history.md#validation-t97), [T98](validation-history.md#validation-t98)
and [font API](fonts.md) for evidence and lifetime conventions.

## Selected background contract (T99)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| COLOR01 | `Background/LinearColorStop/ColorSpace` | partial | [src/ui/gradient.c3](../src/ui/gradient.c3); T99 copied two-stop sRGB/Oklab values and clipped rounded scene/Element/custom gradients execute with selected angle/aspect geometry; solid overrides and shader admission checked. Full Background/opacity/refinement/pattern APIs, gradient paths and live/readback/performance qualification remain. |

See [gradient API](gradients.md) and [T99 evidence](validation-history.md#validation-t99).

## Selected shadow contract (T100)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| SHADOW01 | `BoxShadow/Window shadow painting` | partial | [src/ui/shadow.c3](../src/ui/shadow.c3); T100 copied box shadow values, bounded frame list capture, uniform-rounded outer/inset masks and offset/spread/order/ancestor clipping execute; normalized Gaussian avoids tiny-sigma density overflow. Full per-corner shadow/window facade, DPI, GPU readback/live/performance qualification remain. |

See [shadow API](shadows.md) and [T100 evidence](validation-history.md#validation-t100).

## Selected corner/border contracts (T101)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| CORNERS01 | `Corners clamp and per-corner painting` | partial | [src/ui/corners.c3](../src/ui/corners.c3); T101 copied pixel corners, pinned independent clamp and masks across solids/gradients/images/shadows/focus execute. Full generic geometry/unit facade, rounded subtree clipping and live/readback/DPI qualification remain. |
| BORDER01 | `Solid asymmetric quad border` | partial | [src/ui/corners.c3](../src/ui/corners.c3); T101 physical edge widths, zero-edge suppression and approximate inner ellipse map to copied Scene/Element/custom APIs and checked eight-attribute shader. T102 adds dashed style; full combined quad/refinement/layout services and pixel/performance qualification remain. |

See [corner/mask API](corners.md) and [T101 evidence](validation-history.md#validation-t101).

## Selected dash contract (T102)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| BORDER02 | `BorderStyle and dashed quad phase` | partial | [src/ui/border_dash.c3](../src/ui/border_dash.c3); T102 copied style, straight fitted endpoint dashes and rounded cumulative side/arc phase with unequal widths execute. Explicit zero-side/corner guards and shared float range preflight are documented. Full Style/layout/combined-quad facade and GPU readback/live/performance qualification remain. |

See [dash API](dashed-borders.md) and [T102 evidence](validation-history.md#validation-t102).

## Focused GPU evidence (T103)

T103 exercises the existing selected drawing contracts through actual offscreen
GPU rendering and readback: solids/blending, corner masks, gradients, strokes,
asymmetric solid/dashed borders, outer/inset shadows, RGBA images, DirectWrite
glyph masks and Lyon hole/shared-edge geometry. Checked and unchecked builds
pass 42 frames on one Windows Vulkan adapter. The fixed checklist stays 48/100
overall and 48/90 Windows/shared; this adds evidence to existing capabilities.
Historical readback gaps above now have this fixture evidence; broader platform,
live/DPI, performance and contract breadth remain open. See
[T103 evidence](validation-history.md#validation-t103) for precision bounds and limitations.

## Selected vector asset contract (T104)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| SVG01 | ParsedSvg, ExactSize, color/alpha raster | partial | [C3 assets](../src/assets/svg/document.c3) and private pinned resvg/usvg backend; explicit parsed lifetimes, independent image ownership, static vector shapes/gradients/clipping/holes/references and custom image painting execute on CPU and in GPU fixtures. Named providers/caches, full SVG Element transforms/text/filters/raster content, automatic DPI/supersampling and broader qualification remain. |

See [SVG API](svg-assets.md) and [T104 evidence](validation-history.md#validation-t104).

## Selected asset-source contract (T105)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| ASSETSOURCE01 | AssetSource.load/list/default empty | partial | [Named sources](../src/assets/source/source.c3); synchronous main-thread typed providers, copied embedded binary snapshots, Blob/Source leases and scoped atomic output execute. Send/Sync, general asynchronous Asset/CachedLoad and App/URI/file services remain. |

See [asset-source API](asset-sources.md) and [T105 evidence](validation-history.md#validation-t105).

T106 connects these selected source/SVG contracts through a bounded parsed/raster
cache with exact size/mode keys, independent output image leases, paired LRU and
explicit invalidation. Checked/unchecked CPU and actual GPU fixtures execute.
The fixed SVG/icon/provider capability earns its checklist point (49/100 overall,
49/90 Windows/shared); these grouped contracts remain partial for their broader
threading/async/SVG/App surfaces. See [cache API](svg-cache.md) and
[T106 evidence](validation-history.md#validation-t106).

## Selected font-feature contract (T107)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| FONTFEATURE01 | FontFeatures tag/value list, calt helper and native application | partial | [Copied C3 features](../src/text/features.c3); ordered bounded pairs/first lookup, pinned calt-only helper/default policy, font/atlas/Frame identity and actual original-font DirectWrite GSUB/raster/geometry/fault checks execute. Full retained/inherited rich facade, serde/schema facade, axes/fallbacks and broad platform/visual/performance qualification remain. |

See [font features](font-features.md) and [T107 evidence](validation-history.md#validation-t107).

## Selected font-run layout contract (T108)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| FONTRUN01 | UTF8 FontRun conversion and mixed-font line layout | partial | [Copied C3 runs](../src/text/runs.c3); shared native layout applies per-range font collections/faces/features, with atlas/geometry identity and copied static Frame/erased admission. Per-run paint/decorations, rich editors, wrapping/truncation, force-width/retained line facade and broader qualification remain. |

See [font-run API](font-runs.md) and [T108 evidence](validation-history.md#validation-t108).

## Selected styled-text contract (T109)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| TEXTSTYLE01 | TextRun/ShapedLine foreground, background and solid decoration paint | partial | [Copied styled text](../src/text/styled_atlas.c3); native effect masks/line metrics, atomic layers, Scene/Frame/erased snapshots and actual CPU/GPU output execute. Full retained/wrapped/force-width/handler facade, automatic ink discovery, inherited TextStyle, richer editing and broad qualification remain. |

See [styled-text API](styled-text.md) and [T109 evidence](validation-history.md#validation-t109).
TEXT-04 earns its fixed bounded capability point; audited API coverage remains unset.

## Selected line-box contract (T110)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| LINEBOX01 | ShapedLine line-height baseline and decoration placement | partial | [Copied line options](../src/text/line_options.c3); explicit pixel height/centered natural baseline, overhang and shared mono/rich/editor geometry execute with actual CPU/GPU output. Full TextStyle defaults/units/inheritance/refinement, wrapping, DPI and broad qualification remain. Tracking is an original product extension. |

See [line options](line-options.md) and [T110 evidence](validation-history.md#validation-t110).

## Selected underline contract (T111)

| ID | Contract | State | Mapping and gaps |
|---|---|---|---|
| UNDERLINE01 | UnderlineStyle.wavy and Window underline/exclusion drawing | partial | [Copied geometry and paint](../src/ui/underline.c3); source 1x snapping/analytic wave, sorted/merged exclusions with original phase, mixed-font rich continuity and scoped custom paint execute with actual CPU/GPU output. Full Window/opacity/DPI/handler facade, automatic ink discovery and broad qualification remain. |

See [underline API](underlines.md) and [T111 evidence](validation-history.md#validation-t111).
Accumulated line-height/decoration controls earn TEXT-06; audited API coverage stays unset.

## T112 wrap-planning foundation

| Selected contract | Status | Implementation and gap |
|---|---|---|
| ICU break_indices and LineLayout wrap boundaries | partial | [Copied shared planner](../src/text/wrap_plan.c3), exact ICU configuration and actual DirectWrite clusters execute. Responsive painting, hard-line paragraphs, wrapped geometry, complete per-glyph representation and truncation remain. |

See [wrap planning](wrap-planning.md) and [T112 evidence](validation-history.md#validation-t112).
TEXT-05 remains unearned and audited API coverage remains unset.

T113 adds original-shape mono/font-run raster and measurement to the partial
WRAPPLAN01 contract, using original glyph IDs/advances/offsets and actual moved-row
ink bounds. [Wrapped text](wrapped-text.md) documents atomic atlas publication and
limits; [T113 evidence](validation-history.md#validation-t113) records CPU and focused GPU execution.
Responsive/rich paragraph paint, wrapped editor geometry and truncation remain.

## T114 responsive label integration

| Contract | Status | Mapping and gaps |
|---|---|---|
| WRAPLABEL01: TextLayout measured wrapping | partial | [Taffy Frame bridge](../src/ui/elements/taffy_layout.c3) uses known/available width, measurement-only probes and final raster. Rich paragraphs, row alignment, truncation, wrapped editing and full retained/inherited TextStyle remain. |

See [responsive text](responsive-text.md) and [T114 evidence](validation-history.md#validation-t114).
TEXT-05 remains unearned; audited API coverage stays unset.

T115 extends WRAPPLAN01/WRAPLABEL01 with aligned rich static rows: original
effect/cluster masks, row-aware backgrounds/solid/wavy/strike, leading-glyph style
selection and atomic cache publication. START/CENTER/END use actual content width.
See [rich wrapping](rich-wrapping.md) and [T115 evidence](validation-history.md#validation-t115).
Hard paragraphs/truncation/wrapped editing/full facades and broad qualification
remain; the grouped contract count and audited coverage status are unchanged.

## T116 LF paragraphs

| Contract | Status | Mapping and gaps |
|---|---|---|
| PARAGRAPH01: TextSystem.shape_text LF/style consumption | partial | [Paragraph atlas](../src/text/paragraph/atlas.c3) stages original per-line shapes, copied source rows, blank/trailing lines, global styles and fractional phase. CR/tab/other controls, truncation, wrapped editing/full inherited TextStyle and broad qualification remain. |

See [paragraphs](paragraphs.md) and [T116 evidence](validation-history.md#validation-t116).
TEXT-05 remains unearned until its truncation category is implemented; audited
API coverage stays unset.

## T117 single-line truncation

| Contract | Status | Mapping and gaps |
|---|---|---|
| TRUNCATE01: LineWrapper truncation and TextLayout shaped-fit guard | partial | [Scoped text API](../src/text/truncation/atlas.c3) implements copied Start/End/Middle/custom-affix output and source font/style remapping with checked native/pure evidence. Multiline/clamp/responsive Element integration and full TextStyle/Window facades remain. |

See [truncation API](truncation.md) and [T117 evidence](validation-history.md#validation-t117).
TEXT-05 remains unearned; these 54 grouped contracts are not an API denominator.

T118 extends TRUNCATE01 with copied wrapped/LF output and ICU last-line/newline/
indent rules plus the source direction fallbacks. Native mixed/rich output
prepares through existing paragraph paint; earlier atlas data and native lifetime
checks pass. Visible clamps/responsive options remain. See [T118](validation-history.md#validation-t118).
The grouped contract count remains 54; API coverage remains unset.

## T119 responsive overflow and line limits

TRUNCATE01/WRAPLABEL01/PARAGRAPH01 now include copied static overflow/clamp
controls, original-source known/available probes without raster, actual-width
final styled preparation and explicit global hard-plus-soft row policy. Native
resize/erased/blank-tail/zero/empty/failure/hidden-source/normal-stack and focused
GPU comparisons execute. Full inherited TextStyle/Window, editing/control breadth
and broad qualification remain. See [API](responsive-overflow.md) and
[T119 evidence](validation-history.md#validation-t119). The 54 groups remain a partial audit;
coverage percentage stays unset.

The stated bounded static category now earns TEXT-05 in the fixed planning ledger:
52/100 overall and 52/90 Windows (58% rounded). This does not turn these partial
contracts into full API coverage or satisfy broad qualification.

## T120 selected native COLR

COLORTEXT01 adds the selected Windows COLR translation contract, original
component/palette fixtures, checked ordered grayscale planes and static mixed/
rich responsive text. Native cleanup/failure/normal-stack and explicit offscreen
comparisons accompany the C3 linear-compositing policy. The upstream encoded
bitmap alpha/gamma path and full raster controls remain distinct gaps. See
[color text](color-glyphs.md) and [T120 evidence](validation-history.md#validation-t120). The 55
grouped contracts remain a partial ledger, with coverage percentage unset.
TEXT-07 remains unearned; estimates remain 52% overall / 58% Windows.

## T121 explicit font fallback

FALLBACK01 adds ordered named/bundled policies with explicit policy/file owners,
weak Font/cache identity and selected first-format coverage mappings/system tail.
The compatible shared native loader/text context resolves in-memory fallback;
actual sparse masks, failure/pin/Frame/hidden-cache/deep/editor/color checks execute.
Full metrics/cache services, primary-resolution stacks, aliases and broad
qualification remain. See [API](font-fallbacks.md) and [T121](validation-history.md#validation-t121).
These 56 grouped contracts remain partial, API coverage unset, and TEXT-08
unearned; estimates remain 52% overall / 58% Windows.

## T122 retained metrics and typed glyph queries

TEXTSYSTEM01 and TEXT02/TEXT03 now include explicit retained face/file/policy
lifetime, checked service/font/glyph epochs, bounded immutable query caches and
complete selected fractional/em/ch/baseline helpers. Native feature/fallback
shaping stays distinct from primary glyph metrics. Original font tables and
native/fake cache/failure/clear/selector/Frame checks execute. Full line/provider/
primary-resolution/Window services and broad qualification remain. See
[API](text-system.md) and [T122](validation-history.md#validation-t122). The 57 grouped contracts
remain partial; API coverage stays unset and TEXT-08 remains unearned.

## T123 ordered primary resolution

TEXTSYSTEM01 now includes full-selector primary fallback order, distinct direct/
missing/resolved cache entries, confirmed-absence native classification and
explicit transactional stack pins. Native/fake errors, stale cached requests,
replacement, bounded eviction and cleanup are exercised. Family aliases and
wider line/provider/Window services remain; 57 grouped contracts remain partial,
coverage stays unset and estimates remain 52% overall / 58% Windows. See
[API](text-system.md) and [evidence](validation-history.md#validation-t123).

## T124 family aliases and system UI snapshot

TEXTSYSTEM01 now includes exact current/legacy alias mapping and shared native
family expansion across membership, primary metrics, whole/range layouts and
fallback mappings. Windows UI-font discovery is a read-only copied snapshot;
strict fallback and logical cache identity differences are documented. Native
original-font mask/geometry/Frame/fallback and pure mapping checks execute.
Retained line/provider/generation/Window breadth and broad qualification remain.
The 57 grouped contracts remain partial, audited coverage is unset and estimates
remain 52% overall / 58% Windows. See [API](text-system.md) and
[evidence](validation-history.md#validation-t124).

## T125 explicit retained line ownership

TEXTSYSTEM01 now includes independent original native line owners, typed font-ID
runs, copied source/fonts/clusters and reused geometry/wrap queries. Native/fake
clear/close, capacity, staged failure, mixed features, empty/supplementary and
normal-stack checks execute. Frame cache/reuse indices, retained-line paint,
full glyph/provider/generation/Window services and qualification remain. The
57 grouped contracts stay partial; audited coverage remains unset and estimates
remain 52% overall / 58% Windows. See [API](retained-lines.md) and
[evidence](validation-history.md#validation-t125).

## T126 bounded frame cache

TEXTSYSTEM01 now includes current/previous unwrapped maps, independent returned
line clones, checked layout-index ranges and lazy font-epoch refresh. Native and
synthetic resource reuse, keys, retirement, bounds, failed clone/native staging
and source lifetime checks execute. Wrapped/force-width/paint/Window/provider
breadth remains; 57 grouped contracts stay partial, coverage is unset and the
estimate remains 52% overall / 58% Windows. See [API](line-cache.md) and
[evidence](validation-history.md#validation-t126).

## T127 independent wrapped lines

TEXTSYSTEM01 now includes WrappedLine owners with checked no-wrap/width/clamp
values, original-cluster rows and source intrinsic width/size. Native/fake
ligature, empty/fractional/64-row, source/epoch and nested capacity evidence
executes. Wrapped cache and full row/paint/glyph/Window breadth remain; 57 grouped
contracts stay partial, audited coverage is unset and estimates remain 52% overall
/ 58% Windows. See [API](wrapped-lines.md) and [evidence](validation-history.md#validation-t127).

## T128 wrapped frame reuse and atomic admission

TEXTSYSTEM01 now includes clamp-aware wrapped maps, dual indices and staged base/
wrapper/caller publication. Native/fake clamp-order, exact original reuse, range
preflight, map/log bounds and late plan/owner/clone rollback execute. Force-width,
full row/paint/glyph/provider/Window breadth and qualification remain; 57 grouped
contracts stay partial and coverage is unset. Estimates remain 52% overall / 58%
Windows. See [API](line-cache.md) and [evidence](validation-history.md#validation-t128).

## T129 explicit font collections

TEXTSYSTEM01 now includes immutable combined/system FontSet, style-aware native
aggregation, copied enumeration and private typed file/set source pins. Native/
fake matching/mask/range/Frame/fallback, parent/clear and staged failure/capacity
checks execute. Mutable global provider, force-width/full glyph/paint/Window and
qualification breadth remain. The 57 grouped contracts remain partial; audited
coverage is unset, estimates 52% overall / 58% Windows. See [API](font-sets.md)
and [evidence](validation-history.md#validation-t129).

## T135–T140 checked additions and method ledger

Selected original shaped glyphs/physical-font views, common AppContext forwarding, committed focus traps and copied display metadata now have integrated checked/optimized native/portable evidence. See validation-t135/137/138/139. The [method ledger](api-inventory.md) inventories all 96 pinned source files, with explicit skipped/unresolved records and nine reviewed partial mappings. Its lexical counts are not an API denominator. The older 57 grouped contracts remain partial; fixed estimates stay 52% overall / 58% Windows and audited API coverage stays unset. [Verification waves](verification-waves.md) freeze project inputs while subsequent lanes proceed.

## T141–T144 physical diagnostics, context targets and owned focus

The selected physical-glyph diagnostic, common window-target and owned-focus contracts now pass checked/optimized native and portable suites from one 545-input wave. The method ledger now has 25 reviewed partial mappings, including fourteen source-reviewed metric helpers and the two common window operations. General fractional shaping, raster/forced positioning, current-window association, listeners/tab groups, complete Window/style services and platform qualification remain. The 57 older grouped contracts remain partial, with API coverage unset and fixed 52% overall / 58% Windows estimates.

## T145/T146 raster and current-window routes

Independent physical outline/COLR-v0 A8 output and direct entity/window association now pass complete checked/optimized native and portable runs from one 553-input wave, plus all 58 compiler rejections. The method ledger has 26 reviewed partial mappings. Source effect ordering, full context/text/atlas/positioning behavior and platform qualification remain; audited API coverage is unset and fixed planning estimates remain 52% overall / 58% Windows.

## T147 operation-specific context review

All 11 root AppContext and five VisualContext methods now have [source-backed semantic records](context-parity-review.md). Seven scoped operations are adapted, eight remain partial and one distinct notifying-borrow behavior is missing. These are operation labels within a limited review, not a global coverage denominator. Intentional C3 ownership/flush conventions are separated from missing behavior. Seven dependency-based packages guide follow-up work; the method ledger has 34 reviewed records and coverage remains unset. Fixed estimates stay 52% overall / 58% Windows.

## T148–T150 executed context and sprite operations

Five visual operations and notifying mutable borrow now have integrated checked/optimized evidence and scoped-adapted method records. The 34 reviewed records comprise 13 adapted and 21 partial operations; these are not global API coverage. Snapshot/atlas/Scene glyph output passes independent checked/optimized GPU comparisons after all source owners close. Common constructors/background/creation effects, forced text and platform qualification remain; fixed estimates stay 52% overall / 58% Windows.

## T156–T159 retained text-service operation review

The [31-operation text review](text-service-parity-review.md) now has final
combined frozen evidence for retained styled single/multiline shaping, exact
boundary-sensitive raster keys, pooled fragment wrapping/truncation and checked
prewarm dispatch. The global selected ledger has47 reviewed records:45 scoped
adapted and two partial constructor/font-addition reporting gaps. All other
lexical items remain unreviewed. Full paint/color, reporting/application delivery,
stored-glyph helpers and broader platform qualification remain; the grouped text
contract stays partial, global API coverage unset, fixed estimates53% overall /
59% Windows. [Verification](validation-history.md#validation-t156-t159) distinguishes exact executed
scope and limits.

## T160–T162 metrics/cache facade closure

Four captured-glyph scans, generation-scoped reporting transport and fractional
Element/editor sizes pass the642-input native/portable O1 wave in both modes,
all65 compiler rejections and relevant tooling/API checks. See
[verification](validation-history.md#validation-t160-t162). Source review closes TEXT-08 against its
original metrics/cache/fallback facade criterion, with explicit bounded Windows
C3 policies. Automatic UI Frame/Window cache hooks, App reporting delivery and
full paint/cursor services remain TEXT-09; expanded raster and broad text fidelity
remain TEXT-07/TEXT-10. The grouped text contract remains partial. Fixed progress
is54% overall /60% Windows, Kit excluded; all51 selected records are scoped
adapted, while thousands of other lexical items remain unreviewed. Global API
coverage remains unset.
