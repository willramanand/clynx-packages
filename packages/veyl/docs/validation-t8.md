# T8: keyed elements and checked phases — 2026-11-09

Executed on Windows x64, C3 0.8.5_1 and wgpu-native v29.0.1.1. This completes
the built-in element lifecycle/identity slice of T5. Broader layout and platform
work remain. No new runtime dependency or renderer ABI was added.

`./tools/check.ps1` passes:

- Existing generator/stub check, 768 ABI facts, 194 descriptor defaults and
  ownership/entity/scene checks; existing negative compile fixtures still reject
  disposable state reads/construction and cross-family GPU handles.
- Runtime phase order, one execution per phase, commit consuming the frame,
  nested-frame/active-close rejection, copied tree and stale frame/node checks.
- Shared caller formatting buffer copied as three exact independent labels;
  comparison against known scene output checks bytes, positions and quad count.
- Keyed sibling reorder, reparenting, omission/reappearance, retired identity and
  aborted unpublished-generation rejection.
- Press following its identity across reorder; matching action at the old position
  cannot steal a click. Cancellation, removal and action replacement reject
  activation; per-element counts remain associated with the key path.
- Fault/normal scope exit discard uncommitted work. Paint overflow cannot commit
  partial output. Later successful frames recover. Commit then tree close inside
  the macro body leaves deferred cleanup safe.
- Depth-first paint/hit order despite out-of-order subtree construction, bounded
  nodes/depth/text, duplicate keys, negative/nonfinite dimensions and nonfinite
  pointer rejection.
- Actual Win32 message-pump regression: queued down+up in one poll retains both
  edges, the next poll clears edges, and capture cancellation clears down without
  synthesizing release/activation. Compiled separately with `/W4 /WX` through
  `build.ps1 -CheckWindow`; the fixture is not linked into the app.
- All C3 runtime checks also pass with compiler safety disabled. The final binary
  is rebuilt with safety enabled. Three real GPU frames present, zero GPU errors.

Native computer-use review observed:

1. Repeated Increment clicks changed counter/local count to 2.
2. Swap moved Reset above Increment; Increment kept local count 2, Reset kept 0.
3. Clicking Increment at its new position changed counter/local count to 3.
4. Clicking moved Reset changed counter to 0 and Reset's local count to 1.
5. Dragging from Increment to outside its target did not activate or notify.
6. Swapping back preserved counts 3 and 1; observer deliveries reached 6.
7. Maximize expanded computed widths; restore preserved readable layout/state.
8. Escape exited. Log: 90 frames, zero GPU errors. Subsequent window inventory
   showed no demo window. Frame count is not a performance measurement.

The first smoke run found a C3 start:length slice used as start:end; neighbouring
label bytes were painted and exhausted the quad buffer. The three-label check
reproduced the fault before correction. A separate native regression reproduced
an older capture-order bug: ReleaseCapture synchronously cleared an unpolled press.
Finishing the normal release state before ReleaseCapture preserves the click.

This slice provides fixed-height columns, labels, simple rectangular hits and
primary pointer actions. It has bounded storage and app-wide invalidation, with
no clipping, scroll, flex/intrinsic layout, custom element trait, shaped text,
keyboard focus/IME, accessibility, ordered input queue, platform parity or
Rust-equivalent safety guarantee. Trees/apps must remain address-stable and outlive
their tokens. Quad slices expire on the next commit/close; epoch checks cannot
protect an escaped raw slice or freed container pointer.
Native poll snapshots still keep only final pointer coordinates and collapse
multiple click sequences; ordering/positions across a poll are not qualified.
