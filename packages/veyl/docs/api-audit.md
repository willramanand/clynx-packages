# Windows core API audit - selected contracts

Reference: [GPUI at `f0d896f2c18a543335eb155f729d36b624695591`](https://github.com/zed-industries/zed/tree/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src), inspected 2026-11-10. The [machine-readable ledger](api-audit.json) records exact Git blob identities, root reexports and the selected contracts below. This is the first audit slice, not an exhaustive enumeration of every transitive public API. No completion percentage is derived from it. The [full-port inventory](port-inventory.md) remains the broader behavior checklist.

## Scope and reporting

The root file has 41 top-level `pub use` statements, several exporting whole modules or other crates. This is a lexical statement count, not a symbol/feature count. The ledger records their conditions, including profiler, test-support, seeds, queue and non-wasm exports. Public modules, public extern crates and macro-generated APIs also contribute to the real facade. Wildcard targets outside the selected Element/View/layout contracts are explicitly not fully enumerated. Existing entity/input/list work is not silently counted as whole-module coverage.

`Partial` below means an existing C3 behavior maps to part of the contract; it does not promise Rust syntax or signature compatibility. `Experiment only` means an isolated proof has run while the production path is unchanged. `Missing` means no matching public implementation. `Not audited` makes no completeness claim. The 30 rows group related contracts and cannot be used as an API denominator.

## Selected contracts

| ID | Upstream contract | State | Existing mapping and remaining behavior |
|---|---|---|---|
| CTX01 | `AppContext`: `new`, `reserve_entity`, `insert_entity` | partial | [src/core/entity.c3](../src/core/entity.c3); Explicit typed Store construction/reservation exists; common AppContext facade and arbitrary window-aware construction remain. |
| CTX02 | `AppContext`: `update_entity`, `as_mut`, `read_entity` | partial | [src/core/entity.c3](../src/core/entity.c3); Checked read/update scopes and explicit owned resource operations; no escaping Rust-style mutable borrow. |
| CTX03 | `AppContext`: `update_window`, `with_window`, `read_window` | missing | No typed multi-window registry or entity-to-current-window dependency map. |
| CTX04 | `AppContext`: `background_spawn` | partial | [src/core/background_values.c3](../src/core/background_values.c3); CPU callbacks and explicit resumable futures exist; arbitrary Rust Future/Send facade intentionally differs. |
| CTX05 | `AppContext`: `read_global` | partial | [src/core/global_values.c3](../src/core/global_values.c3); Typed app global read/update scopes exist; full shared context facade remains. |
| CTX06 | `VisualContext`: `window_handle`, `update_window_entity`, `new_window_entity`, `replace_root_view`, `focus` | missing | One native window prototype and keyed focus do not implement entity-backed visual contexts. |
| CTX07 | `BorrowAppContext`: `set_global`, `update_global`, `update_default_global` | partial | [src/core/global_values.c3](../src/core/global_values.c3); Typed set/ensure/update available; no blanket context abstraction. |
| CTX08 | `Reservation`: `entity_id` | partial | [src/core/entity.c3](../src/core/entity.c3); Checked Reservation.id plus explicit construction/cancel/transfer; assignment does not retain. |
| CTX09 | `EventEmitter`: `typed event relationship` | partial | [src/core/event_values.c3](../src/core/event_values.c3); Typed value/resource event registration and delivery exist; no full context/window-bound emitter facade. |
| CTX10 | `GpuSpecs`: `is_software_emulated`, `device_name`, `driver_name`, `driver_info` | not audited | Renderer implementation details are not evidence of the complete public reporting value. |
| EL01 | `Element`: `id`, `source_location` | partial | [src/ui/elements/tree.c3](../src/ui/elements/tree.c3); Keyed paths/generation checked IDs exist; source-location inspector and arbitrary user element identity remain. |
| EL02 | `Element`: `RequestLayoutState`, `PrepaintState`, `request_layout`, `prepaint`, `paint` | partial | [src/ui/custom/lifecycle.c3](../src/ui/custom/lifecycle.c3); T89 adds typed custom leaf request/measurement/prepaint/paint callbacks, owned phase states, checked ephemeral contexts and reverse commit/abort/fault cleanup. General custom child graphs, complete AnyElement/window context and accessibility remain. |
| EL03 | `Element`: `a11y_role`, `write_a11y_info`, `a11y_synthetic_children` | missing | No accessibility roles/properties/synthetic subtree or native adapter. |
| EL04 | `Element/IntoElement`: `into_any`, `into_element`, `into_any_element` | missing | Built-in values plus typed adopted custom leaves exist. Erased callback storage is private; no public checked AnyElement conversion/downcast or heterogeneous owned element collection yet. |
| EL05 | `Render/RenderOnce`: `render` | partial | [src/ui/component/render.c3](../src/ui/component/render.c3); T90 adds consumed typed components and exclusive-context entity-backed view render callbacks building scoped subtrees. Eager uncached construction; complete ViewElement/window/reactive dependency behavior remains. |
| EL06 | `ParentElement`: `extend`, `child`, `children` | partial | [src/ui/elements/tree.c3](../src/ui/elements/tree.c3); Frame.add plus T90 checked nested ComposeContext builders compose built-ins/custom leaves/views. Dynamic owned heterogeneous element collections and full ParentElement facade remain. |
| EL07 | `AnyElement`: `downcast_mut`, `request_layout`, `prepaint`, `paint`, `layout_as_root`, `prepaint_at`, `prepaint_as_root` | missing | Frame-level methods are not an AnyElement facade; root measurement/offset/focus result behavior remains. |
| VIEW01 | `AnyView/AnyWeakView`: `cached`, `downgrade`, `downcast`, `entity_type`, `entity_id`, `upgrade` | partial | [src/ui/view/any.c3](../src/ui/view/any.c3); T91 adds AnyView/AnyWeakView metadata, heterogeneous mounts, checked typed/entity downcasts and explicit strong/weak control ownership. Weak upgrades follow underlying entity lifetime even after erased strong retirement. Cached ViewElement/reactive Window dependencies remain. |
| VIEW02 | `View/ViewElement/EmptyView`: `entity_id`, `render`, `new`, `cached`, `request_layout`, `prepaint`, `paint` | partial | [src/ui/view/view.c3](../src/ui/view/view.c3); T90 typed View owns checked entity/render callback and mounts through exclusive model Context into a scoped subtree; stateless consumed component path also exists. Full ViewElement phases, cached dependencies/invalidation, EmptyView and Window contexts remain. |
| LAY01 | `TaffyLayoutEngine`: `new`, `clear` | partial | [src/ui/layout/ownership.c3](../src/ui/layout/ownership.c3); T86 checked leases/epochs now back a Tree-owned default frame engine (T88), with reverse init/close cleanup. Native trees remain call-owned; incremental native cache/dirtying and full context facade remain. |
| LAY02 | `TaffyLayoutEngine`: `request_layout` | partial | [src/ui/layout/style.c3](../src/ui/layout/style.c3); T87 maps pinned layout fields; T88 uses copied Element descriptions for default text/image/mixed-container and list viewport/row layout. Full custom-element/style facade and broad qualification remain. |
| LAY03 | `TaffyLayoutEngine`: `request_measured_layout` | partial | [src/ui/layout/device.c3](../src/ui/layout/device.c3); T88 routes preflight text/image sizes and scoped list viewport measurement into the default engine, including max-content row samples. Rich text/window services and live DPI qualification remain. |
| LAY04 | `TaffyLayoutEngine`: `stretch_auto_size_to_fill` | partial | [src/ui/layout/ownership.c3](../src/ui/layout/ownership.c3); Standalone root auto fill preserves explicit dimensions. T88 frame roots and virtual rows use owner allocations; frame bridge currently uses 1x options. Real window DPI notifications remain. |
| LAY05 | `TaffyLayoutEngine`: `compute_layout` | partial | [src/ui/layout/compute.c3](../src/ui/layout/compute.c3); T88 replaces the default frame solver with checked Taffy and commit-only scene/input/list publication. Incremental native dirtying/cache, custom elements/views, Window/App text services and live DPI remain. |
| LAY06 | `TaffyLayoutEngine`: `layout_bounds` | partial | [src/ui/layout/compute.c3](../src/ui/layout/compute.c3); T87 publishes snapped absolute logical bounds and corresponding relative bounds, accumulating raw device-space parent origins before edge snapping. Explicit raw comparison mode exists; live DPI/GPU/performance qualification remains. |
| LAY07 | `AvailableSpace/LayoutId`: `Definite`, `MinContent`, `MaxContent`, `min_size`, `opaque layout identity` | partial | [src/ui/layout/measurement.c3](../src/ui/layout/measurement.c3); Checked LayoutIds and signed definite/min/max-content constraints now feed frame measurement and virtual samples. Broader context/graph-edit facade remains; no native ABI escapes. |
| BUILTINS | `element reexports`: `anchored`, `animation`, `canvas`, `container_query`, `deferred`, `div`, `image_cache`, `img`, `list`, `surface`, `svg`, `text`, `uniform_list` | not audited | Reexports recorded; prior scoped list/div/image evidence is in port inventory, not full module parity. |
| LAY08 | `Style layout fields`: `display`, `overflow`, `scrollbar_width`, `position`, `inset`, `size`, `min_size`, `max_size`, `aspect_ratio`, `margin`, `padding`, `border_widths`, `align_items`, `align_self`, `align_content`, `justify_content`, `gap`, `flex_direction`, `flex_wrap`, `flex_basis`, `flex_grow`, `flex_shrink`, `grid_cols`, `grid_rows`, `grid_location` | partial | [src/ui/layout/style.c3](../src/ui/layout/style.c3); Pinned layout fields map into the private kernel; T88 Element translation is the default frame route. Rich standalone Style/grid is not a full frame styling/refinement/paint/inheritance facade. |
| LAY09 | `Device-pixel helpers`: `round_half_toward_zero`, `round_to_device_pixel`, `round_stroke_to_device_pixel`, `ceil_to_device_pixel` | partial | [src/ui/layout/device.c3](../src/ui/layout/device.c3); T87 executes authored/stroke/measurement and final absolute-edge rules at 1x, 1.25x and 1.5x, including nested unrounded origins. Actual display/DPI/rendering and broader numeric/performance qualification remain. |
| LAY10 | `GridLocation/GridPlacement`: `row`, `column`, `Line`, `Span`, `Auto` | partial | [src/ui/layout/style.c3](../src/ui/layout/style.c3); T87 supports explicit/negative lines, spans and auto placement as copied C3 values with capacity limits. Full geometry API and broader grid qualification remain. |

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
while retaining fake window/text services. See [T88 evidence](validation-t88.md)
and [layout styles](layout-style.md).

The frame bridge currently uses 1x logical coordinates and its existing Element
fields. Standalone rich Style/grid/fractional-scale engine evidence does not
supply a complete frame styling/refinement API or actual monitor/GPU evidence.
Incremental native cache/dirtying, custom elements/views, rich text/window
services, packaging/performance and other-platform execution remain open.

## Next breadth priorities

T89 adds the first typed custom leaf phase contract with explicit owned state and checked cleanup. T90 adds consumed components and typed entity-backed view rendering with scoped subtree and identity boundaries. T91 adds checked AnyView/AnyWeakView erasure/downcasts with entity-aware weak lifetime. Next extend custom child/dynamic element graphs and retained entity/window integration. Dependency capture and retained view-cache invalidation must connect to real window identities. Then address rich text and path drawing, multiple-window lifecycle, desktop services and accessibility. Kit expansion and macOS/Linux implementations follow Windows core usefulness while remaining in the full-port objective. Further root exports and nested public modules need additional audit slices as those areas are built.

## Evidence and limits

See [T84 validation](validation-t84.md), [T85 validation](validation-t85.md), [T86 validation](validation-t86.md), [T87 validation](validation-t87.md) [T88 validation](validation-t88.md), [T89 validation](validation-t89.md), [T90 validation](validation-t90.md), [T91 validation](validation-t91.md) and [bridge instructions](../experiments/taffy-bridge/README.md). Default frame integration is executed at 1x. These checks do not establish general CSS/GPUI layout parity, native macOS/Linux support, real IME/accessibility behavior or broad performance qualification. The public C3 ownership model remains explicit clone/take/release and checked weak upgrades; no implicit retain, compiler-enforced moves, Arc semantics or memory-safety claim follows from this dependency.
