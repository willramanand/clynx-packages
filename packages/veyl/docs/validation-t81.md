# T81: unknown variable-height discovery

Executed headlessly on Windows x64, 2026-11-10. Measured variable lists now start
from unknown rows, discover logical viewports/targets/end ranges and optionally
measure the full bounded model. The full list facade and full port remain open.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not prove native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked C3 suites and 33 intended compile-time rejections. Final application/
check binaries are rebuilt with compiler checks enabled.

tests/unit/variable_discovery.c3 covers:

- A thousand unknown rows: four samples discover three visible rows and a positive
  frontier; 996 remain unknown. Actual bounds/hits agree, unknown bounds reject,
  and estimated extent/known-height metadata remain explicit. Scrolling reaches
  the known frontier, then the next frame discovers another real row.
- A logical jump to item 500 samples that viewport directly, preserving unknown
  preceding rows. The INDEX regression first failed because it shared the default
  early return; the dedicated logical goal fixes request handling.
- End backward fill, centered targets, near-start center clamping with additional
  trailing coverage, physical prefix discovery, future targets and inserted unknown
  rows without caller-provided hints.
- Painted abort, failed sample and failed actual builder preserve model revision,
  original unknown count, scene/snapshot and pending requests. Temporary App
  resource counts recover; retry publishes one revision with the frame.
- Explicit ALL mode measures every row, reconciles natural width changes and
  reports complete measured extent. A 96-row case exceeds the default visible
  sample budget while keeping actual materialization within frame bounds.
- A distant physical prefix that exceeds the visible sample budget rejects
  atomically. Actual zero-height rows become known without fabricated hints;
  Infer content bootstraps to the available viewport. A zero viewport skips
  sampling and retains the request until a valid viewport returns.
- Nearest reveal of a previously known target across 500 inserted unknown rows.
  The regression first failed because collapsed unknown heights implied false
  visibility. Fresh target sampling and known intervening-height checks fix it.
  Fresh oversized nearest targets align at the start.
- A small keyed marker inside a tall discovered row. The regression first failed
  because final discovery dropped adjacent materialization; retaining keyed
  neighbors makes exact centering agree with final hit geometry.

Existing V111/V112 index/frame checks and uniform-list, ownership, layout,
text/image and input checks continue to run. Guards remain ordinary branches in
both optimized safety modes. No native window, input injection, clipboard access
or GPU presentation occurs. Real IME/accessibility, live list review, broad
correctness/performance and native other-platform qualification remain unrun.

## Scope

Models remain capped at 4096 rows and actual frames at 64 nodes. VISIBLE permits
64 sample calls; ALL permits 8192 including width retries. Work can reject before
publication. ALL currently samples every item each frame; cached scheduling and
readiness callbacks remain. Cached-only builders still require known sizes.

Unvisited rows retain unknown status and no invented height. A partial model's
numeric scroll range uses currently known heights; physical input clamps/residuals
follow that range. Exact undiscovered-frontier input/endpoint policy remains.
Geometry across unknown gaps rejects, while the contiguous rendered interval has
usable relative bounds. Complete measurements are needed for a full measured
pixel range. Public offsets remain floats with existing precision admission.

Proportional remeasurement anchors, bottom alignment/follow-tail, offscreen focus,
scroll handlers/scrollbar behavior and full retained facade remain. Explicit
ownership does not imply implicit retain, compiler-enforced moves or memory safety.
