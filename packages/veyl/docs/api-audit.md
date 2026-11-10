# Windows core API audit â€” first slice

Reference: [GPUI at `f0d896f2c18a543335eb155f729d36b624695591`](https://github.com/zed-industries/zed/tree/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src), inspected 2026-11-10. The [machine-readable ledger](api-audit.json) records exact Git blob identities, root reexports and the selected contracts below. This is the first audit slice, not an exhaustive enumeration of every transitive public API. No completion percentage is derived from it. The [full-port inventory](port-inventory.md) remains the broader behavior checklist.

## Scope and reporting

The root file has 41 top-level `pub use` statements, several exporting whole modules or other crates. This is a lexical statement count, not a symbol/feature count. The ledger records their conditions, including profiler, test-support, seeds, queue and non-wasm exports. Public modules, public extern crates and macro-generated APIs also contribute to the real facade. Wildcard targets outside the selected Element/View/layout contracts are explicitly not fully enumerated. Existing entity/input/list work is not silently counted as whole-module coverage.

`Partial` below means an existing C3 behavior maps to part of the contract; it does not promise Rust syntax or signature compatibility. `Experiment only` means an isolated proof has run while the production path is unchanged. `Missing` means no matching public implementation. `Not audited` makes no completeness claim. The 27 rows group related contracts and cannot be used as an API denominator.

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
| EL02 | `Element`: `RequestLayoutState`, `PrepaintState`, `request_layout`, `prepaint`, `paint` | partial | [src/ui/elements/tree.c3](../src/ui/elements/tree.c3); Built-in frame phases and transactional publication exist; no user-defined per-element phase state/callback contract. |
| EL03 | `Element`: `a11y_role`, `write_a11y_info`, `a11y_synthetic_children` | missing | No accessibility roles/properties/synthetic subtree or native adapter. |
| EL04 | `Element/IntoElement`: `into_any`, `into_element`, `into_any_element` | missing | Concrete built-in Element values do not provide checked arbitrary dynamic element storage/conversion. |
| EL05 | `Render/RenderOnce`: `render` | missing | Counter manually builds a frame; generic stateful render and owned component render boundaries remain. |
| EL06 | `ParentElement`: `extend`, `child`, `children` | partial | [src/ui/elements/tree.c3](../src/ui/elements/tree.c3); Frame.add builds checked trees; general heterogeneous child composition remains. |
| EL07 | `AnyElement`: `downcast_mut`, `request_layout`, `prepaint`, `paint`, `layout_as_root`, `prepaint_at`, `prepaint_as_root` | missing | Frame-level methods are not an AnyElement facade; root measurement/offset/focus result behavior remains. |
| VIEW01 | `AnyView/AnyWeakView`: `cached`, `downgrade`, `downcast`, `entity_type`, `entity_id`, `upgrade` | missing | Entity weak handles alone are not view type erasure, checked rendering or retained subtree caches. |
| VIEW02 | `View/ViewElement/EmptyView`: `entity_id`, `render`, `new`, `cached`, `request_layout`, `prepaint`, `paint` | missing | Entity-backed and stateless render boundaries, dependency capture/cache invalidation and empty view remain. |
| LAY01 | `TaffyLayoutEngine`: `new`, `clear` | experiment only | [experiments/taffy-bridge/src/lib.rs](../experiments/taffy-bridge/src/lib.rs); Each proof call owns/frees a fresh Taffy tree. Production has no persistent checked Taffy owner or clear lifecycle. |
| LAY02 | `TaffyLayoutEngine`: `request_layout` | experiment only | [experiments/taffy-bridge/c3/layout.c3](../experiments/taffy-bridge/c3/layout.c3); Private generic flex/grid/block/hidden packets cover a small style subset; no full style conversion or production layout ID. |
| LAY03 | `TaffyLayoutEngine`: `request_measured_layout` | experiment only | [experiments/taffy-bridge/c3/measured.c3](../experiments/taffy-bridge/c3/measured.c3); T85 routes dynamic C3 callbacks with known/definite/min/max-content constraints and original-fault/invalid-result rollback. Production font/text services, layout ownership and frame integration remain. |
| LAY04 | `TaffyLayoutEngine`: `stretch_auto_size_to_fill` | missing | Explicit proof dimensions only; preserve explicit dimensions and fill root auto dimensions in production integration. |
| LAY05 | `TaffyLayoutEngine`: `compute_layout` | experiment only | [experiments/taffy-bridge/src/lib.rs](../experiments/taffy-bridge/src/lib.rs); Exact dependency and unrounded definite-space layout work. Incremental dirtying/cache, DPI authored-length snapping and rollback integration remain. |
| LAY06 | `TaffyLayoutEngine`: `layout_bounds` | experiment only | [experiments/taffy-bridge/src/lib.rs](../experiments/taffy-bridge/src/lib.rs); Proof returns parent-relative unrounded bounds. Upstream computes absolute device-space edge snapping then logical bounds. |
| LAY07 | `AvailableSpace/LayoutId`: `Definite`, `MinContent`, `MaxContent`, `min_size`, `opaque layout identity` | partial | [src/ui/layout/measurement.c3](../src/ui/layout/measurement.c3); T85 adds checked copied space/known-dimension/measurement values. Production owner/generation checked LayoutId and the complete AvailableSpace facade remain; no Rust NodeId may escape. |
| BUILTINS | `element reexports`: `anchored`, `animation`, `canvas`, `container_query`, `deferred`, `div`, `image_cache`, `img`, `list`, `surface`, `svg`, `text`, `uniform_list` | not audited | Reexports recorded; prior scoped list/div/image evidence is in port inventory, not full module parity. |

## Layout decision

The pinned GPUI root manifest selects **Taffy =0.15.0** without default features; its GPUI crate enables std, taffy_tree, flexbox, grid, block_layout, float_layout and content_size. The pinned lock checksum is `3c8480887e8803986d96a7173729565520d4bbb721ad6b7ad6941a22897207aa`. The downloaded package matches it. The proof uses that version and those features, with slotmap 1.0.7, smallvec 1.16.1 and version_check 0.9.5 matching the compiled upstream supporting packages. The full probe lock also resolves disabled optional Serde packages; those versions are not claimed to match the upstream resolution.

**Proceed with a private Taffy adapter.** The C3-to-Rust C ABI proof computes real flex growth, reversed flow, grid tracks, nested block/hidden layout and constant intrinsic leaf sizes. T85 additionally routes dynamic C3 callbacks with known/definite/min/max-content constraints; shared typed measurement values now compile in the production source groups. Both C3 and native validation reject malformed trees and invalid numeric inputs, preserving caller output. The proof returns unrounded parent-relative bounds. GPUI's adapter additionally snaps authored absolute lengths in device space, connects measured leaves to Window/App font/text state, fills root auto dimensions, caches identities and returns absolute edge-snapped logical bounds. These are production integration requirements, not completed behavior.

Keep the current layout path functional while adding a typed production layout owner, checked IDs, complete existing-style conversion and production text/image callback routing. Integrate the candidate tree with existing frame rollback, clipping, text/image measurement and virtual-list reconciliation before selecting it by default. Use independent geometry expectations and the existing ownership regressions to gate migration. Do not expand the custom engine with grid/RTL as a parallel implementation. The proof alone does not settle final DLL/static packaging, performance or cross-platform execution.

## Next breadth priorities

After the layout boundary, add custom elements with explicit owned state through request-layout/prepaint/paint and checked cleanup on aborted frames; add entity-backed and stateless view composition. Dependency capture and retained view-cache invalidation must connect to real window identities. Then address rich text and path drawing, multiple-window lifecycle, desktop services and accessibility. Kit expansion and macOS/Linux implementations follow Windows core usefulness while remaining in the full-port objective. Further root exports and nested public modules need additional audit slices as those areas are built.

## Evidence and limits

See [T84 validation](validation-t84.md), [T85 validation](validation-t85.md) and [bridge instructions](../experiments/taffy-bridge/README.md). Headless bridge checks do not establish production Taffy integration, general CSS/GPUI layout parity, native macOS/Linux support, real IME/accessibility behavior or broad performance qualification. The public C3 ownership model remains explicit clone/take/release and checked weak upgrades; no implicit retain, compiler-enforced moves, Arc semantics or memory-safety claim follows from this dependency.
