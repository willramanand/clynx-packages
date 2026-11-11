# T107: copied OpenType features and native typography

Executed 2026-11-11 on Windows x64. Selected value/lookup/calt-helper behavior
follows pinned GPUI text_system/font_features.rs; DirectWrite default application
follows gpui_windows/direct_write.rs at the existing pinned Zed commit. Apache
attribution is retained. The C3 bounded copied representation, canonical storage,
private ABI and test fixtures are original.

Portable checked/unchecked value checks cover four-byte alphanumeric tags, full
uint parameters, copied mutable inputs, preserved pair order/duplicates/first
lookup, absent versus disabled, calt-only disable helper, unused-storage
canonicalization, excess capacity and unchanged short output. Features
participate in canonical font identity. Forged tags/counts reject before an empty
atlas run or Frame node admission, and a Frame copies settings before caller
mutation.

Actual DirectWrite CPU tests use a newly generated original font with a 600-unit
A/B advance and an unencoded 900-unit alternate. GSUB 1.0 DFLT/latn scripts expose
calt and ss01 SingleSubst format-2 lookups for A and B. At 20px, AB widths are
30px by default, 24px with calt off, 30px with ss01/calt off, and 36px with both
features. The raster coverage increases with the known wider outlines; two
equal-advance feature choices have distinct weighted pixel placement. Feature
variants do not alias atlas runs; exact repeats reuse them and share copied text
bytes. Caret advances, hit boundaries and selection widths match the selected
shaping. A real layout typography getter confirms the full UTF16 range and final
calt override. A field retains calt-off geometry after caller mutation; malformed
feature frames preserve committed identity/caret.

The real private typography adapter also executes against fake COM tables that
inject create failure, failure with a nonnull partial reference, every AddFeature
position and SetTypography failure. Acquired references balance in every case.
Tests verify pinned default order/zero overrides, duplicate nonzero pairs, full
uint values, invalid admission before native creation, and 16 entries plus three
defaults. The fake transport is failure evidence, separate from actual DirectWrite
shaping/raster/geometry execution. Existing reference counters return to baseline.

Independent pinned Windows SDK C/C3 verification grows from 49 to **59 facts**,
adding feature/range sizes/offsets and native tag constants. Method slots/GUIDs
for typography and layout setters/getters are regenerated from unchanged pinned
headers. No new SDK/native package dependency is added. Font fixture reproduction
and whole-font checksums pass; a separate parser checks GSUB script/feature/lookup
records and alternate metrics. The original 600/900 fixtures remain byte-identical.

The explicit GPU tool passes **49 frames / 1,474,944 channel comparisons** in
checked and unchecked builds. Four added feature frames verify the expected
advances, then compare uploaded grayscale glyph masks against CPU atlas bytes.
The adapter reports NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. T103's
documented UNORM8 factor envelope remains, with maximum ideal dark-RGB difference
6/255. No window/surface/presentation/input injection occurs. This is focused
single-adapter evidence, not broad text/platform qualification.

Focused typography and portable suites pass in checked and optimized unchecked
builds. Windows headless checks pass generated/data/ABI checks, 14 tooling tests,
50 intended compile-time rejections, checked/unchecked runtime suites and final
checked builds. The extended final raster-coverage assertions also pass the
focused actual typography tool.

Planning estimates remain **49% overall / 54% Windows**, Kit excluded. This
advances the shaping-features portion of partial TEXT-04; rich styled spans and
other typography capabilities remain. Audited exported API coverage remains unset.
