# T110: copied line height and product tracking

Executed 2026-11-11 on Windows x64. Baseline centering and line-decoration placement
follow already pinned GPUI text_system/line.rs and text_system.rs. Apache-2.0
attribution remains. Copied option storage and character tracking are original C3
work; tracking is a product extension, not an upstream GPUI API completion claim.

Checked/optimized unchecked portable tests cover natural defaults, inclusive
height/tracking bounds, signed tracking, NaN/infinity rejection before native/empty
publication, explicit empty line height, copied Frame options and rejection of
invalid or unsupported bitmap-label settings.

Actual DirectWrite uses the original rectangle font. At 20px, natural/40px/8px
line boxes retain exactly **71,400 total coverage units** and the same advance;
glyphs are shifted, not rescaled or lost outside a short line box. Native line
spacing getters confirm uniform mode, height 40px and centered baseline 26px.
Caret/selection height and hit Y normalize to that line box because native
glyph hit metrics retain natural font height. Both tall and short cases execute.

Positive 3px tracking changes AB from 24px to 30px and its first caret to 15px;
−2px gives 20px advance. A −20px setting clamps advances to zero. Fractional
40.5px height/0.5px tracking retains 25px advance and a 12.5px first caret.
An actual character-spacing getter confirms zero leading/minimum, requested
trailing spacing and full UTF16 range, including a supplementary UTF8 scalar.
This is conversion/spacing evidence, not emoji or language qualification.

Monochrome/font-run/rich prepare, crops, measure and geometry all retain options.
Mono and rich cache entries distinguish both fields and exactly reuse repeats.
Styled underline/strike under added leading use natural ascent/descent, with
known Y anchors 28.472px/17px at a 40px line box. A valid height that lacks atlas
padding headroom rejects without metadata changes. Production committed fields
use tracked caret/hit and requested height; invalid option frames preserve prior
identity/caret. All actual native reference counters return to baseline.

Fake private COM tables exercise failed optional interface queries with null and
nonnull outputs, character-spacing failure and line-height setter failure.
Every partial interface reference releases. Height-only, malformed, empty-tracking
and natural options avoid unnecessary optional-interface calls. This failure
evidence is separate from actual native spacing/raster execution.

Independent pinned SDK C/C3 verification grows to **66 facts**, adding uniform
spacing enum, layout1 IID and FLOAT size. Set/get line spacing and character
spacing slots regenerate from unchanged pinned headers. No new native dependency.

Checked and unchecked GPU suites pass **59 frames / 1,782,144 channel comparisons**,
zero envelope violations. Four added frames cover tall/short line boxes, positive/
negative tracking and actual rich background/glyph/decoration output. Production
draw/upload uses CPU atlas coverage as the pixel reference. NVIDIA GeForce RTX
5090, driver 621.14, Vulkan enum 6. T103's source-alpha UNORM8 half-step envelope
and 2 RGB/1 alpha output-code allowances remain; maximum ideal dark-RGB error is
6/255, not a blanket six-code tolerance. No window/surface/presentation/input
injection occurs.

Full headless checks pass 14 tooling tests, 50 intended compile-time rejections,
66 DirectWrite/951 wgpu ABI facts, 288 wgpu initializer defaults, checked/unchecked
runtime suites and final checked builds. Final fractional/UTF16/crop/rich geometry
assertions also pass the focused checked/unchecked typography tool.

Planning estimates stay **50% overall / 56% Windows**, Kit excluded. TEXT-06
advances but remains partial for remaining decoration/typography controls. The
tracking extension adds no score. API coverage stays unset. Broad platform,
performance, language, visual, IME and accessibility qualification is unrun.
