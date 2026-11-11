# T102: dashed border phase and style

Executed 2026-11-11 on Windows x64. Copied BorderStyle values flow through
Scene/Element/custom border paint and the CPU coverage reference. The existing
128-byte/eight-attribute packet reuses mode-5 stroke as its checked style tag;
no attributes, native dependencies or runtime downloads are added.

At Zed `f0d896f2c18a543335eb155f729d36b624695591`, BorderStyle comes from
`crates/gpui/src/scene.rs`, blob `a4116aa52519db1035b8b58cdc7fc2a08e6cc38d`
(949 lines). Straight edge fitting, nominal 2-width/1-width dash/gap, cumulative
rounded side/arc phase, neighboring corner velocities and antialias logic follow
`crates/gpui_windows/src/shaders.hlsl`, blob
`2f9a00c4186c37269e1b16f63838816e42179ec1` (1268 lines). Apache-2.0 attribution
remains. C3 copied values, shared finite-range admission and explicit degenerate
guards are original. Modulo uses a quotient truncated toward zero, matching HLSL.

Portable checked/unchecked execution verifies 2px borders with 4px dashes/2px gaps,
half-pixel transitions, fitted endpoints, continuous short edges and a reduced
single gap. Independent double-precision cumulative-perimeter anchors cover a
120×80 rounded shape with radii 8/12/16/4 and widths 2/4/3/1: top phase coverage
0.453672916, right 0.530658674 and bottom-left arc 0.377484249. The top-right arc
checks the slower neighboring velocity. Zero sides/all-zero masks, a lone side's
corner, tiny representable widths and rejection of nonrepresentable float phase
also execute.

Packet tests cover original phase after clipping, unknown style tags, forged
range failures, invalid-style-before-cull and capacity rollback. Frame tests cover
copied style after caller mutation, independent solid focus rings, unknown enum
admission, paint-time arithmetic failure, uncommitted output and legacy uniform
width/radius routing. Custom callbacks preserve local translation/phase and retain
the prior committed scene on paint fault. The malformed enum fixture forges local
storage explicitly; ordinary C3 checked casts correctly reject out-of-range values
before the API is entered.

Portable checked/unchecked suites pass. `tools/check.ps1 -Headless` passes generated
bindings/data, ten tooling regressions, existing 49 DirectWrite SDK facts and
WIC/wgpu ABI checks, checked/unchecked execution, 44 intended compile-time
rejections and final checked executable builds. Separately,
`tools/check-path-shader.ps1` validates the actual updated WGSL and pipeline on a
real headless wgpu-native device. No native window/surface/presentation or input
injection runs. Compilation/pipeline compatibility is not GPU pixel agreement.

Planning estimates remain 48% overall / 53% Windows. This improves the existing
rendering capability; it earns no extra full checklist point. Full Style/layout/
refinement/combined-quad services, GPU readback/live DPI/visual/performance,
accessibility/IME and macOS/Linux qualification remain open.
