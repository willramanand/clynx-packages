# T127 independent wrapped original lines

WrappedLine explicitly owns an original TextLine and copied original-cluster row
plan. Checked width/clamp metadata follows source min-width and row-count size.
See [API, limits and differences](wrapped-lines.md).

Actual original m/zero shaping produces one no-wrap/wide row, three 22px/zero-width
rows and a two-row clamp whose final row retains remaining 30px overflow. Copied
intrinsic width can be narrower than actual ink. Fractional 20.5px row sizing
produces 61.5px. Every wrapper resolves to the exact original retained native
resource with unchanged tracked native owners: no shaping reopens. Original GSUB
AB ligatures stay complete at 10px width. Empty input remains one empty row.

65 native clusters at width 1 fail the 64-row bound without publishing a wrapper
or changing native owners. An explicit 64-row clamp succeeds, preserving the
original. Caller source owners and font IDs release while the wrapper still
supplies original geometry; parent registry close observes the child pins.
Final release expires the wrapper weak identity and returns every tracked native
owner to baseline.

The fake backend separately verifies copied options/plan/source and original
metadata, source clipped-width versus overflowing row width, explicit alias/
clone/take/weak semantics, thread/foreign/moved/closed guards and atomic service
close. All 64 wrapper objects and 256 wrapper leases are exercised. Filling the
separate child-line lease pool also rejects wrapper construction and unwrapped
clone queries while independent wrapper cloning remains available. Every failure
releases staged ownership; all widths/plans use one original backend layout,
which closes once. These synthetic checks are not native fidelity/performance.

Focused native/portable suites and complete manifest runtime entries passed in
checked and optimized unchecked builds, including 112 text/Windows / 951 wgpu ABI
facts and 288 defaults. All 27 tooling tests passed. The new WrappedLine generic
entity-read rejection passed independently and is registered as fixture 54.
Prior complete 51-fixture and isolated 52/53 rejection evidence remain separately
recorded; no full 54-fixture rerun is inferred.

No ABI/shader/raster/dependency change or new GPU evidence. No project window,
presentation, clipboard mutation or input injection is used. Wrapped frame cache,
full row/paint/glyph/provider/generation/reporting/Window services and broad
language/DPI/IME/accessibility/performance/non-Windows qualification remain.
TEXT-08 stays unearned: 52/100 overall, 52/90 Windows (58% rounded), Kit excluded.
The 57 grouped contracts remain partial; audited API coverage is unset.
