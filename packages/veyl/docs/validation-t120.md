# T120 selected native COLR text

This increment adds explicit static COLR v0 text with palette/current-foreground
layers and ordinary outline fallback. It keeps the existing grayscale texture
and default grayscale label path. Copied responsive mono/font-run/rich labels
share LF, wrapping, alignment, line height, tracking, overflow and clamp controls.
See [API and deliberate source differences](color-glyphs.md).

The original generated color font contains authored A and AB ligature outlines,
three ordered components per color base glyph, two CPAL palettes with alpha,
and a current-foreground component. Its structure, component extents and checksum
are independently checked. Actual native glyph masks match direct authored
component glyph draws exactly. Cropped atlas planes also match independent
custom native Draw calls at aligned global origins and fractional line heights;
the oracle bypasses COLR enumeration and atlas cropping. DirectWrite's actual
snapped baseline, rather than an assumed metric baseline, supplies placement.

Native discovery checks both palettes, linear conversion, current foreground,
ordinary glyphs in mixed runs, undersized output atomicity and native cleanup.
The independent C++ probe now verifies 99 DirectWrite facts, including selected
color structures, offsets, formats and interface identities. Private generated
slots remain tied to pinned SDK header hashes.

A real DirectWrite failure exposed that outer Draw can return success after a
renderer callback fails. All native whole/row/bounds/color completion now checks
the first callback error independently. An actual two-effect draw deliberately
fails its second native glyph analysis after the first private mask exists;
whole/row raster and bounds reject the result. Bounds and color metadata/count
retain caller sentinels. Scoped objects return to baseline.

The deterministic fake provider separately fails a later layer after earlier
mask staging. Every old atlas byte, source count, placement and identity remains
unchanged. It checks exact cache hits, palette capacity, copied snapshots,
forged/foreign/moved/reset handles and ordered background/glyph/decoration alpha.
These fake-provider checks establish publication/lifetime behavior, not native
font or GPU qualification.

Actual native cache checks include fresh-source admission before hits, continued
use of admitted pixels after source release, epoch expiry, exact source geometry
and palette identity. Frames exercise resize, original ligatures, global limits,
overflow, separate-file color/ordinary font spans, copied rich erased elements,
measurement-only trees and later 64-layer capacity failure. Committed identity,
color handles, quads and every prior atlas pixel survive the failed Frame.
Depth-16 rich color paragraphs retain fractional height under the normal process
stack. Debugger-confirmed stack exhaustion during development was corrected by
splitting large request branches and sharing the pixel-free color row planner;
no increased stack limit or ASAN qualification is claimed.

The separate offscreen suite compares ordered native color output against direct
authored component glyphs, authored palette bytes and independent linear
compositing intervals. Cases cover two palettes, current foreground, ordinary
mixed glyphs, distinct color/ordinary font files, per-paint opacity, START/CENTER/
negative END placement, clip, wrapping, LF/blank rows, fractional and half-pixel
baseline phases, clamped overflow, exact source-truncated AA output, and rich
background/underline/strike paint. The reference does not read final color-cache
pixels as expected output. The half-UNORM8 source-alpha interval is propagated
through each ordered layer; output allowances remain 2 RGB / 1 alpha code.

Verification commands (checked and optimized unchecked unless stated):

- `tools/check-color-text.ps1`: actual native/color Frame checks and 99 SDK facts.
- `tools/check-typography.ps1`: complete focused native typography regression.
- `tools/check-portable.ps1`: shared core/UI and synthetic color failure checks.
- `tools/check-color-pixels.ps1`: 14 frames / 430,080 channel comparisons per mode.
- `tools/check-wrapped-pixels.ps1`: 16 frames / 491,520 comparisons per mode.
- `tools/check.ps1 -Headless`: 25 tooling tests, 50 intended compile failures,
  checked/unchecked runtime, 99 DirectWrite / 951 wgpu ABI facts, 288 wgpu defaults
  and final checked build.

GPU runs use NVIDIA RTX 5090, driver 621.14, Vulkan backend enum 6. Both suites
report zero tolerance violations and maximum ideal error 1/255. No project
window, surface presentation, live clipboard or input injection is used.

One final checked GPU launch raised native `C0000008` before adapter discovery.
Its cause was not reproduced: the identical final binary completed all 14 cases
under diagnostic tracing, then completed an ordinary launch with the same zero
violations. No source code or comparison allowance changed in response. This
record does not establish broad driver/startup qualification.

Full encoded-bitmap/gamma/rendering policy, bitmap/SVG emoji, COLRv1, editable
color text, inherited TextStyle/Window services, broad language/bidi/DPI/IME/
accessibility/performance/release and macOS/Linux qualification remain open.
TEXT-07 also requires expanded raster options and remains unearned. The fixed
estimate stays 52/100 overall and 52/90 Windows (58% rounded), excluding Kit;
the 55 grouped audit contracts are not an API denominator.
