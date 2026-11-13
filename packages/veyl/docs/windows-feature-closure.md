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
| Incremental native layout | Retain and dirty native layout state safely instead of allocating a fresh native tree per compute; preserve transactional geometry and measure invalidation. Retained view caching already exists. |
| Sprite and image features — T270 | Affine sprites and grayscale implemented; optimized independent Vulkan/D3D12 pixels pass. Bounded image animation and logical/layout-aware typed bindings remain. |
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

Memory follow-up: the two-window Host diagnostic currently creates two wgpu
devices. The pinned [Windows renderer](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui_windows/src/directx_renderer.rs#L114-L158)
receives shared DirectX devices and clones their references into each renderer,
while keeping window resources and pipelines separate. C3 currently requests a
device in every renderer initialization. Investigate explicit checked shared
device ownership first; retain per-window surfaces/resources and correct callback
lifetime, backend compatibility, failure rollback and last-owner cleanup. The
source difference identifies a candidate improvement, not its measured savings.
