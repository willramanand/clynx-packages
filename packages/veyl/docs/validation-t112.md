# T112: shaped-cluster wrap planning foundation

Executed 2026-11-11 on Windows x64. This milestone implements the shared planner
and copied native geometry, not responsive wrapped painting or truncation.

The private service builds ICU segmenter 2.3.0 with the exact non-complex-script,
compiled-data configuration from pinned GPUI. All 31 locked registry versions
and archive checksums match the upstream workspace lock; 28 packages are selected
by this release build. Exact license/notice bytes and their hashes are retained.
Normal builds execute locked/offline; first cache population required an explicit
project-local bootstrap. The generated release DLL is 167,936 bytes in this local
build; this artifact size is not startup, memory, distribution or performance
qualification.

Checked and optimized unchecked portable/native typography tests execute actual
ICU breaks for words, NBSP, word joiner, combining text, emoji ZWJ, CJK and hard
breaks, with exact byte offsets and empty/inclusive 2048-byte cases. Invalid UTF8,
pointer/capacity rejection and private output/count preservation execute. Copied
synthetic cluster fixtures verify last-word opportunities, emergency wrapping,
zero/exact width, oversized combined clusters with interior ICU opportunities,
visual RTL ordering, empty rows, explicit clamp and inclusive 64-row capacity.
Needing 65 rows without a clamp rejects. Forged counts, coverage, visual indices,
width/limit values and nonfinite geometry reject before planning.

An original reproducible GSUB type-4 font maps AB to one 900-unit ligature.
Actual DirectWrite at 20px returns two 18px/two-byte clusters for ABAB; explicit
liga=0 returns four 12px/one-byte clusters. Wrap boundaries preserve those actual
shapes. Native supplementary UTF16 converts to exact UTF8 source coverage;
mixed feature ranges, rich color boundaries, height and tracking share existing
whole-line configuration. Empty layouts copy no clusters. Geometry snapshots
preserve atlas pixels/cache/placement, remain usable after source release and
reject stale sources on fresh admission. Native references return to baseline.

Private fake-query failures exercise native error/count overflow, zero lengths,
UTF16 coverage mismatch and first/later hit-test failure. None publish caller
cluster data or counts. Thread rejection remains enabled in optimized unchecked
execution. Independent SDK/C3 comparisons grow from 66 to **71 DirectWrite
facts**, including cluster size, length/flag offsets and separately materialized
can-wrap/RTL bit masks. The generated method slot comes from the unchanged pinned
Windows SDK headers.

The full headless suite passes **17 tooling tests**, 50 intended compile-time
rejections, checked/unchecked runtime checks, 71 DirectWrite/951 wgpu facts,
288 wgpu initializer defaults and final checked builds. Final additional
native failure-path tests pass both checked and unchecked typography runs;
portable checks also pass both modes. No new GPU path changed or ran for T112;
the previous T111 63-frame GPU evidence remains scoped to T111. No window,
surface, presentation, real clipboard operation or input injection ran.

The planner adapts selected pinned GPUI rules over copied clusters; its geometry
is not the entire upstream per-glyph layout and does not establish full bidi,
fallback, shaping, language or pixel equivalence. Responsive measurement/painting,
hard-line paragraphs, wrapped editor geometry, start/end/middle/custom-affix
truncation, other platforms and broad IME/accessibility/performance qualification
remain. **TEXT-05 stays unearned: 51% overall / 57% Windows (51/90)**, Kit excluded.
Audited exported API coverage remains unset.
