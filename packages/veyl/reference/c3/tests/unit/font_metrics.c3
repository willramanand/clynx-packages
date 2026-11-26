module font_metric_checks;
import text @public, input, platform, std::math, std::io, libc;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FONT METRIC V130 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::FontMetrics metrics={.units_per_em=1000,.ascent=800,.descent=-200,.line_gap=100,.underline_position=-100,.underline_thickness=50,.cap_height=700,.x_height=500,.bounding_box={-50,-200,1000,1000}};
    text::FontMeasurements scaled=metrics.at_size(20)!!;
    check(scaled.ascent == 16 && scaled.descent == -4 && scaled.line_gap == 2 && scaled.underline_position == -2 && scaled.underline_thickness == 1 && scaled.cap_height == 14 && scaled.x_height == 10 && scaled.bounding_box.x == -1 && scaled.bounding_box.y == -4 && scaled.bounding_box.width == 20,"Design values scale once with pinned signed metrics convention");
    check(scaled.baseline_offset(24)!! == 22 && math::abs(scaled.underline_y_offset(24)!!-19.528f)<0.001,"Baseline and underline offsets preserve pinned GPUI signed-descent formulas");
    check(@fault_is(metrics.at_size(0),text::INVALID_TEXT) && @fault_is(metrics.at_size(129),text::INVALID_TEXT) && @fault_is(scaled.baseline_offset(-1),text::INVALID_TEXT),"Invalid sizes and line heights reject");
    metrics.units_per_em=0; check(@fault_is(metrics.at_size(20),text::INVALID_TEXT),"Zero unit divisor rejects");
    metrics.units_per_em=1; metrics.ascent=float::max;
    check(@fault_is(metrics.at_size(128),text::INVALID_TEXT),"Finite raw values cannot overflow published scaled values");
    metrics.ascent=800; metrics.descent=200;
    check(@fault_is(metrics.at_size(20),text::INVALID_TEXT),"Positive descent rejects documented signed convention");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(@fault_is(atlas.character_metrics((input::Scalar)0xd800,20),text::INVALID_TEXT) && @fault_is(atlas.character_metrics((input::Scalar)0x110000,20),text::INVALID_TEXT),"Surrogates and out-of-range scalars reject before backend work");
    uint thread=atlas.thread; atlas.thread++;
    check(@fault_is(atlas.font_metrics(),text::WRONG_THREAD),"Metrics obey runtime atlas thread ownership"); atlas.thread=thread;
    check(!atlas.count && !atlas.string_count && atlas.x == 1,"Metric admission never publishes atlas data");
    io::printn("Font metric V130 portable checks passed: signed design scaling, bounds, baseline/underline formulas, overflow/scalar/size/thread guards and no atlas mutation");
}
