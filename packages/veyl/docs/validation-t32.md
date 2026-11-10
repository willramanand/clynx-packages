# T32: rounded fills and inward borders

Executed on Windows x64, 2026-11-09.

`tools/check-portable.ps1` and `-Unchecked` pass focused shape admission/geometry
checks and the shared suite. `tools/check.ps1` passes offline generation, Python
tool checks, native ordered input, safe/unchecked suites, compile-fail checks and
three presented GPU frames with zero reported GPU errors. Final binaries use
checked mode. Five float4 instance attributes are protected by C3 compile-time
size/offset checks and the executed shader pipeline.

New scene/element checks cover cropped original shape coordinates, clamped
radius/stroke, unchanged linear alpha and subpixel stroke values, invalid forged
descriptors, empty geometry/capacity, clipped rounded focus and failed-frame
rollback. GPU shader coverage subtracts the inset shape from the outer shape
for borders; it multiplies the resulting coverage into the existing linear alpha.

Live review: rounded field/buttons, thin borders and curved focus outlines are
visible. Mouse Add, Tab then Enter Reset, outer/inner scrolling and selecting
row 2 work. Partially clipped list rows retain the original curve. Alt+F4 closes
the reviewed instance and absence from the window list is confirmed.

Scope: one uniform radius and one inward border color/width per box. Radius and
stroke clamp to half the smaller original dimension. Paint cropping retains the
original shape. Pointer hits and child content clips remain rectangular.
Per-corner radii, rounded child masks, asymmetric borders, shadows, gradients and
images/paths remain open. No pixel-readback/golden AA test or broad rendering,
performance/platform/IME/accessibility qualification is claimed.
