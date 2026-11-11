# T119 responsive static overflow/clamp integration

T119 completes the stated bounded static wrapping/truncation/paragraph category
with copied descriptor controls, actual-width native decisions, pixel-free probes
and final styled paragraph paint. TEXT-05 now earns one fixed-baseline point: 52/100 overall, 52/90 Windows
(58% rounded). Full TextStyle/Window facades and broad qualification remain separate; this is not complete GPUI text/API coverage.

Pure tests validate copied 128-byte affix storage/directions, empty/default UTF8
affixes, malformed/control/capacity rejection, forged values, bitmap/editable
exclusion, Frame capture and label-factory reset. Physical-prefix checks retain
the original total while limiting stored lines; 65 LFs can clamp to two rows,
while the ordinary unlimited request keeps its explicit capacity fault.

Actual DirectWrite checks execute a global hard/soft clamp over AB ligatures.
At 19px, a two-row result retains exactly two independently prepared ligature
masks, and a one-row result retains both original glyphs as horizontal overflow
in the final row. Cache keys distinguish the limits. Sixty-six physical blank
source lines yield two visible/40px rows without glyph masks. Hidden physical
styles emit no glyph groups or decoration rectangles. The non-wrapped LF honest
fit guard preserves separately fitting 18px ligatures and uses the flat source
decision only when a physical line fails to fit.

Responsive labels resize 31px to 60px and back, restoring original source text
between truncated results. A non-soft-wrapped LF/limit case checks that final known
width and sibling height agree after the available-budget probe. START/MIDDLE/custom
affixes, explicit line counts,
LF word truncation, blank tails, padding, known zero width and empty output execute.
Empty output retains the original font line box without glyph pixels. Mixed-font
and rich results inherit source affix styles and paint with aligned colors,
backgrounds and decorations. Owned heterogeneous descriptions retain original
bytes/styles/affix after caller mutation. Following siblings use the measured
height. Measurement-only sample trees publish no raster entries.

A later oversized tile fails after earlier limited text has staged, preserving
the committed identity, paint/cache and every prior atlas pixel. An exact clamped
cache hit still rejects an expired source selector present only in hidden lines.
Depth-16 rich overflow/clamp executes under the normal process stack. Native
font/layout references return to baseline.

The expanded offscreen suite adds five cases: narrow/wide restoration against
independent whole-string masks, a hidden LF paragraph after a blank row, wrapped
LF truncation against independent per-line glyphs, and a rich negative-alignment
overflow whose wider affix inherits background/font/strike while the prefix
retains its underline. Expected paint uses standalone masks and authored geometry,
not the final paragraph cache as an oracle. The unchanged half-UNORM8 source-alpha
envelope and 2 RGB/1 alpha code allowances apply.

Expanding one large lexical GPU fixture initially exhausted the normal stack in
native rich canonicalization. A debugger confirmed `0xc00000fd`/`__chkstk` rather
than relying on the ordinary access-violation exit. The fixture now runs baseline
and new overflow cases in sequential noinline scopes/devices, preserving every
comparison without increasing stack limits. This diagnostic is not ASAN evidence.

Verification uses focused typography and portable checks, each checked and
optimized unchecked; `tools/check-wrapped-pixels.ps1` in both modes; and
`tools/check.ps1 -Headless`, including 24 tooling checks, 50 intended compile
failures, checked/unchecked runtime, 79 DirectWrite/951 wgpu ABI facts, 288 wgpu
defaults and final checked builds. GPU evidence: NVIDIA RTX 5090, driver 621.14,
Vulkan backend enum 6; 16 frames/491,520 channel comparisons, zero violations,
maximum ideal error 1/255. No project window, surface/presentation, live clipboard
or input injection is used.

Broad language/bidi, control characters beyond strict LF, grapheme-aware cuts,
wrapped editing, full inherited TextStyle/Window controls, DPI, IME, accessibility,
performance/release and other-platform qualification remain open.
