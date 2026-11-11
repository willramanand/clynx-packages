# T101: independent corners, solid asymmetric borders and rounded image masks

Executed 2026-11-11 on Windows x64. Copied Corners/BorderWidths feed Scene,
Element and custom paint. Solids, gradients, images, outer/inset shadows and focus
rings share the selected corner geometry. Solid borders use independent physical
edge widths and the selected GPUI inner-ellipse approximation. Original shape
geometry remains after rectangular clipping. Layout/hit bounds remain rectangular.

References at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Exact Git blob | Lines |
|---|---|---|
| `crates/gpui/src/geometry.rs` | `234299825c92fd53e05d284559d166cce0d33dac` | 4088 |
| `crates/gpui_windows/src/shaders.hlsl` | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Independent half-short-side corner clamping, quadrant selection, zero-edge
suppression and inner-ellipse solid border rules are adapted with Apache-2.0
attribution. Existing shadow source mapping follows T100's pinned sources.
C3 value/admission/packet boundaries remain original.

`tests/unit/corners.c3` checks four independent corner selections, edge/center
coverage, clamp behavior, physical border widths, half-pixel transitions, zero
edge/all-zero fringe suppression and an independent quarter-ellipse numeric
anchor. It checks clipped solid/gradient/border packets, forged corner/edge/mode
rejection, independent inset source/element radii, oversized edge payload mode
separation, copied image runs with independent UV/mask clipping, no mutation on
invalid style/capacity failure, copied Element values after caller mutation,
rounded image/focus masks, last-setter precedence, rectangular hit policy and
failed/uncommitted frames. Custom callbacks check phase, local translation and
prior-scene preservation on paint failure.

The packet adds one float4 attribute: 128 bytes/eight attributes versus 112/seven.
Inset element corners and edge widths reuse the atlas payload only in their
checked modes. Source corners have their own attribute. Buffer stride, attribute
descriptors, shader inputs and C3 offset assertions agree. No new native
dependencies are added. Review identified a possible all-zero raw border fringe;
the shader now explicitly returns zero, matching CPU/Scene culling. GPU pixel
readback has not been performed for that case.

Portable checked/unchecked suites pass. `tools/check.ps1 -Headless` passes generated
bindings/data, ten tooling regressions, existing 49 DirectWrite SDK facts and
WIC/wgpu ABI checks, checked/unchecked execution, 44 intended compile-time
rejections and final checked application/check builds. Separately,
`tools/check-path-shader.ps1` creates a real headless wgpu-native device and validates
the updated shader plus eight-attribute pipeline. It creates no window/surface
and presents no frame; pipeline success does not establish pixel agreement.

T100 plus T101 cover the named RENDER-08 capability categories on the fixed
planning checklist: bounded shadows, asymmetric corners/borders and rounded image
masks. That earns its planning point without changing the denominator or criterion:
48/100 overall (48%) and 48/90 Windows/shared milestones (53% rounded). This is
not full Style/exported-symbol coverage or release readiness. Dashed borders,
arbitrary masks/subtree clips, layout/refinement integration, readback/live visuals,
DPI/accessibility/IME/performance and non-Windows execution remain unqualified.
