# T152 forced-width glyph lines

Focused native and portable O1 runs passed checked and unchecked. They cover
source-rule positions, raw/projected geometry, cache identity, independent retained
lifetimes, the 64-key cache bound, glyph identity exhaustion and atomic late
rollback for line cache, atlas and caller output. Existing glyph snapshot checks
also passed with ordinary stack settings.

Independent offscreen GPU comparisons passed both modes: 109 frames and
3,348,480 compared channels per mode, zero mismatches. The oracle captures its own
native layout and masks and independently applies position and quantization rules.
It does not consume production effective positions or atlas samples. Source lines,
caches and font owners close before painting retained instances.

The oracle models correlated floor/ceil UNORM8 incoming color/alpha bounds and
per-draw attachment conversion, with no fixed final tolerance padding. Maximum
distance from the unquantized ideal was 2/255; maximum propagated interval span
was nine codes. B420 records why an earlier, narrower precision model failed.
This is fixed-format Windows GPU evidence, not broad GPU or performance qualification.

Final focused source membership excludes only the then-unfinished T154 constructor
files. The combined integration snapshot includes those files; its checks passed as recorded below. B418/B422 record mechanical name/fixture corrections. The final planning score after integration is recorded below.

The first combined native run failed its existing depth-16 rich overflow check.
A hidden debugger run identified stack exhaustion (`0xc00000fd`) while paragraph
font selection copied complete FontRuns/TextRuns tables. B423 changes that private
selector to borrow span slices, including paragraph, truncation and color callers.
The regression retains the original depth and default stack. The initial wave
`construct-force-created-20261111a` is failed native evidence; the replacement
snapshot is `construct-force-created-20261111b`. Passing checks from the first
snapshot do not turn its native failure into a pass.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.
