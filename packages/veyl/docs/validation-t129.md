# T129 immutable font collections and typed source ownership

FontSet combines files through a private native font set, with explicit file pins
and weak collection selectors. A read-only installed collection uses the same
copied enum/select interface. SourcePin integrates file/set ownership throughout
existing text paths. See [API, limits and C3 policies](font-sets.md).

Actual native checks combine five original files into four families. Regular and
bold files share one family; requested 400/700 weights select actual 12/18px glyph
advances. Aggregate bold masks and raster geometry match independent selection
of the original bold file byte for byte. Mixed retained ranges give 30px AB and
12px first caret; a MetricFont aggregate selector paints the normal responsive
m0m Frame. Equivalent independently owned sets retain distinct cache IDs.

The new original bold fixture independently encodes OS/2 weight 700/selection
32, head bold style, Bold family subnames and 900-unit advances. Table/name/whole
checksum/reproduction tooling checks it. All previous fixtures reproduce unchanged.
No external font is redistributed.

Native installed-family discovery is read-only and its SystemUIFont alias produces
actual metrics. Aggregate OnlyA/OnlyB coverage maps keep primary missing-glyph
diagnostics separate from the actual 30px fallback line. Every caller file/set/
policy owner can release and font IDs can clear while a retained aggregate line
keeps the final B geometry/source files live. Final line release expires collection,
policy and constituent weak identities; tracked native owners return to baseline.

A private failure probe successfully appends the first actual native set, then
injects a second collection-query failure. Partial factory/builder/set references
and staged file pins must return to baseline. The fake backend separately covers
empty/system/copied enumeration, file versus set identity, equivalent independent
sets, alias/clone/take/weak, constituent/metric/fallback pins, thread/foreign/moved/
closed guards, late source-pin failure and native-success/object/lease exhaustion.
Every admitted or rejected synthetic collection closes once.

Verification completed in checked and optimized unchecked builds:

- Focused native and portable suites, including actual native partial-append
  failure and complete existing ownership/typeface regressions.
- Complete manifest runtime entries: 113 text/Windows / 951 wgpu ABI facts,
  288 wgpu defaults and normal-stack deep typography checks.
- Color offscreen GPU: 14 frames / 430,080 channel comparisons per mode.
- Wrapped offscreen GPU: 16 frames / 491,520 channel comparisons per mode.
  Both suites have zero mismatches and maximum ideal error 1/255 on the RTX 5090,
  driver 621.14, backend enum 6; no window or presentation.
- All 28 tooling tests, original fixture reproduction and SDK slot checks.

The FontSet entity-read rejection passed independently and is registered as
fixture 55. Prior compiler-rejection runs remain separately recorded; no full
55-fixture rerun is inferred.

No shader change or project window/presentation/input injection/clipboard mutation.
Global mutable font providers/add-fonts generation, force-width/full row/glyph/
paint/reporting/Window and broad language/DPI/IME/accessibility/performance/other
platform qualification remain. TEXT-08 stays unearned: 52/100 overall, 52/90 Windows
(58% rounded), Kit excluded. The 57 grouped contracts remain partial; API coverage
is unset.
