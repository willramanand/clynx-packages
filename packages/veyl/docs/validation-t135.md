# T135 retained shaped glyphs and physical fonts

V170 exposes chunked copied runs/glyphs and weak line-scoped physical-font views
from the original retained layout. Lazy native Draw capture stages bounded actual
Face3 references, actual em sizes/visual positions/UTF8 cluster provenance and
physical metrics/family/color-font metadata before publication. Failed Draw,
ignored callback errors, malformed data and capacity overflow discard staged data;
the original line remains usable and retryable. Raw native ABI remains private.

Focused native evidence covers authored m/zero glyph IDs/advances/design metrics,
mixed regular/bold ranges, ligatures, actual sparse fallback faces, supplementary
UTF8, source lifetime after clear, chunk guards and weak/foreign/stale font views.
An independent callback observes original native glyph data. A focused RTL oracle
replays copied public glyph IDs/origins on retained actual faces and compares all
32,768 coverage bytes with the original native run. Temporary oracle face pointers
receive explicit AddRef/release; final native references return to baseline.

The synthetic backend checks lazy failure/retry/full cleanup, no reopen, exact
256-run boundaries, Unicode chunk indices, design scaling, invalid copied data,
per-selected-face glyph bounds/one metadata lookup, atomic chunk/family copies,
source release before first capture, clone/alias/take/weak/clear/thread/foreign and
stale lifetime checks. Focused checked/unchecked tests passed. The focused native
suite passed with 114 SDK facts. The final 531-input frozen wave
`displays-integrated-20261111a` passed complete Windows runtime and portable core
checks in both checked and optimized modes. The preceding glyph/context/focus
wave also passed checked/optimized offscreen color and wrapped-text comparisons:
14 frames/430,080 channels and 18 frames/552,960 channels per mode respectively,
zero mismatches and maximum ideal error 1/255.

This does not implement per-glyph color-image classification, positioned/forced
raster, missing-glyph reporting or complete Window text integration. Broad text/
language/DPI/IME/accessibility/performance/other-platform qualification remains.
The registered rejection count remains 56 for this feature; the new AppContext
rejection is separately recorded. Fixed planning score remains 52/100 overall and
52/90 Windows (58% rounded), Kit excluded; API coverage remains unset.
