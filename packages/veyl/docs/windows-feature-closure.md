# Source-backed Windows closure work

2026-11-12. Read-only source audits compared the current implementation with
pinned GPUI, then separated missing functionality from integration and qualification.
The fixed progress ledger is a capability convention, not a remaining-hours model.
The provisional4–10day forecast is optimistic for an integrated Windows candidate;
it is not evidence that every Windows exit criterion will close in that interval.

| Package | Required outcome / current state |
| --- | --- |
| Integrated application — T266 | Actual typed Host/Window roots, application Runtime, two windows, named input, observers, services, editor/a11y and finite motion in the same workbench. The earlier single-renderer loop did not exercise these together. Headless/focused and later real Windows interactions must agree. |
| Element/native style — T267 | Carry existing backend capabilities through Element/refinement/copies/cache and exact content geometry: per-edge/rem values, independent bounds, flex basis/aspect, layout borders and scrollbars. Native Taffy already supports these; do not replace the backend. |
| Large static assets — T268 | Real large RGBA/decoded images, lazy pages, ordered GPU bindings and cache/reset/source-close/rollback. Keep default footprint small. Animated frames and larger SVG raster limits remain separate. |
| Responsive geometry | Add post-layout container queries and close own-content grid absolute-containing-block restrictions. Grid tracks/dense placement already exist. |
| Incremental native layout | Retain and dirty native layout state safely instead of allocating a fresh native tree per compute; preserve transactional geometry and measure invalidation. Retained view caching already exists. |
| Sprite and image features | Source matrix-based monochrome/subpixel sprite transforms, polychrome grayscale, bounded image animation and logical/layout-aware typed bindings still need closure. |
| Editor/input | Complete the project's word/visual-bidi/multiline editing behavior using existing shaping/wrapped geometry; then actual IME/clipboard/focus/selection across DPI and window destruction. GPUI core supplies an InputHandler contract, not this editor widget. |
| Native application/frame semantics | Verify Windows-supported lifecycle callbacks and per-window next-frame/animation scheduling. Existing menu command models, dialogs/shell calls, timelines, springs, motion preferences and scoped observations are working engines, not absent implementations. |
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
