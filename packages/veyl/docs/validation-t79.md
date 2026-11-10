# T79: variable-height measurement index

Executed headlessly on Windows x64, 2026-11-10. Adds the portable owned height
cache and edit/index operations needed before variable-height frame integration.
It does not render variable-height lists or complete the full port.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. Neither links the project's native window,
DirectWrite or wgpu backend; neither establishes native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five Python tooling
tests, fake native adapters, actual DirectWrite/WIC CPU checks, optimized
checked/unchecked C3 suites and 33 intended compile-time rejections, including
the new owned list resource copy rejection. Final application/check binaries
are rebuilt with compiler checks enabled.

tests/unit/list_index.c3 and the test-only same-module generation fixture cover:

- Copied actual/provisional measurements, uniform hints and range/all invalidation.
  Unknown, hinted, measured and known zero-height rows stay distinct. Uniform
  hints preserve existing known sizes rather than overwriting true zero heights.
- Total/range/prefix aggregates and half-open indexed lookup, exact row boundaries,
  skipped zero-height rows, fractional item positions and the count end sentinel.
  Empty and all-zero models have explicit checks.
- Stable surviving IDs and cached dimensions after insert/remove/replacement;
  reset replaces all IDs and deletion cannot revive them. Full 4096-row capacity
  and last-row lookup execute.
- 240 deterministic mixed splices compared with a separately maintained linear
  size array. Every prefix and positive-row midpoint, a non-prefix range and total
  count/height/width/measurement summary are compared after each edit.
- Invalid later batch dimensions, negative/nonfinite values, invalid ranges,
  count overflow, insufficient caller output and empty edit ranges. Failed/no-op
  edits leave revision, identity and App redraw unchanged; successful edits dirty
  the App.
- Model-local serial and revision exhaustion injected through test-only access to
  private counters. The final ID is issued once; further allocation cannot wrap;
  deletion/empty reset remain available after serial exhaustion.
- Explicit clone versus alias, take, weak upgrades, final release, slot reuse,
  moved/foreign registry, App identity/thread guards and resource-registry capacity.
  These checks execute in both optimized safety modes.
- Double positions beyond float offset precision, representable fractional heights
  after a large prefix and subnormal float heights. A 2^53/2.5 regression first
  failed: magnitude-only admission allowed fractional height rounding. The final
  binary-quantum guard rejects that candidate and retains the old model. The
  pinned double.nexthigher helper has a compilation typo; local positive-double
  bit conversion supplies spacing without modifying the toolchain.

Existing ownership, layout, uniform-list, decoration, scroll-strategy, text/image
and input checks continue to run. No native window, input injection, clipboard
access or GPU presentation occurs. Real IME/accessibility, live list behavior,
broad correctness/performance and native other-platform qualification remain unrun.

## Scope

The model is capped at 4096 rows. A private fixed segment tree supplies logarithmic
queries; edits copy/rebuild bounded value storage before one publication. This is
not a performance qualification. Row IDs are local identifiers, not authority.
Explicit owner/weak operations retain the project's main-thread lifetime checks.
No implicit retain, compiler-enforced moves or memory-safety claim follows.

The model deliberately has no viewport or scrolling side effects beyond App
invalidation. Variable-row frame materialization, measured-size scheduling and
width invalidation, logical anchors, alignment, follow-tail, focused-item retention,
scrollbars and upstream list facade behavior remain. Float render/scroll precision
needs separate admission when this index is connected to frames.
