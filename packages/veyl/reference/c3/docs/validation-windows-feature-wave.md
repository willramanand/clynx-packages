# Windows feature integration

T266–T271 connect the Windows workbench to two actual Host-owned Window roots,
carry native layout options through Element authoring, and add lazy image pages,
container queries, affine sprites/grayscale and per-window frame callbacks.
The workbench shares application/model ownership, routes named commands through
the Host, and exercises observers, services, semantic editing and finite motion.

The combined source checkpoint is `windows-feature-wave-20261113b`: 1,250 inputs.
Earlier checkpoints caught two legacy driver initializers and a deferred-cache
fixture that needed to exhaust the newly supported overflow pages too. Two old
field-count assertions now check preserved low IDs plus the explicit extension.
Its manifest hash is
`35965a3277df43dab881a0939a5df92a01a2627ce38db5db5659b431e915debc`.
The machine record in `windows-feature-results.json` identifies completed gates,
binary/log hashes, separate example inputs and source/index verification.

The optimized production workbench passed 100 headless frames. A separate hidden
run passed two-window teardown with pending input, background work and frame
scheduling, closing either window. These windows were nonactivating. This does
not qualify visible focus, real IME, monitor movement or assistive technology.

Element layout now carries rem/per-edge values, independent size constraints,
flex basis/aspect, layout borders and scrollbar geometry. Native computed insets
publish transactionally with bounds. Existing paint-only borders retain their
meaning. The frame rem default remains 16; the native layout tree is still rebuilt.

Static RGBA/QOI/PNG/JPEG resources allow dimensions up to 4096×4096. The existing
inline image page remains; up to seven additional pages allocate lazily, bounded
to 64 MiB of extra pixels per Atlas. Draws preserve page order and sRGB handling.
Failure, cache replay, source closure, reset and two-bank scene rollback are
checked. The independent pixel fixture passed on Vulkan and D3D12, six captures
and 56 channel comparisons per run. The captured reruns selected D3D12 for both
Auto and explicit D3D12; earlier Vulkan development evidence remains separate.
SVG raster limits and animation remain.
Transactional replacement can briefly retain both old and candidate GPU pages.

The hidden idle diagnostic now measures two windows and two GPU devices. The
D3D12-first run sampled 337,555,456 bytes working set and 697,790,464 bytes private
memory, with no idle input, redraw or presentation. Its approximately 6.86-second
interval consumed 0.015625 CPU seconds. This footprint remains excessive and
needs investigation. It cannot be compared as an improvement against the older
single-window measurements, and it is not visible desktop performance evidence.

Container query content materializes once during final prepaint, after its parent
box is assigned. Nested queries, cached descendants and virtual rows preserve
that timing. Own-content grids retain intrinsic text size while line-placed
absolute children use their authored inner grid as containing block.

Sprite transforms preserve actual hardware parallelogram coverage, world clipping,
glyph phase, color-layer opacity, DPI and page order. Grayscale uses linear RGB
luminance before tint/opacity; this is an explicit C3 color-domain adaptation.
The independent fixture passed 13 captures and 32,808 channel comparisons with
zero mismatches on each of Vulkan and D3D12. It checks rotation, shear, reflection,
RGB/BGR, color glyphs, SVG and page-aware grayscale. Its earlier source wave
differs from the final runtime wave only in those two field-count test assertions.

Per-window next-frame callbacks run before composition when that window accepts
its frame signal. They can change the same frame, do not require a GPU present,
and do not replay after draw failure. Paused windows retain ready callbacks
without repeated deadlines; capture cancellation and window retirement are checked.

Fixed planning estimates remain 62% overall / 69% Windows;
there is no new audited API percentage or broad platform qualification claim.
