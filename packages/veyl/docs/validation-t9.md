# T9: clipping and nested vertical scroll — 2026-11-09

Executed on Windows x64, C3 0.8.5_1 and wgpu-native v29.0.1.1. This completes
the T5 overflow slice. The GPU ABI, shader and quad-slice renderer interface remain
unchanged. The private native input snapshot grows from 32 to 44 bytes for wheel
delta/coordinates; C/C3 size/offset facts are checked before renderer startup.

`./tools/check.ps1` passes:

- Existing binding drift/stub, 768 ABI facts, 194 defaults, ownership/entity/element
  regressions and negative compile checks.
- Scoped nested clip intersection/restoration, including regular and fault exits;
  cropped geometry and flat-scene hit bounds match. Thousands of invisible quads
  do not consume capacity. Empty geometry still rejects invalid dimensions.
- Root/ancestor clipping of partial backgrounds and bitmap pixels; hidden children
  have no hits. Every emitted quad remains inside the applicable viewport/clip.
- Measured range, keyed offset retention, top/bottom signed residual, translated
  partial-row hit geometry, aborted shrink preserving state/output, committed
  shrink clamping and identity retirement resetting state.
- Nested inner-first routing, boundary residual to parents, routing outside inner
  viewports and fully clipped scroll regions being skipped.
- Consumed scroll cancels a held press. Stale geometry cannot activate a pointer
  or be queried/routed until the next successful frame. Active-frame scroll and
  nonfinite input reject explicitly.
- A large-offset regression reproduces float quantization reversing residual
  into an ancestor. Bounding charged input prevents the opposite-direction move.
- Actual Win32 message-pump checks preserve click/capture behavior and verify
  fractional/signed wheel accumulation, screen-to-client position and poll reset.
- All C3 checks pass with compiler safety disabled; the final binary is rebuilt
  with safety enabled. Three real GPU frames present with zero GPU errors.

The earlier paint-capacity fixture now uses a sufficiently wide viewport to keep
its geometry visible: correctly culled content should not overflow quad capacity.

Native computer-use review observed:

1. Initial list rows were clipped by the outer content viewport.
2. Wheel over the inner list moved rows while the outer heading stayed fixed.
3. Clicking visible row 3 updated selection and delivered one entity notification;
   rebuilding preserved the inner offset.
4. Wheel outside the list moved the outer panel.
5. A large inner wheel movement reached row 12, then bubbled residual into the
   outer panel. Logged accepted input 288 pixels, remaining 192.
6. Row 12 selected correctly and survived reverse scrolling. Reverse routing
   accepted -384 pixels and returned -96 at the top boundary.
7. Clicking the clipped area below the list did not change selection or notify.
8. Escape exited. Log: 80 frames, zero GPU errors. Subsequent window inventory
   showed no demo window. Frame count is not a performance measurement.

The native review preceded the final numeric rounding correction; its ordinary
scrolling behavior is unchanged and the final safe/unchecked suite includes that
correction. No broad platform, performance or accessibility qualification is claimed.

Current limitations: fixed-height columns, direct-child extents, float positions,
rectangular clips for solid/bitmap quads, app-wide invalidation and a fixed
48-pixel/detent demo sensitivity. No scrollbars, horizontal scrolling, inertia,
virtualization, transformed/rounded GPU masks, textured UV clipping, shaped text,
focus/IME or platform parity. Wheel/primary input still uses coalesced snapshots;
multiple targets/edge positions within a poll are not ordered. Container lifetime
and borrowed-quad preconditions remain as documented in the API design.
