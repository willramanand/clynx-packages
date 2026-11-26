// Independent Windows SDK facts and fake virtual-dispatch probes only.
// No native DirectWrite objects or OS text queries are used here.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <dwrite.h>
#include <dwrite_1.h>
#include <dwrite_3.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
static uint32_t STDMETHODCALLTYPE image_slot49(IDWriteFontFace4*) { return 49; }
static uint32_t STDMETHODCALLTYPE image_slot50(IDWriteFontFace4*) { return 50; }
static uint32_t image_format_slot(bool per_glyph) {
    // Deliberately fake COM storage: the SDK/compiler choose the virtual slot,
    // while these Win64 marker callees ignore additional per-glyph arguments.
    void* methods[51] = {};
    methods[49] = reinterpret_cast<void*>(&image_slot49);
    methods[50] = reinterpret_cast<void*>(&image_slot50);
    struct FakeFace { void** table; } object = {methods};
    auto face = reinterpret_cast<IDWriteFontFace4*>(&object);
    if (!per_glyph) return static_cast<uint32_t>(face->GetGlyphImageFormats());
    DWRITE_GLYPH_IMAGE_FORMATS ignored = DWRITE_GLYPH_IMAGE_FORMATS_NONE;
    return static_cast<uint32_t>(face->GetGlyphImageFormats(0, 14, 14, &ignored));
}
static uint32_t STDMETHODCALLTYPE raster_slot44(void*) { return 44; }
static uint32_t STDMETHODCALLTYPE raster_slot31(void*) { return 31; }
static uint32_t raster_recommend_slot() {
    void* methods[45] = {};
    methods[44] = reinterpret_cast<void*>(&raster_slot44);
    struct FakeFace { void** table; } object = {methods};
    auto face = reinterpret_cast<IDWriteFontFace3*>(&object);
    DWRITE_RENDERING_MODE1 mode = DWRITE_RENDERING_MODE1_DEFAULT;
    DWRITE_GRID_FIT_MODE fit = DWRITE_GRID_FIT_MODE_DEFAULT;
    return static_cast<uint32_t>(face->GetRecommendedRenderingMode(14, 96, 96, nullptr, FALSE,
        DWRITE_OUTLINE_THRESHOLD_ANTIALIASED, DWRITE_MEASURING_MODE_NATURAL, nullptr, &mode, &fit));
}
static uint32_t raster_analysis_slot() {
    void* methods[32] = {};
    methods[31] = reinterpret_cast<void*>(&raster_slot31);
    struct FakeFactory { void** table; } object = {methods};
    auto factory = reinterpret_cast<IDWriteFactory3*>(&object);
    DWRITE_GLYPH_RUN run = {};
    IDWriteGlyphRunAnalysis* output = nullptr;
    return static_cast<uint32_t>(factory->CreateGlyphRunAnalysis(&run, nullptr,
        DWRITE_RENDERING_MODE1_NATURAL_SYMMETRIC, DWRITE_MEASURING_MODE_NATURAL,
        DWRITE_GRID_FIT_MODE_ENABLED, DWRITE_TEXT_ANTIALIAS_MODE_GRAYSCALE, 0, 0, &output));
}
extern "C" uint32_t text_c_fact(uint32_t index) {
    DWRITE_CLUSTER_METRICS wrap = {}, rtl = {};
    wrap.canWrapLineAfter = 1;
    rtl.isRightToLeft = 1;
    uint16_t wrap_flags = 0, rtl_flags = 0;
    memcpy(&wrap_flags, reinterpret_cast<const char*>(&wrap)+sizeof(wrap)-sizeof(uint16_t), sizeof(uint16_t));
    memcpy(&rtl_flags, reinterpret_cast<const char*>(&rtl)+sizeof(rtl)-sizeof(uint16_t), sizeof(uint16_t));
    static const uint32_t facts[] = {
        sizeof(GUID), sizeof(DWRITE_TEXT_METRICS), sizeof(DWRITE_OVERHANG_METRICS),
        sizeof(DWRITE_GLYPH_RUN), sizeof(DWRITE_MATRIX), sizeof(RECT),
        offsetof(DWRITE_TEXT_METRICS, widthIncludingTrailingWhitespace),
        offsetof(DWRITE_TEXT_METRICS, height), offsetof(DWRITE_TEXT_METRICS, lineCount),
        offsetof(DWRITE_GLYPH_RUN, glyphIndices), offsetof(DWRITE_GLYPH_RUN, glyphAdvances),
        offsetof(DWRITE_GLYPH_RUN, bidiLevel), DWRITE_WORD_WRAPPING_NO_WRAP,
        DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC, DWRITE_TEXTURE_CLEARTYPE_3x1,
        CP_UTF8, MB_ERR_INVALID_CHARS, __uuidof(IDWriteFactory).Data1,
        sizeof(DWRITE_HIT_TEST_METRICS), offsetof(DWRITE_HIT_TEST_METRICS, length),
        offsetof(DWRITE_HIT_TEST_METRICS, left), offsetof(DWRITE_HIT_TEST_METRICS, bidiLevel),
        DWRITE_FONT_WEIGHT_NORMAL, DWRITE_FONT_WEIGHT_BOLD, DWRITE_FONT_STYLE_OBLIQUE,
        DWRITE_FONT_STYLE_ITALIC, DWRITE_FONT_STRETCH_NORMAL, DWRITE_FONT_STRETCH_ULTRA_CONDENSED,
        DWRITE_FONT_STRETCH_ULTRA_EXPANDED, sizeof(BOOL),
        sizeof(DWRITE_FONT_METRICS1), offsetof(DWRITE_FONT_METRICS1, descent),
        offsetof(DWRITE_FONT_METRICS1, lineGap), offsetof(DWRITE_FONT_METRICS1, underlinePosition),
        offsetof(DWRITE_FONT_METRICS1, underlineThickness), offsetof(DWRITE_FONT_METRICS1, capHeight),
        offsetof(DWRITE_FONT_METRICS1, xHeight), offsetof(DWRITE_FONT_METRICS1, glyphBoxLeft),
        offsetof(DWRITE_FONT_METRICS1, glyphBoxBottom), offsetof(DWRITE_FONT_METRICS1, hasTypographicMetrics),
        sizeof(DWRITE_GLYPH_METRICS), offsetof(DWRITE_GLYPH_METRICS, leftSideBearing),
        offsetof(DWRITE_GLYPH_METRICS, advanceWidth), offsetof(DWRITE_GLYPH_METRICS, rightSideBearing),
        offsetof(DWRITE_GLYPH_METRICS, topSideBearing), offsetof(DWRITE_GLYPH_METRICS, advanceHeight),
        offsetof(DWRITE_GLYPH_METRICS, bottomSideBearing), offsetof(DWRITE_GLYPH_METRICS, verticalOriginY),
        __uuidof(IDWriteFontFace1).Data1,
        sizeof(DWRITE_FONT_FEATURE), offsetof(DWRITE_FONT_FEATURE, nameTag),
        offsetof(DWRITE_FONT_FEATURE, parameter), sizeof(DWRITE_TEXT_RANGE),
        offsetof(DWRITE_TEXT_RANGE, startPosition), offsetof(DWRITE_TEXT_RANGE, length),
        DWRITE_FONT_FEATURE_TAG_STANDARD_LIGATURES, DWRITE_FONT_FEATURE_TAG_CONTEXTUAL_LIGATURES,
        DWRITE_FONT_FEATURE_TAG_CONTEXTUAL_ALTERNATES, DWRITE_FONT_FEATURE_TAG_KERNING,
        sizeof(DWRITE_LINE_METRICS), offsetof(DWRITE_LINE_METRICS, height),
        offsetof(DWRITE_LINE_METRICS, baseline), offsetof(DWRITE_LINE_METRICS, isTrimmed),
        DWRITE_LINE_SPACING_METHOD_UNIFORM, __uuidof(IDWriteTextLayout1).Data1, sizeof(FLOAT),
        sizeof(DWRITE_CLUSTER_METRICS), offsetof(DWRITE_CLUSTER_METRICS, length),
        sizeof(DWRITE_CLUSTER_METRICS)-sizeof(uint16_t), wrap_flags, rtl_flags,
        sizeof(DWRITE_GLYPH_OFFSET), offsetof(DWRITE_GLYPH_OFFSET, ascenderOffset),
        sizeof(DWRITE_GLYPH_RUN_DESCRIPTION), offsetof(DWRITE_GLYPH_RUN_DESCRIPTION, localeName),
        offsetof(DWRITE_GLYPH_RUN_DESCRIPTION, string), offsetof(DWRITE_GLYPH_RUN_DESCRIPTION, stringLength),
        offsetof(DWRITE_GLYPH_RUN_DESCRIPTION, clusterMap), offsetof(DWRITE_GLYPH_RUN_DESCRIPTION, textPosition),
        sizeof(D2D1_POINT_2F), offsetof(D2D1_POINT_2F, y),
        sizeof(DWRITE_COLOR_F), offsetof(DWRITE_COLOR_F, a),
        sizeof(DWRITE_COLOR_GLYPH_RUN), offsetof(DWRITE_COLOR_GLYPH_RUN, glyphRunDescription),
        offsetof(DWRITE_COLOR_GLYPH_RUN, baselineOriginX), offsetof(DWRITE_COLOR_GLYPH_RUN, baselineOriginY),
        offsetof(DWRITE_COLOR_GLYPH_RUN, runColor), offsetof(DWRITE_COLOR_GLYPH_RUN, paletteIndex),
        sizeof(DWRITE_COLOR_GLYPH_RUN1), offsetof(DWRITE_COLOR_GLYPH_RUN1, glyphImageFormat),
        offsetof(DWRITE_COLOR_GLYPH_RUN1, measuringMode),
        DWRITE_GLYPH_IMAGE_FORMATS_TRUETYPE, DWRITE_GLYPH_IMAGE_FORMATS_CFF, DWRITE_GLYPH_IMAGE_FORMATS_COLR,
        DWRITE_NO_PALETTE_INDEX, static_cast<uint32_t>(DWRITE_E_NOCOLOR),
        __uuidof(IDWriteFactory4).Data1, __uuidof(IDWriteColorGlyphRunEnumerator1).Data1,
        sizeof(DWRITE_UNICODE_RANGE), offsetof(DWRITE_UNICODE_RANGE, last),
        __uuidof(IDWriteTextFormat1).Data1, ERROR_INSUFFICIENT_BUFFER,
        static_cast<uint32_t>(HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER)),
        __uuidof(IDWriteTextLayout2).Data1,
        sizeof(static_cast<IDWriteFontFace*>(nullptr)->GetGlyphCount()),
        sizeof(LOGFONTW), alignof(LOGFONTW), offsetof(LOGFONTW, lfFaceName),
        sizeof(static_cast<LOGFONTW*>(nullptr)->lfFaceName), SPI_GETICONTITLELOGFONT, WC_ERR_INVALID_CHARS,
        __uuidof(IDWriteFontCollection1).Data1, __uuidof(IDWriteFontFace3).Data1,
        __uuidof(IDWriteFontFace4).Data1, DWRITE_GLYPH_IMAGE_FORMATS_NONE,
        DWRITE_GLYPH_IMAGE_FORMATS_TRUETYPE, DWRITE_GLYPH_IMAGE_FORMATS_CFF,
        DWRITE_GLYPH_IMAGE_FORMATS_COLR, DWRITE_GLYPH_IMAGE_FORMATS_SVG,
        DWRITE_GLYPH_IMAGE_FORMATS_PNG, DWRITE_GLYPH_IMAGE_FORMATS_JPEG,
        DWRITE_GLYPH_IMAGE_FORMATS_TIFF, DWRITE_GLYPH_IMAGE_FORMATS_PREMULTIPLIED_B8G8R8A8,
        DWRITE_GLYPH_IMAGE_FORMATS_COLR_PAINT_TREE,
        image_format_slot(true), image_format_slot(false),
        __uuidof(IDWriteFactory3).Data1, DWRITE_OUTLINE_THRESHOLD_ANTIALIASED,
        DWRITE_MEASURING_MODE_NATURAL, DWRITE_TEXT_ANTIALIAS_MODE_GRAYSCALE,
        DWRITE_TEXTURE_ALIASED_1x1, DWRITE_GRID_FIT_MODE_DISABLED, DWRITE_GRID_FIT_MODE_ENABLED,
        DWRITE_RENDERING_MODE1_OUTLINE, DWRITE_RENDERING_MODE1_NATURAL_SYMMETRIC,
        DWRITE_RENDERING_MODE1_NATURAL_SYMMETRIC_DOWNSAMPLED,
        raster_recommend_slot(), raster_analysis_slot()
    };
    return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
