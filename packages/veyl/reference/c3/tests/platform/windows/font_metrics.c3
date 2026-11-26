module native_font_metric_checks;
import text @public, font_fixture, input, ownership, platform::windows::dwrite @public, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("NATIVE FONT METRIC V130 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::Font selected=file.select("GPUI-C3-TestFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    uint live=dw::live_objects;
    text::FontMetrics metrics=atlas.font_metrics(selected)!!;
    check(metrics.units_per_em == 1000 && metrics.ascent == 800 && metrics.descent == -200 && metrics.bounding_box.x == 50 && metrics.bounding_box.y == 0 && metrics.bounding_box.width == 500 && metrics.bounding_box.height == 700,"Native face metrics preserve original design values and pinned signed descent/bounds");
    text::FontMeasurements scaled=metrics.at_size(20)!!;
    check(scaled.ascent == 16 && scaled.descent == -4 && scaled.bounding_box.width == 10,"Native copied metrics use shared checked scaling");
    text::GlyphMeasurements glyph=atlas.character_metrics((input::Scalar)'A',20,selected)!!;
    check(glyph.glyph_index == 2 && !glyph.missing && math::abs(glyph.advance_x-12)<0.01 && glyph.advance_y == 0 && math::abs(glyph.bounds.x-1)<0.01 && math::abs(glyph.bounds.y)<0.01 && math::abs(glyph.bounds.width-10)<0.01 && math::abs(glyph.bounds.height-14)<0.01,"Primary glyph index, ideal advance and baseline bounds match original outline");
    text::GlyphMeasurements space=atlas.character_metrics((input::Scalar)' ',20,selected)!!;
    check(space.glyph_index == 1 && !space.missing && space.advance_x == 6 && space.bounds.width == 0 && space.bounds.height == 0,"Space advance remains independent of empty outline");
    text::GlyphMeasurements absent=atlas.character_metrics((input::Scalar)0x1f600,20,selected)!!;
    check(absent.missing && !absent.glyph_index && absent.advance_x == 12,"Supplementary scalar missing in primary maps explicitly to glyph zero without fallback");
    text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::Font other=wide.select("GPUI-C3-TestFont")!!;
    text::GlyphMeasurements wider=atlas.character_metrics((input::Scalar)'A',20,other)!!;
    check(wider.advance_x == 18 && wider.bounds.width == 16,"Glyph query distinguishes same-family bundled sources");
    wide.release()!!;
    text::FontMetrics system=atlas.font_metrics()!!;
    check(system.units_per_em>0 && system.ascent>0 && system.descent<0 && system.cap_height>0,"Actual installed system face supplies native metrics");
    check(@fault_is(atlas.font_metrics(text::font("GPUI-C3-ABSENT-METRIC-FAMILY-67e8")!!),text::TEXT_FAILED),"Unavailable primary metrics release scoped native state");
    check(!atlas.count && !atlas.string_count && atlas.x == 1 && dw::live_objects == live,"Metrics/glyph queries and errors leave atlas and tracked native ownership unchanged");
    file.release()!!;
    check(@fault_is(atlas.font_metrics(selected),ownership::STALE_HANDLE) && @fault_is(atlas.character_metrics((input::Scalar)'A',20,selected),ownership::STALE_HANDLE),"Retired source cannot serve metrics/glyph queries");
    registry.close()!!;
    check(dw::live_objects == 0,"All primary font/face queries release native acquisitions");
    io::printn("Native font metric V130 checks passed: original/system design metrics, signed baseline bounds, glyph/space/missing supplementary mapping, source separation, stale guards and scoped face cleanup");
}
