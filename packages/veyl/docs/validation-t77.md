# T77: uniform-list vertical scroll strategies

Executed headlessly on Windows x64, 2026-11-10. Owned scroll handles now queue a
typed uniform-only vertical strategy with strict/non-strict behavior and row
offsets. This extends the existing generic reveal and uniform-list pipeline;
the full port and list facade remain incomplete.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Final application/check binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_scroll.c3 executes:

- All four strategies against an already visible target in strict and non-strict
  modes. Top/center/bottom strict positions differ while non-strict requests keep
  the current eligible position; strict nearest retains an eligible target.
- Top/center row offsets, nearest edge selection, the pinned bottom placement and
  leading-offset eligibility behavior, zero/end clamps, a million-row model and
  uint::max row offset using bounded final positions.
- Flipped logical-to-physical target mapping with actual clipped row hit geometry.
  Oversized nearest follows leading-then-trailing selection, separately from
  generic reveal's existing oversized-start behavior.
- Every policy preserves a valid horizontal offset. Decoration context and a
  subsequent incremental prepaint observe the same resolved vertical position.
- A queued row offset uses newly measured height 30 instead of committed height
  20. Failed actual row construction and painted abort retain the old measurement,
  offset and pending policy; commit publishes the new height and position together.
- Visible-capacity failure preserves the queued policy and old model geometry;
  a valid retry applies the original strategy. Input between queue and render is
  read from the current keyed offset, so a non-strict request does not undo it.
- Prebind empty/missing future targets remain pending until count grows, then
  clamp/apply. Later generic offsets replace uniform requests and vice versa,
  without applying overwritten uncommitted coordinates.
- Aborted regular binding retains a prebind request; committed regular binding
  consumes it with NOT_UNIFORM_LIST. Already bound mismatch, forged strategy,
  wrong App thread, exhausted revision, active frame and retired copied lease
  reject without replacing the valid pending request. A retained owner applies
  that request after guard failures.

Existing lifetime, measurement, decoration, layout, input and text/image suites
also execute. No interactive window/input injection, clipboard access or GPU
presentation occurs. Live scrolling, real IME/accessibility, broad performance/
correctness and native other-platform qualification remain unrun.

## Scope

UniformScrollOptions selects nearest/top/center/bottom with an optional strict
flag and row offset. A separate request kind preserves generic two-axis reveal
semantics. Uniform planning evaluates the policy using current keyed position,
fresh measured height and logical-to-physical mapping. Double arithmetic feeds
the existing finite range clamp; no horizontal movement is requested.

Eligibility and placement follow the pinned algorithm, including its leading
row-offset threshold and bottom target without an offset subtraction. The C3
future-index wait contract is retained. Queue/binding diagnostics and commit-only
consumption reuse explicit scroll leases and frame pins. Actual content remains
subject to the existing frame budgets and float-offset precision limits.
Retained handle facade, flipped viewport transition policy, variable-height lists
and complete upstream parity remain.
