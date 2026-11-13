# Source-backed Windows closure work

2026-11-12. Read-only source audits compared the current implementation with
pinned GPUI, then separated missing functionality from integration and qualification.
The fixed progress ledger is a capability convention, not a remaining-hours model.
Execution target: 48 hours to the Windows gate, ending 2026-11-14 23:22 UTC.
Prioritize required Windows behavior and batch verification; the target does not
guarantee that every exit criterion will pass within that interval.

| Package | Required outcome / current state |
| --- | --- |
| Integrated application — T266 | Actual typed Host/Window roots, application Runtime, two windows, named input, observers, services, editor/a11y and finite motion in the same workbench. The earlier single-renderer loop did not exercise these together. Headless/focused and later real Windows interactions must agree. |
| Element/native style — T267 | Carry existing backend capabilities through Element/refinement/copies/cache and exact content geometry: per-edge/rem values, independent bounds, flex basis/aspect, layout borders and scrollbars. Native Taffy already supports these; do not replace the backend. |
| Large static assets — T268 | Real large RGBA/decoded images, lazy pages, ordered GPU bindings and cache/reset/source-close/rollback. Keep default footprint small. Animated frames and larger SVG raster limits remain separate. |
| Responsive geometry — T269 | Implemented final-prepaint container queries and own-content grid absolute placement; optimized native/portable, nested-cache and virtual-row checks pass. |
| Incremental native layout — T274 | One private retained Taffy tree per Engine; node/style/topology reconciliation, conservative dynamic-measurement invalidation, frame-epoch reuse and failure rollback pass optimized checks. Descriptor packing and full selected-graph rewiring on topology changes remain; see [evidence](validation-retained-layout.md). |
| Sprite and image features — T270 | Affine sprites and grayscale implemented; optimized independent Vulkan/D3D12 pixels pass. Bounded image animation remains. |
| Typed logical input — T273 | Owned typed actions use copied keyboard layouts, normalized Unbind/NO_ACTION rules, display metadata and pending-chord rematching. Production number shortcuts refresh on layout/focus events. Injected layout/ticket checks are separate from real keyboard/IME qualification; see [evidence](validation-typed-logical.md). |
| Editor/input | Complete the project's word/visual-bidi/multiline editing behavior using existing shaping/wrapped geometry; then actual IME/clipboard/focus/selection across DPI and window destruction. GPUI core supplies an InputHandler contract, not this editor widget. |
| Native application/frame semantics — T271 | Per-window next-frame/animation queue implemented and optimized ownership/order checks pass. Verify remaining Windows-supported lifecycle callbacks. Existing menus, dialogs/shell, timelines, springs, preferences and observations are working engines. |
| Working Windows gate | Real two-window/DPI/input/dialog/cancellation/teardown, startup/idle/CPU/private/working-set/GPU memory and interaction/frame timings. Preserve explicit limits for unexecuted broader qualification. |

Scope decisions must follow pinned behavior. Existing primitive opacity is
multiplicative, as in GPUI; source layers primarily order batches. Platform surface
constructors inspected are macOS/iOS-gated. Arbitrary blend modes, radial/many-stop
gradients and full CSS writing modes must not become invented Windows parity work.
Principal path verbs/arcs/dashes/AA, two-stop gradients and wavy underlines already
exist; they need criterion closure review and application coverage, not rewrites.

The sources behind these findings include `ui/elements/layout_style.c3`,
`ui/elements/taffy_layout.c3`, `native/layout/src/lib.rs`, `assets/{image,atlas}.c3`,
`render/{primitives.c3,wgpu/shaders/quad.wgsl}`, `text/{editing,input}.c3`,
`core/frame_callbacks.c3`, `platform/application/lifecycle.c3` and the workbench
entry point. They correspond to pinned Style/Taffy, Scene, PathBuilder, Img,
ContainerQuery, Window, Platform and InputHandler contracts.

The [framework draft](framework-contract-draft.md) may be reviewed in parallel.
Its implementation starts after the [Windows behavior gate](windows-framework-gate.md),
with the eventual cross-platform backlog retained.

T272 now shares compatible wgpu devices, following the pinned
[Windows renderer](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/directx_renderer.rs#L114-L158)
resource split. Stable callback storage, independent window resources and
close-either/failure paths pass optimized hidden checks. Three fresh-process
pairs reduce median sampled private memory37.63% and working set26.50% with one
device instead of two. [Evidence](validation-shared-devices.md) distinguishes
this result from visible desktop and final budget qualification. Footprint
remains excessive; automatic recovery of existing windows after device loss
also remains open.
