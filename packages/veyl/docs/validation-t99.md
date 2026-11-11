# T99: two-stop gradient rendering

Executed 2026-11-10 on Windows x64. Copied gradient values feed clipped rounded
scene fills/strokes, element backgrounds and custom paint scopes. Existing solid
hover/pressed backgrounds override the base gradient. The GPU instance contract
changes from five to seven float4 attributes (80 to 112 bytes), with matching C3
offset assertions, renderer vertex descriptors and WGSL inputs/outputs.

GPUI references at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Reference | Git blob | Lines |
|---|---|---|
| `crates/gpui/src/color.rs` | `3bd893f99357051e1936f52e22c4c40d6dd24887` | 1070 |
| `crates/gpui_windows/src/shaders.hlsl` | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Two-stop values, angle/aspect geometry and selected Oklab transforms are adapted
with Apache-2.0 attribution. C3 lifetime/admission boundaries remain original.
The existing exact sRGB transfer and linear-output target remain; the upstream
gamma-2.2 approximation and dithering are not copied. See the [Oklab reference](https://bottosson.github.io/posts/oklab/)
and [sRGB conversion reference](https://www.w3.org/TR/css-color-4/#color-conversion-code).
Coincident stops get an explicit right-owned hard edge instead of division by zero.

`tests/unit/gradients.c3` executes all four cardinal angles, a nonsquare diagonal
against pinned aspect geometry, stop cropping/outside clamping, equal stops,
straight alpha, an encoded-sRGB midpoint (linear 0.21404114) and an independent
red/blue Oklab midpoint numeric anchor. Invalid angle/stops/colors and nonfinite
values reject. Scene checks cover original bounds after clipping, packed direction,
rounded stroke clamping, forged renderer payloads, empty culling, capacity failure
and no partial append. Element checks cover keyed identity, clipping, solid state
overrides, last base setter and failed/uncommitted-frame preservation. Custom
painting translates once to client coordinates and callback failure retains the
previous committed scene.

Portable checked/unchecked suites pass. `tools/check.ps1 -Headless` passes generated
bindings/data, ten tooling regressions, existing native transport/DirectWrite/WIC/
wgpu checks, checked/unchecked runs and 44 expected compile-time rejections. Final
checked executables build. Separately, `tools/check-path-shader.ps1` creates an
actual headless wgpu-native device and validates the updated shader plus the real
seven-attribute render pipeline. It creates no native window/surface and presents
no frame. This validates compilation/pipeline compatibility, not GPU pixel agreement.

The planning estimate stays 47% overall / 52% Windows: RENDER-07 also includes
underline/polychrome and broader primitives. This slice earns no additional full
checklist milestone. Gradient paths, patterns, dither, broader style/refinement,
multi-stop/radial fills, readback/live visual review and performance remain open.
No real IME/accessibility or macOS/Linux qualification ran.
