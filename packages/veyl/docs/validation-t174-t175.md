# Arc/dash paths and anchored/deferred elements

The 733-input frozen `path-overlays-20261112a` wave passes complete native and
portable O1 suites with compiler safety enabled and disabled. Manifest SHA256:
`a1dd4dc87a6fd6a23a7cb02817e8b66a2e8a0c79931566f8ccaed1bf1ec9fbae`.
All 73 compiler-rejection fixtures and 58 relevant tooling checks pass.

T174 adds elliptical/relative SVG arcs and copied dash patterns through pinned
Lyon measurement/tessellation. Tests include source arc flags/rotation/signs,
degenerate cap behavior, odd/global/transformed/zero dash patterns, bounded work,
atomic admission and existing path ownership/paint regressions. Independent C
packet facts verify ABI2 sizes/offsets and rejection of an old four-byte version
packet before reading the larger structure. Four optimized Rust tests pass.

The pinned arc builder inserts a zero-length line which can cause the pinned
measurement sampler to emit NaN for an ordinary dashed arc. An independent
upstream reproducer demonstrates the defect. Dash measurement now removes only
exact zero-length lines; actual curves, arclength and undashed cap behavior remain.
Actual optimized GPU checks pass 6,340 analytic comparisons across straight
dashes, ellipses and repaired curved dashes, after source owners are released.
Antialiasing remains a separate opt-in capability under development.

T175 adds measured absolute anchored placement, attached fitting/flips and
deferred subtrees with bounded prepaint rounds and stable priority paint.
Committed hit, paint, clip and wheel targeting agree, including nested overlays
and scroll parents. Canvas wrappers transfer typed prepaint results into paint
using existing checked custom-element ownership. Tests cover source placement
quirks, viewport clip escape, explicit masks, depth capacity, exactly-once
callbacks and failed staging preserving prior scene/hit/identity. Existing
custom-element, custom-children and scrolling regressions also pass in all four
focused optimized modes.

The anchored wrapper measures its styled container rather than GPUI's child
union. No native windows, broad performance/accessibility/platform qualification,
or complete window draw-queue/cache parity is claimed. Fixed progress remains
54% overall / 60% Windows, excluding Kit; API coverage is unset.
