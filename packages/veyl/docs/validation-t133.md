# T133 original retained-layout atlas painting

V168 connects explicit TextLine full/cropped painting and WrappedLine original-plan
painting to the existing monochrome atlas. Original native layouts are borrowed;
owned fallback layouts remain scoped to ordinary atlas calls. Retained wrappers
borrow their stored source snapshot and plan. Cache keys and atomic raster admission
use the existing bounded atlas contracts.

The native probe replaces only the original layout's Draw entry with a forwarding
shim. Full/crop and wrapped bounds/raster must reach that exact original native
object. Independently reopened layouts in a second atlas supply geometry and every
coverage byte for comparison. Cases include metric m/zero text with tracking and
line height, original ligatures, negative bearing, mixed regular/bold runs and all
three row alignments and a half-pixel vertical phase. Cache hits invoke no Draw.
An injected first Draw failure
and a later wrapped-row failure after successful bounds/first-row staging must
leave pixels, copied strings, caches and shelf cursors untouched. Native references
return to baseline. Original source release plus font clear preserves retained
painting; the last original-line owner expires the source. Disabled wrapping, empty original height
and normal depth-16 painting also execute.

The fake backend disables open/configure/cluster queries after line creation.
Retained full/crop/wrapped painting must still succeed without another layout open
or close. It covers exact hits, clear, late raster/row failure, wrapped cache
capacity, invalid crop and stale/thread guards. Fake masks are ownership/flow
evidence only.

Two new offscreen GPU frames paint retained ligature and negative-bearing wrappers
after font-cache clear, comparing against independently rasterized original glyph
masks through the existing clipped Scene path.

Verification completed:

- Focused checked native, final checked/optimized portable, and complete checked/
  optimized manifest runtime passed, including 113 text/Windows and 951 wgpu ABI
  facts, 288 descriptor defaults and normal-depth ownership/typography checks.
- Expanded wrapped GPU: 18 frames / 552,960 channel comparisons per mode.
- Color GPU regression: 14 frames / 430,080 comparisons per mode.
  All four offscreen runs have zero mismatches and maximum ideal error 1/255 on
  RTX 5090, driver 621.14, backend enum 6. No window or presentation.
- All 28 tooling tests and diff whitespace checks passed.

No new owner type, compiler-rejection fixture, shader, project window, presentation,
input injection or clipboard mutation. Registered compiler-rejection count remains
56; previous runs remain separately recorded. Retained style/color, full physical
glyph/row/reporting/Window services and broad platform/language/DPI/IME/accessibility/
performance qualification remain. TEXT-08 stays unearned at 52/100 overall and
52/90 Windows (58% rounded), Kit excluded; 57 partial grouped contracts, audited API
coverage unset.
