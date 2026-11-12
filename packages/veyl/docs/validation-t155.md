# T155 fractional shaping

Draft native checked tests passed with an authored 15.5px font. Known m/zero
advances produce a 38.75px line width, 15.5px first caret and 46.5px three-row
height. Original DirectWrite Draw runs report 15.5px em. Mixed calt-on/off runs
produce 23.25px width and 13.95px first caret using the original GSUB fixture.

The retained tests cover neighboring-float cache separation, exact repeat reuse,
isolated scalar widths, wrapped metadata/selection, invalid-size admission and
actual full/cropped/wrapped raster output after caller font release and font-cache
clear. Public Atlas tests cover ordinary/styled/paragraph/wrapped/COLR output and
truncation. A synthetic backend separately covers failed native configuration,
previous-frame promotion and balanced owner cleanup. The complete portable draft
suite passed, including existing ownership regressions.

The expanded checked offscreen comparison passed 133 frames / 4,085,760 channels
with zero mismatches. It adds 15.5px monochrome and COLR cases at four horizontal
phases and three scales. The existing independent SDK position/mask/color oracle
and fixed-format precision interval remain unchanged: maximum ideal distance
2/255, maximum propagated interval span nine codes, no fixed final padding.

B424/B425 record fixture import/counter corrections. B426 replaces a metrics-only
fixture with the actual GSUB font for the feature test; the authored expected
fractional advances remain unchanged. B427 corrects temporary harness relocation.
No product runtime defect was found in these draft tests.

Final integration passed from the 597-input `fractional-text-20261111a` snapshot:
complete native and portable O1 suites, each checked and unchecked, plus both
133-frame GPU runs with zero mismatches. Manifest SHA256:
`4d8a91e7b78bc2f67d4c978d6d2d9ff68fe569df3a6ab97d049eac1095f8cbe5`.
The API ledger generation/check and eight inventory tests passed. The full
tooling and compiler-rejection suites were not rerun. Broad platform, IME,
accessibility and performance qualification remain deferred. Fixed progress
stays 53% overall / 59% Windows; Kit is excluded.
