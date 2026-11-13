# Text stack: Chromium model on every OS (F15)

Status: design proposal 2026-11-13 (research lane). Not approved. Inputs: F15 + Risks bullet
([framework-direction.md](framework-direction.md)), `docs/windows-gate-waves.md` §Text stack, §1.5L.
Not a Windows-gate blocker; lands before second-OS work.

## Problem

- F15 = "Electron-level sameness": same shaping, glyph positions, line breaks on every OS. Raster stays native per OS.
- Today shaping, bidi, script itemization, font fallback, line layout, hit-test, caret, regions and clusters all come
  from DirectWrite `IDWriteTextLayout` via a custom `IDWriteTextRenderer` capture (`src/platform/windows/dwrite.c3`,
  `text_glyphs.c3`). Not portable: macOS/Linux would need CoreText/other shapers → different output.
- Upstream GPUI already uses 3 shapers at pin `f0d896f2`:
  - Windows: DirectWrite `TextLayout` (`gpui_windows/src/direct_write.rs`).
  - macOS: CoreText `CTLine` (`gpui_apple/src/text_system.rs`).
  - Linux: cosmic-text 0.19.0 → HarfRust ^0.5.0 + skrifa ^0.40.0
    ([crates.io deps](https://crates.io/api/v1/crates/cosmic-text/0.19.0/dependencies); Zed `Cargo.lock` at pin = harfrust 0.5.0).
  - No cross-OS sameness upstream to port → F15 = deliberate divergence.
- Line breaks: ICU4X `icu_segmenter =2.3.0` with `LineSegmenter::new_for_non_complex_scripts`
  (`native/text/src/lib.rs:20`, same as upstream `line_wrapper.rs:546`). That constructor has "no support for scripts
  requiring complex context dependent line breaks (Khmer, Lao, Myanmar, Thai)"
  ([docs.rs](https://docs.rs/icu_segmenter/2.3.0/icu_segmenter/struct.LineSegmenter.html)) → Thai lines break only at
  spaces today. Real bug, upstream too.
- Wrapper measures per-char widths (upstream `LineWrapper` model, `src/text/wrapper/wrap.c3`), not shaped widths →
  ligatures/complex scripts mis-measured at breaks.

## Goals / non-goals

Goals:
- G1: one shaper + one metrics source + one line breaker + one bidi impl, all portable; same bytes in → same
  positions out on Windows and Linux (later mac).
- G2: shaping output equal to Chromium's shipping HarfBuzz for the same font bytes (proven by oracle).
- G3: native-crisp raster per OS into existing atlas (`src/text/glyph_atlas.c3`, contract unchanged).
- G4: bundled fonts + engine fallback chain → system fonts for uncovered scripts (never tofu); strict bundled-only
  opt-in (FW-B D17).
- G5: fonts = untrusted input; memory-safe Rust parser first at every trust boundary.
- G6: C3 public text API (`text::Layout` callers: `atlas.c3`, `geometry.c3`, `line/*.c3`, `color/atlas.c3`) stable;
  swap behind `text::backend`.

Non-goals:
- Pixel-identical raster across OS (hinting/AA/gamma stay native).
- Sameness for runs from system fallback (accepted by F15); goldens use strict mode.
- OpenType-SVG glyphs, Graphite, AAT `morx` (HarfRust: "No `graphite` font support"
  ([README](https://github.com/harfbuzz/harfrust#readme))).
- Vertical writing beyond `writing-modes.md` (own step later).
- Claiming memory safety for C3 side or DirectWrite.

## Chromium reference (verified 2026-11-13, `main`)

- **Shaper.** Blink shapes with HarfBuzz `hb_shape_full`; backend list = `"harfrust"` if
  `HarfRustShapingEnabled()`, else `"ot"`
  ([harfbuzz_shaper.cc](https://chromium.googlesource.com/chromium/src/+/main/third_party/blink/renderer/platform/fonts/shaping/harfbuzz_shaper.cc)).
  `HarfRustShaping` is `status: "test"` → not shipped
  ([runtime_enabled_features.json5](https://chromium.googlesource.com/chromium/src/+/main/third_party/blink/renderer/platform/runtime_enabled_features.json5)).
- **Face + advances.** Face from `HbFaceFromSkTypeface`, else `hb_face_create_for_tables(HarfBuzzSkiaGetTable, …)`;
  base funcs `hb_ot_font_set_funcs`. H-advances overridden by Skia callbacks; HarfBuzz-advance branch on Apple only
  ([harfbuzz_face.cc](https://chromium.googlesource.com/chromium/src/+/main/third_party/blink/renderer/platform/fonts/shaping/harfbuzz_face.cc)).
  → Chromium advances come from per-OS SkTypeface
  ([SkTypeface.cpp](https://skia.googlesource.com/skia/+/refs/heads/main/src/core/SkTypeface.cpp)).
- **Rounding.** `!font_.isSubpixel()` → `RoundHarfBuzzBufferPositions`. Windows: subpixel positioning only with
  `SPI_GETFONTSMOOTHING` ([font_render_params_win.cc](https://chromium.googlesource.com/chromium/src/+/main/ui/gfx/font_render_params_win.cc)).
  Linux: "To enable subpixel positioning, we need to disable hinting."
  ([font_render_params_linux.cc](https://chromium.googlesource.com/chromium/src/+/main/ui/gfx/font_render_params_linux.cc)).
  → Chromium itself is not position-identical across OS. Our target is stricter for bundled fonts.
- **Font parsing.** Fontations (Rust) for all web fonts on Linux/Android/ChromeOS in Chrome 133; system fonts on
  Linux/Android in 136; "In Chrome 145 we removed FreeType from Blink." OTS runs first
  ([Chrome blog](https://developer.chrome.com/blog/memory-safety-fonts)).
- **Fallback.** Windows: `matchFamilyStyleCharacter`
  ([font_cache_skia_win.cc](https://chromium.googlesource.com/chromium/src/+/main/third_party/blink/renderer/platform/fonts/win/font_cache_skia_win.cc))
  → Skia `IDWriteFontFallback::MapCharacters` ([SkFontMgr_win_dw.cpp](https://skia.googlesource.com/skia/+/main/src/ports/SkFontMgr_win_dw.cpp)).
  mac: `CTFontCopyDefaultCascadeListForLanguages` ([font_fallback_mac.mm](https://chromium.googlesource.com/chromium/src/+/main/ui/gfx/font_fallback_mac.mm)).
  Linux: `FcFontSort` + `FcCharSetHasChar` ([font_fallback_linux.cc](https://chromium.googlesource.com/chromium/src/+/main/ui/gfx/font_fallback_linux.cc)).
- **Line breaking.** ICU4C line iterator pool
  ([text_break_iterator_icu.cc](https://chromium.googlesource.com/chromium/src/+/main/third_party/blink/renderer/platform/text/text_break_iterator_icu.cc));
  breaker reshapes at line ends using safe-to-break offsets
  ([shaping_line_breaker.cc](https://chromium.googlesource.com/chromium/src/+/main/third_party/blink/renderer/platform/fonts/shaping/shaping_line_breaker.cc)).

## Decisions (defaults)

| # | Decision | Default | Why / evidence |
|---|---|---|---|
| T1 | Shaper | **HarfRust `=0.16.0`** (MIT, 2026-11-12, "Matches HarfBuzz v15.1.0") in `native/text` cdylib. **HarfBuzz `15.1.0`** (Old MIT) = test-only oracle + promotion fallback | Memory-safe ("completely safe"; no `unsafe` except `bytemuck` dep). HB suites: shape+aots 800/800, text-rendering-tests 437/437, in-house 5012/5021 (9 fails = Arabic fallback shaping for fonts without GSUB) ([README](https://github.com/harfbuzz/harfrust#readme), [HARFBUZZ.md](https://github.com/harfbuzz/harfrust/blob/main/HARFBUZZ.md), [crates.io](https://crates.io/crates/harfrust), [HB 15.1.0](https://github.com/harfbuzz/harfbuzz/releases/tag/15.1.0), [COPYING](https://github.com/harfbuzz/harfbuzz/blob/main/COPYING)). Chromium wires it (test flag). Same family as upstream Zed Linux. rustybuzz rejected: archived 2026-07-26 ([repo](https://github.com/harfbuzz/rustybuzz)). swash shaping rejected: Linebender moved to HarfRust ([TMIL 22](https://linebender.org/blog/tmil-22/)) |
| T2 | Font parse + metrics truth | **read-fonts `=0.47.0` + skrifa `=0.50.0`** (MIT OR Apache-2.0; `#![forbid(unsafe_code)]`) for every face, bundled and system bytes | One table reader on all OS. skrifa line metrics: OS/2 typo if `USE_TYPO_METRICS` or hhea zero, else hhea ([metrics.rs](https://github.com/googlefonts/fontations/blob/main/skrifa/src/metrics.rs)). HarfRust depends on read-fonts ^0.47.0 → one parse. DWrite/CoreText/FreeType metrics never used for layout |
| T3 | Advances / positions | HarfRust hmtx/HVAR advances, font units → px by one f32 formula; always subpixel; no rounding in shaping output | Stricter than Chromium; snapping only at raster via existing subpixel variants |
| T4 | Line breaking | ICU4X `icu_segmenter =2.3.0` → `LineSegmenter::new_dictionary` (Khmer/Lao/Myanmar/Thai) | Fixes Thai bug; Chromium uses ICU dictionaries. DLL size delta measured. Diverges from pinned GPUI → port-map entry. Pulled forward as port step **1.5T** |
| T5 | Wrap metric | Shaped widths; reshape at line ends unless glyph `unsafe_to_break` clear | Chromium safe-to-break model; HarfRust `GlyphInfo::unsafe_to_break` ([docs.rs](https://docs.rs/harfrust/0.16.0/harfrust/struct.GlyphInfo.html)) |
| T6 | Bidi + script itemization | `unicode-bidi =0.3.18` driven by ICU4X data (`icu_properties` feature `unicode_bidi`); Script + Script_Extensions + Emoji_Presentation from `icu_properties` | One Unicode data version with segmenter ([icu_properties Cargo.toml](https://github.com/unicode-org/icu4x/blob/main/components/properties/Cargo.toml), [unicode-bidi](https://github.com/servo/unicode-bidi)). Conformance run in S4 |
| T7 | Fallback chain | Per grapheme cluster, cmap coverage: requested family → app `FontFallbacks` (≤ 8) → engine bundled chain → system (Windows `IDWriteFontFallback::MapCharacters`; later CoreText / fontconfig) → `.notdef`. `strict` skips system | F15 revised. [MapCharacters](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_2/nf-dwrite_2-idwritefontfallback-mapcharacters). System face bytes read back → skrifa/HarfRust, so system runs still use portable shaper |
| T8 | Raster (Windows) | DWrite `IDWriteFactory3::CreateGlyphRunAnalysis` with engine glyph ids/advances/offsets; face = `IDWriteFontResource::CreateFontFace(simulations=NONE, axis values)` from same bytes. Rendering mode, grid-fit, AA, gamma, contrast unchanged (`glyph_raster.c3`, `subpixel.c3`) | [GLYPH_RUN](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/ns-dwrite-dwrite_glyph_run), [CreateGlyphRunAnalysis](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_3/nf-dwrite_3-idwritefactory3-createglyphrunanalysis), [CreateFontFace](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_3/nf-dwrite_3-idwritefontresource-createfontface) (Win10 16299). Hinting moves pixels only, never positions |
| T9 | In-memory bytes | Pass `ownerObject` to `CreateInMemoryFontFileReference` (C3 IUnknown over a libc buffer, atomic refcount, not a C3 lease; see 1.5M notes in `windows-gate-waves.md`) → no copy | Null owner → "the method makes a copy" ([Learn](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_3/nf-dwrite_3-idwriteinmemoryfontfileloader-createinmemoryfontfilereference)). Today `font_file.c3` passes null → every bundled font resident twice. Pulled forward as port step **1.5M** |
| T10 | Color glyphs | COLRv0: keep DWrite `TranslateColorGlyphRun` (`text_colors.c3`). COLRv1 + CBDT/sbix: skrifa `color`/`bitmap` painters → tiny-skia RGBA → atlas (same pixels all OS). SVG-in-OT unsupported | DWrite COLRv1 needs `IDWriteFactory8`, flag `COLR_PAINT_TREE` pre-release SDK ([formats](https://learn.microsoft.com/en-us/windows/win32/api/dcommon/ne-dcommon-dwrite_glyph_image_formats)). skrifa `ColorPainter` ([color/mod.rs](https://github.com/googlefonts/fontations/blob/main/skrifa/src/color/mod.rs)). tiny-skia already in tree via resvg `=0.46.0` |
| T11 | Variable fonts | Axis coords from `Font.weight`/stretch/slant (+ explicit axes later) → HarfRust variations, skrifa `Location`, DWrite axis values; identical normalized coords to all three | Same HVAR advances everywhere |
| T12 | Synthesis | No synthetic bold/oblique for bundled faces (ship real weights/VF). System fallback faces: simulations off by default | Synthesis = per-OS pixel + advance policy |
| T13 | Bundled default set | Noto Sans VF + Italic VF, Noto Sans Arabic/Hebrew/Devanagari/Thai VF ≈ 4.82 MB. Emoji + CJK not bundled by default (O2, O5) | Sizes from [notofonts](https://github.com/notofonts/notofonts.github.io) trees; [Noto-COLRv1.ttf](https://github.com/googlefonts/noto-emoji/tree/main/2D/fonts) 5,038,236 B; [CJK VF](https://github.com/notofonts/noto-cjk/tree/main/Sans/Variable/OTF) ≈ 30.7 MB each |
| T14 | Trust boundary | All font bytes → read-fonts validation before DWrite/HarfRust. Caps: file ≤ 16 MiB (`FontCollection.open`), text ≤ `MAX_TEXT` 2048 B, glyphs ≤ `SHAPED_GLYPH_LIMIT` 8192, runs ≤ 256, fonts ≤ 64; capacity check before caller-visible write; `catch_unwind` at every FFI fn (existing `lib.rs` pattern) | Fonts = attack surface. DWrite = OS C++ parser still exposed for raster (O3) |

## Architecture (layers)

```
FontDb (Rust: read-fonts/skrifa)  face id ← bytes (bundled mmap | runtime bytes | system file stream)
  │ metrics, cmap coverage, axes, color/bitmap tables
Itemizer (Rust: unicode-bidi + icu_properties + icu_segmenter graphemes)
  │ bidi levels → script runs → font runs (T7 chain, per grapheme cmap) → emoji presentation
Shaper (Rust: HarfRust)            run → glyph id, cluster(byte), x/y advance, x/y offset, flags
Line layout (C3, portable)         shaped runs → visual order, positions(f32), clusters, caret/hit/regions
Line breaker (Rust: icu_segmenter dictionary + C3 wrapper)  break opportunities × shaped widths, reshape at unsafe ends
Fallback provider (platform iface) Windows MapCharacters → system face bytes; mac/Linux later
Raster provider (platform iface)   Windows DWrite glyph run → A8/ClearType mask; color: DWrite COLRv0 | skrifa+tiny-skia
Atlas (C3, unchanged)              GlyphAtlas key += face id, variation instance hash, palette
```

- FFI = flat C ABI: caller buffers, explicit counts, ABI version (`gpui_text_abi` → 2).
- C3 keeps leases/weak handles (`text::Font`, `FontSet`, `FontFallbacks`); Rust holds face tables by id, released by
  explicit close.
- New private platform interface `text::platform`: `system_fallback(text, locale, style) → FontBytesRef?`,
  `raster(GlyphRunDesc, options) → mask`, `color_raster(...)`. Windows impl now; mac/Linux stubs keep boundary clean.
- Hit-test/caret/regions from shaped clusters + grapheme boundaries (`src/text/grapheme.c3`, Unicode 17). Ligature
  carets split evenly by grapheme count. No DWrite `HitTest*`.

## File map

Keep (raster/atlas/values): `src/text/glyph_atlas.c3`, `atlas.c3`, `styled_atlas.c3`, `wrapped_atlas.c3`,
`line/glyph_*.c3`, `subpixel.c3`, `metrics.c3`, `grapheme.c3`, `unicode.c3`, `features.c3`, `font*.c3` (API values);
`src/platform/windows/glyph_raster.c3`, `subpixel.c3`, `glyph_images.c3`, `font_file.c3` (+ owner object T9),
`text_colors.c3` (COLRv0 only).

Replace / retire: `src/platform/windows/dwrite.c3` `Layout` (TextLayout, renderer callback, HitTest*) → raster-only
face cache; `text_glyphs.c3`, `text_clusters.c3`, `text_rows.c3`, `font_runs.c3`, `font_metrics.c3`, `font_face.c3`
(metrics → skrifa), `text_effects.c3` (→ engine style runs); `font_fallbacks.c3` builder chain → engine chain, keep
only system `MapCharacters`; `src/text/backend.c3` `Layout` → portable impl (same method set).

New:
- `native/text/src/{face.rs, shape.rs, itemize.rs, breaks.rs, color.rs}`; `native/text/Cargo.toml` pins
  `harfrust =0.16.0`, `read-fonts =0.47.0`, `skrifa =0.50.0`, `icu_properties` (2.3-line, `unicode_bidi`),
  `unicode-bidi =0.3.18`, `tiny-skia` (match resvg pin); `pin.json` notices.
- `src/text/shaper/{raw.c3, face_db.c3, itemize.c3, shape.c3, layout.c3, fallback.c3}`.
- `src/text/platform/{raster.c3, fallback.c3}` + `src/platform/windows/text_raster.c3`, `system_fallback.c3`.
- `tests/text/corpus/*.txt` + `fonts.json` (font + license + sha256); `tests/goldens/{shaping,breaks}/*.json`.
- `tools/text/dwrite_oracle.cpp` (pattern `tests/abi/dwrite.cpp`), `tools/text/hb_oracle` (Linux lane, HarfBuzz
  15.1.0 from source, test-only).
- `native/text/fuzz/` (cargo-fuzz: face_open, shape, color_paint), run in 1.5L WSL lane.
- `docs/port-map.md` entry: F15 divergence from upstream text systems.

## Steps (≤ 8; builder → reviewer → verifier if security fixes)

1. **S1 Corpus + DWrite oracle (no behavior change).** Corpus + font manifest. `dwrite_oracle` dumps
   `IDWriteTextAnalyzer` `GetGlyphs`/`GetGlyphPlacements` at `fontEmSize = unitsPerEm` per (font, text, script, bidi
   level, features); also current end-to-end `TextLayout` (runs, fonts, positions, breaks) + per-line timing.
   Check: two runs byte-identical; every corpus script present; baseline timings recorded.
2. **S2 FontDb (Rust). SECURITY REVIEW.** read-fonts/skrifa face open; metrics, cmap, axes; ids + explicit close;
   T14 bounds. Fuzz `face_open` + malformed seeds. Check: metrics vs DWrite deltas listed (E5); malformed → error, no
   abort; fuzz smoke clean in WSL; caps at limit and limit+1.
3. **S3 Shaper (HarfRust). SECURITY REVIEW.** FFI `shape(face, utf8 range, script, direction, lang, features ≤ 16,
   variations)` → glyph records; capacity checked before writes; fuzz `shape`. Check: byte-compare vs S1 oracle in
   font units, every diff classified E1–E8; HarfBuzz 15.1.0 oracle on Linux lane: 0 unexplained diffs vs HarfRust.
4. **S4 Itemizer + fallback.** Bidi, script runs, emoji presentation, T7 chain, system fallback via `MapCharacters` →
   system bytes → FontDb. Check: `BidiTest.txt`/`BidiCharacterTest.txt` pass; run boundaries vs DWrite explained;
   strict → zero system faces; fallback provenance in missing-glyph report (`src/text/reporting`).
5. **S5 Portable line layout + breaks.** New `backend::Layout`; caret/hit/regions from clusters; `LineOptions`
   reimplemented; shaped-width wrap + reshape (T5). Check: existing text/line/wrapper/geometry tests green; pixel
   goldens re-baselined with reason per golden; ownership checks green.
6. **S6 Raster bridge (Windows).** Engine glyph runs → DWrite `IDWriteFontFace5` (axes) from same bytes; COLRv0
   existing path; retire TextLayout capture; atlas key extension. Check: renderer pixel tests; manual Q5
   bidi/Devanagari/CJK/emoji at 100/150/200%.
7. **S7 Color v1 + perf/memory gate. SECURITY REVIEW (COLR paint graph = untrusted recursion/cycles).** skrifa
   COLRv1/CBDT → tiny-skia RGBA; paint depth/layer caps (`COLOR_LAYER_LIMIT` 64); fuzz `color_paint`; perf A/B on S1
   corpus. Check: COLRv1 test font same RGBA on Windows and WSL; per-line median ≤ S1 `TextLayout` median, p95 ≤
   1.25× (O4); idle text footprint ≤ baseline + bundled set.
8. **S8 Linux goldens (1.5L lane).** `tools/check-portable-linux.sh` builds `native/text` + C3 text layer in WSL;
   strict-mode shaping/break/line-position goldens generated on Windows, checked on Linux byte-for-byte, in CI.
   Check: identical; deliberate 1-unit golden edit fails the check.

Pulled forward as small port steps (independent of S1-S8): **1.5T** (T4 dictionary segmenter, Thai/Lao/Khmer/Myanmar
breaks) and **1.5M** (T9 no-copy DWrite in-memory font file).

## Verification

- **Corpus** (`tests/text/corpus`): Latin (fi/ffl ligatures, AV/To kerning, combining marks, ZWJ/ZWNJ); Arabic
  (joining, lam-alef, harakat, Persian/Urdu); Hebrew niqqud; Devanagari (conjuncts, reph, i-matra); Thai (no spaces,
  stacked tones); CJK (SC/JP/KR, Han by `lang`, fullwidth punctuation); emoji (ZWJ families, flags, skin tones,
  keycaps, VS15/VS16); mixed bidi (numbers in RTL, mirrored brackets, LRI/RLI/PDI); edges (empty, whitespace,
  controls, 2048-B max, `.notdef`).
- **DWrite vs HarfRust diff classes** (each diff maps to one, else bug): E1 cluster units (UTF-16 vs UTF-8); E2 font
  selection (oracle forces font); E3 default feature set per script; E4 script-engine algorithms (DWrite Indic/USE vs
  HarfBuzz; HarfRust Arabic-fallback gap for fonts without GSUB); E5 line metrics source; E6 legacy `kern`/no-GPOS mark
  fallback; E7 float vs integer (compare at em = upem); E8 Unicode data version.
- **Chromium identity:** HarfRust vs HarfBuzz 15.1.0 `ot` on corpus = 0 unexplained diffs.
- **Cross-OS:** S8 goldens hold integer font units + fixed-point px; f32 conversion = single multiply, no libm. Build pinned --fp-math=strict; single multiply has no contraction site.
- **Perf:** µs/line median/p95, cold vs warm line cache, per script vs S1 baseline, same machine.
- **Memory:** private bytes A/B idle + after corpus; bundled set mmap'd, counted once.
- **Fuzz:** three cargo-fuzz targets in WSL; reported as smoke, not qualification.

## Risks

- **HarfRust perf.** README "less than 25% slower than HarfBuzz on most common fonts"; own table: Roboto en-words
  11.9 → 29.5 ms, Devanagari 25.1 → 42.6 ms, Nastaliq 96.6 → 213 ms
  ([HARFBUZZ.md](https://github.com/harfbuzz/harfrust/blob/main/HARFBUZZ.md)). S7 measures; promotion path = HarfBuzz
  C++ amalgamated `harfbuzz.cc` via `cc` ([BUILD.md](https://github.com/harfbuzz/harfbuzz/blob/main/BUILD.md)),
  OSS-Fuzz covered, but C++ parser of untrusted bytes.
- **HarfRust churn.** 0.14 → 0.16 in six weeks ([releases](https://github.com/harfbuzz/harfrust/releases)); exact pins;
  upgrades only with oracle re-run.
- **Scope > shaping.** TextLayout also does hit-test, trimming, line/character spacing, drawing-effect ranges,
  sideways runs (`writing-modes.md` uses `GetGlyphOrientationTransform`) → regression risk in IME composition rects +
  a11y text ranges; geometry tests + Q2/Q3 manual required.
- **ICU4X vs ICU4C** break/bidi edges vs Chromium; dictionary data adds DLL size.
- **Upstream drift.** Windows text stops tracking `direct_write.rs`; port-progress Windows-text parity claims
  re-baselined.
- **System fallback faces.** Remote/cloud fonts (`DWRITE_E_REMOTEFONT`) have no local bytes → next candidate.
- **DWrite raster parses untrusted bytes** (OS C++); read-fonts pre-validation reduces reach, not a sanitizer.
- **Float determinism** across c3c/LLVM targets → goldens in integers. c3c default fp-math = strict only at -O0..-O3
  (-O4 relaxed, -O5 fast); project pins `--fp-math=strict` build-wide (no per-module attribute). f32 conversions avoid
  `$$fmuladd`/`math::mad` (CPU-dependent fusion even under strict); use plain ops or `math::fma` (always fused).

## Open calls (defaults taken; user may overrule)

- O1: default UI family Noto Sans VF (vs Inter/other); bundled-set size budget.
- O2: emoji: system emoji (default; native look, differs per OS) vs bundle Noto COLRv1 (5 MB, same everywhere).
  Unverified: Segoe UI Emoji COLRv0 vs v1 on Windows 11.
- O3: runtime-loaded fonts: skrifa outlines + tiny-skia (default; memory-safe end to end) vs DWrite; bundled/system →
  DWrite.
- O4: perf gate median ≤ 1.0×, p95 ≤ 1.25× of DWrite TextLayout (placeholder until S1 baseline); HarfBuzz C++
  promotion trigger.
- O5: 16 MiB font cap vs CJK VF ≈ 30.7 MB: raise for bundled (trusted) only (default) vs regional subsets.
- O6: dictionary (default) vs LSTM SE-Asian breaks.
- O7: ICU4X stay `=2.3.0` (default, GPUI pin) vs 2.4.0.
