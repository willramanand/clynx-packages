# T134 original wrapped geometry evidence

V169 adds WrappedLine.caret with explicit logical affinity, hit_text and
selection_regions. Queries use the original native UTF8 geometry and stored visual
row plan. Row origins and signed alignment offsets agree with retained painting;
selection intersects native rectangles before translation. Public outputs are
copied bounded geometry. No new native ABI or owner type is introduced.

The native probe forwards original HitTestTextPosition/Point/Range calls through a
private vtable shim. Authored m/zero advances provide exact caret, alignment and
selection row oracles. Outside and very large finite hits clamp before integer/
native conversion. Injected position/point/range HRESULT failures must propagate
without changing owners. Font clear preserves those original queries. Clamped
overflow rows, signed alignment, partial ligatures, mixed regular/bold ranges,
supplementary UTF8 boundaries, empty/no-wrap/zero-width and focused RTL visual-row
projection execute. Original native owner/source counts must return to baseline.

Synthetic tests check exact ASCII row/affinity/hit/selection geometry, alignments,
outside/empty/no-wrap/zero/clamp behavior, invalid offsets/enums/nonfinite input,
native-query faults and cross-row 64-region overflow. Open/configure/cluster calls
are disabled/count-checked after original creation. Font clear and original caller
release preserve wrapper geometry; depth16, stale and thread guards execute.

Review found a fractional-row index bug before publication. An independent C3
float32 probe reproduces a point immediately before the painted 3x20.1px boundary
dividing/casting to row 3, which can exceed a three-row plan. B377 records the fix:
compare exact painted row origins. Native/synthetic adjacent-float and final-row
regressions cover the corrected lookup; V169 now states that invariant explicitly.

Focused checked native/portable suites and all 28 tooling tests passed. Final
complete checked/optimized runtime and checked/optimized portable checks passed,
including native/synthetic fractional-row correction regressions. Runtime includes
113 text/Windows and 951 wgpu ABI facts plus 288 descriptor defaults. Optimized
lifetime checks remain enabled.
No shader/GPU raster change or new compiler-rejection fixture; prior T133 offscreen
evidence and registered 56 rejection fixtures remain separately recorded. No
project window, presentation, input injection or clipboard mutation.

Full physical glyph/force-width/styled-color/missing-glyph reporting/Window/editor
services and broad platform/language/DPI/IME/accessibility/performance qualification
remain. TEXT-08 stays unearned at 52/100 overall and 52/90 Windows (58% rounded), Kit
excluded; 57 partial grouped contracts, audited API coverage unset.
