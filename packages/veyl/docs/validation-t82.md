# T82: measurement readiness and cache scheduling

Executed headlessly on Windows x64, 2026-11-10. Variable measured rows now declare
readiness in checked scopes, retain unfinished size hints and reuse completed
offscreen cache in ALL mode. Full list behavior and the full port remain open.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not prove native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked C3 suites and 33 intended compile-time rejections. Final application/
check binaries are rebuilt with compiler checks enabled.

tests/unit/variable_readiness.c3 covers:

- Scoped default/explicit readiness. False keeps known dimensions with
  measured=false and estimated extent; later selected samples can complete it.
  Fresh provisional pass status remains separate from unknown offscreen extent.
- Current-row-only, provenance, single-shot, post-build, expired frame, App-thread
  and cached-builder guards. Both optimized modes execute ordinary check branches.
- Unchanged unfinished samples retry once per frame without another model revision
  or repeated App invalidation. Zero-height unfinished hints retry and can become
  ready without materializing any row wrappers.
- ALL initially samples 96 rows, then only three visible rows on an unchanged
  frame. Height-only resize samples the expanded viewport. One invalidated
  offscreen item adds one callback and updates full extent.
- Unfinished offscreen ALL rows retry alongside visible rows, then rejoin the
  completed cache when ready. Splice measures inserted rows while retaining
  completed survivors. Width/mode changes and full invalidation refresh the
  incompatible dimensions. Switching from VISIBLE to ALL reuses a completed
  frontier measurement while filling unknown rows.
- A width-reconciliation regression first failed: early not-ready samples left
  final pass metadata provisional even after all final-width samples became ready.
  Per-row latest status and width-pass reset now publish the correct result.
- Painted abort, failed sample/actual builders and contradictory actual readiness
  preserve old model revision, scene/snapshot, request and metadata. Temporary
  App resource counts recover; consistent retry consumes the queued request.

Existing V111/V112/V113, uniform-list, ownership, layout, text/image and input
checks continue to run. No native window, input injection, clipboard access or
GPU presentation occurs. Real IME/accessibility, live list review, broad
correctness/performance and native other-platform qualification remain unrun.

## Scope

Readiness controls hint/completed state, retries and current-pass metadata. A
retained readiness callback facade and provisional logical-anchor/pending-end
settling remain; ordinary clamping/request publication still applies. Follow-tail,
proportional anchors, offscreen focus, undiscovered-frontier input/endpoint policy,
scroll handlers/scrollbar behavior and full retained facade are incomplete.

Models stay capped at 4096 rows and frames at 64 nodes; sample budgets remain 64
for VISIBLE and 8192 for ALL including width retries. Cache reuse is demonstrated
by executed callback counts, not broad performance qualification. Ownership remains
explicit clone/take/release, with no implicit retain, enforced moves or memory-
safety claim.
