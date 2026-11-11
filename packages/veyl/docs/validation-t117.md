# T117 single-line truncation foundation

The selected Start/End/Middle, custom-affix and style-remapping contracts follow
the pinned GPUI LineWrapper and TextLayout shaped-fit guard. This increment adds
copied measurement/output APIs, not a new responsive label option or multiline
line clamp. TEXT-05 remains unearned: 51/100 overall, 51/90 Windows (57% rounded).
The grouped API audit remains incomplete and its coverage percentage unset.

Pure checks execute pinned strict-affix thresholds, floor-based overflow,
Unicode whitespace/ASCII punctuation trimming, 2:1 middle budgets, empty and
overwide affixes, exact scalar boundaries including multibyte/supplementary text,
forged enum/plan rejection, finite width validation and explicit output capacity.
Copied font/style checks cover exact run-boundary inheritance in all directions,
foreground/font/background/underline preservation, zero-span omission and output
canonicalization.

Actual DirectWrite checks use original generated rectangle/GSUB fonts. The AB
ligature fits exactly at 18px and is not truncated despite its isolated A+B
advances summing to 24px. For ABABAB, a 31px budget and A affix give End=AA and
Start=AB; a 48px middle budget gives ABAB. Mixed-font and rich input shape the
actual full runs, then use the first run's wrapper font for cut decisions. At an
exact boundary the affix receives the next wide font and its color/background;
the returned rich text renders through production glyph/decorations preparation.
Disabling `liga` reaches both shaping and cut decisions. All native font/layout
references return to baseline, and released source selectors reject even on a
nominally fitting request or pure span remap.

Successful native truncation preserves every prior atlas pixel, cache/string
count and placement. A separate synthetic provider can open AB but rejects an
isolated A: a later measurement failure preserves every pixel and metadata of
an already prepared wrapped result, which remains reusable. Its honest whole-line
fit shortcut succeeds without opening unsupported isolated characters. This
provider is explicitly synthetic, not native raster evidence.

Verification commands are `tools/check-typography.ps1` and
`tools/check-portable.ps1`, each checked and `-Unchecked`, plus
`tools/check.ps1 -Headless`. The latter includes 22 tooling checks, the existing
50 intended compile failures, checked/unchecked runtime checks, pinned ABI/default
facts and final checked builds. No project window, surface, clipboard/input
injection or interactive desktop review is used. No new GPU rendering behavior,
dependency or ABI fact is introduced; no new GPU qualification is claimed.

Multiline/line-clamp/Element integration, full TextStyle/Window controls and broad
Unicode/bidi, DPI, performance, IME, accessibility and other-platform qualification
remain open.
