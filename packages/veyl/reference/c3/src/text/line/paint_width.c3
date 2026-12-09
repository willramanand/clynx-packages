// Paint bounds width takes precedence over retained wrap width: pinned GPUI
// text_system/line.rs WrappedLine::paint/paint_background, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Original C3 checked optional value; width affects paint alignment only.
module text;
import std::math;
struct LinePaintWidth { bool enabled; float width; }
fn LinePaintWidth? line_paint_width(float width) => ((LinePaintWidth){true,width}).canonical();
fn LinePaintWidth? LinePaintWidth.canonical(self)
{
    if (!self.enabled) return {};
    if (!math::is_finite(self.width) || self.width<0 || self.width>1000000) return INVALID_TEXT~;
    return self;
}
