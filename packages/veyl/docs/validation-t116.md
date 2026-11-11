# T116: hard-line paragraphs and bounded staging

Executed 2026-11-11 on Windows x64. Selected LF splitting/style-run consumption
follows pinned GPUI text_system.rs `shape_text`; existing attribution remains.
Copied source spans, flattened mask staging and static Frame integration are
original C3 code.

Portable checks cover exact leading/consecutive/trailing/empty line offsets,
strict UTF8/control scope, 64/65 physical-line capacity and scalar-safe font/style
clipping. Source lengths include LF bytes while native line ranges exclude them.
An explicitly synthetic provider fails on a later hard line after earlier line
pixels stage, preserving every destination pixel and all metadata. Success,
exact cache reuse, pixel-free measurement, wrap keys, cache capacity and reset
execute. These provider checks are not native raster evidence.

Actual DirectWrite checks run both checked and optimized unchecked. `AB\n\nABAB\n`
at 19px width has four physical/five visual rows and a 100px box with explicit
20px line height. Its flattened mask has **171,360 coverage units**, exactly three
independently prepared AB ligatures, with blank rows matching zero. Original UTF8
source starts and row positions are retained. Disabling soft wrapping gives four
rows and preserves a 36px line advance with a −17px END offset. Distinct font-file
spans crossing LF preserve 12px/18px glyphs in one mask. Sixty-four blank rows keep
1280px logical height without allocating an oversized bitmap. LF-only rich styles
consume source bytes but create no glyph layers; other colors/decorations map to
their physical lines.

At 25.5px line height, `A\nB\nA` preserves 0/25.5/51px row origins and a 76.5px
logical box. Every pixel of its flattened mask matches an independent direct
native glyph draw at those global fractional positions. Cache hits still reject
stale source owners. Native line/font/analysis references balance.

Static labels detect LF and resize from four 20px rows at 19px width to three at
40px, retaining keyed identity, following-sibling flow and blank-line hit bounds.
Erased descriptions retain original LF text/styles after caller mutation. A
failed over-capacity Frame preserves committed identity, paint and atlas cache.
Measurement-only paragraph trees compute height without publishing raster data.

The new nested rich Frame regression exposed normal-stack exhaustion from large
shaped snapshot copies. Wrapping now validates in place and uses explicitly freed
heap scratch for internal snapshots. A maximum-depth follow-up exposed large text
result locals in each recursive finisher; an intentional non-inlined text helper
keeps them outside traversal recursion. The full depth-16 rich paragraph now runs
under normal checked/unchecked stack limits. An ASAN diagnostic build was canceled
after the ordinary native trace identified the cause; no ASAN qualification is
claimed.

Actual offscreen GPU checks pass both modes: **11 frames / 337,920 channel
comparisons**, zero envelope violations and maximum ideal error **1/255** per run.
New cases cover a blank middle hard line, fractional physical-line phase against
direct native reference draws, and END-aligned rich paragraphs with independent
glyph masks/backgrounds/strike/analytic-wave references. NVIDIA GeForce RTX 5090,
driver 621.14, Vulkan enum 6. Existing half-UNORM8 source-alpha and 2 RGB/1 alpha
output-code allowances remain unchanged. No project window, surface, presentation,
input injection or real clipboard operation ran.

Full headless checks pass **21 tooling tests**, 50 intended compile-time rejections,
checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts, 288 wgpu default
fields and final checked builds. Focused typography and portable checks pass both
modes. No new dependency, SDK structure, renderer packet or shader is added.

Truncation, CR/tab/other paragraph controls, wrapped editing, full TextStyle defaults
and broad language/bidi/DPI/IME/accessibility/performance/other-platform/release
qualification remain. **TEXT-05 stays unearned: 51% overall / 57% Windows (51/90)**,
Kit excluded; audited exported API coverage remains unset.
