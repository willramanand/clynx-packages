# T78: flipped uniform viewport lifecycle

Executed headlessly on Windows x64, 2026-11-10. Flipped lists now seed their
initial viewport at the physical maximum and reflect direction changes from
committed layout history. The full port and list facade remain incomplete.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Final application/check binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_flip.c3 executes:

- Initial flipped physical maximum with logical beginning visible, including
  visible indices and actual row hit geometry. A first painted abort leaves
  history unknown and cannot revive its candidate decoration authority.
- Direction changes between offsets 45 and 1855 for a 2000-pixel model/100-pixel
  viewport. The same logical span, row IDs, focus and horizontal offset remain;
  decoration context observes the reflected range. Live input updates reflection
  while the logical direction getter remains usable with stale world geometry.
- Simultaneous count/height/viewport changes use old committed dimensions, then
  clamp to the fresh range. A subsequent transition uses the newly committed
  measurement. A smaller fresh model also clamps the reflected value correctly.
- Physical offsets/endpoints, vertical anchors and typed logical strategies take
  precedence over the seed. Horizontal anchors preserve reflected y. Decoration
  reveal preserves it through incremental prepaint, and future indices can wait
  while direction commits, then resolve after growth.
- Painted abort, failed measured/actual/decorative builders and visible-capacity
  failure preserve old history/offset and pending requests. Temporary App resource
  counts recover; valid retries apply reflection once from the old dimensions.
- Omission and same-tree/new-tree rebind preserve independent history. Regular
  binding replaces current geometry while retaining uniform history; later
  reflection uses its current base offset and last uniform dimensions. History
  getter rejects retired leases and wrong App thread.
- Empty commit records direction, and same-direction population/growth/resize does
  not invent tail following. An explicit logical request can follow the new content.
- Eight million 1.25-pixel rows with a 3.25-pixel viewport and fractional origin.
  The float maximum rounds down to 9999996; reflection yields 0.75 using exact
  stored dimensions, preserving partial edge rows, nearby hit geometry and a
  representable inverse round trip.

Existing flipped physical-order fixtures now queue a physical top request when
that is their intended viewport. All ownership, strategy, decoration, measurement,
layout, text/image and input suites continue to run. No interactive windows,
real input injection, clipboard access or GPU presentation occurs. Real IME/
accessibility, live scrolling, broad correctness/performance and native
other-platform qualification remain unrun.

## Scope

Uniform planning reads handle-owned committed direction/content/viewport history
and the live keyed offset. Initial flipped placement or reflection precedes queued
requests. The resulting candidate is reused by later prepaint passes; history and
snapshot/request consumption publish only at commit. The getter exposes the last
committed uniform direction without depending on current world geometry.

Empty commits count as history. Same-direction changes retain/clamp physical
offset, with no automatic tail-following. The existing frame budgets and float
offset precision limits apply. Retained handle facades, variable-height lists and
complete upstream/platform qualification remain.
