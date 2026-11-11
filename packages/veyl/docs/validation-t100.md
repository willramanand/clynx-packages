# T100: outer and inset shadows

Executed 2026-11-10–11 on Windows x64. Scene/Element/custom paint support copied box
shadow values, uniform rounded sources, offset/spread, zero-blur antialiasing and
blurred outer/inset masks. Element descriptions borrow a slice until admission;
Frame admission copies values into a bounded shared arena, with atomic rejection.
Outer shadows use ancestor clipping; insets layer after background and preserve
the original rounded element mask. All shadow state stays in copied C3 values.

References at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Exact Git blob | Lines |
|---|---|---|
| `crates/gpui/src/style.rs` | `323c79e004fef41ffce959ac67eee2600ab50d39` | 1529 |
| `crates/gpui/src/window.rs` | `28752574dc8450390fb072f3abf3bbdfe1ebc7bb` | 10682 |
| `crates/gpui/src/scene.rs` | `a4116aa52519db1035b8b58cdc7fc2a08e6cc38d` | 949 |
| `crates/gpui_windows/src/shaders.hlsl` | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

BoxShadow fields, offset/spread/order, complementary inset geometry and the
selected Gaussian mask are adapted with Apache-2.0 attribution. Normalized
integration is algebraically equivalent to the selected four-sample integral,
with dimensionless weighting avoiding tiny-sigma density overflow. C3 admission,
arena lifetime and existing-packet WGSL adaptation remain original. Uniform radii
clamp to the source size; full per-corner shadow/style facade remains.

Portable checked/unchecked checks cover zero-blur center/edge/corner masks,
Gaussian center/half-plane behavior, one-sigma outside coverage versus an
independent normal CDF anchor, thin-box coverage versus an independent product-of-
erf anchor, rounded symmetry, inset clipping/complement, collapsed source/hole,
and finite exact-edge coverage with sigma 1e-25. These test CPU math; GPU subnormal
handling is not qualified. Scene checks verify offset/spread, three-sigma bounds,
fractional coordinates, clipped original geometry, inset metadata, malformed
packets and no append on capacity/invalid/culled input.

Frame checks verify copied temporary lists after source mutation, outer/fill/
inset/border ordering, exclusion from hit bounds, own clip versus ancestor clip,
visible tails from offscreen sources, arena-full/oversized-list atomic rejection,
and failed/aborted-frame identity/output preservation. Custom callbacks enforce
paint phase, translate local coordinates once and preserve prior output on fault.

`tools/check.ps1 -Headless` passes checked/unchecked runs, ten tooling tests,
generated/data checks, existing 49 DirectWrite SDK facts and WIC/wgpu ABI checks,
44 expected compile-time rejections and final checked executable builds.
Portable checked/unchecked runs also pass. Separately,
`tools/check-path-shader.ps1` creates a real headless wgpu-native device and
validates the updated shader and existing seven-attribute pipeline. There is no
native window, surface, input injection or frame presentation. Shader compilation
does not prove GPU pixel agreement or visual/performance quality.

The fixed planning estimate remains 47% overall / 52% Windows: RENDER-08 includes
asymmetric corners/borders and richer masks as well as shadows. No extra complete
checklist point is earned. Live typography/shadow/DPI/IME/accessibility, performance
and macOS/Linux qualification remain open.
