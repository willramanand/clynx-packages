// Copied line-height policy follows pinned GPUI line.rs baseline centering.
// Tracking is an original product extension, not an upstream GPUI API claim.
module text;
import std::math;
struct LineOptions { float height,tracking; }
fn bool LineOptions.valid(self)
    => math::is_finite(self.height) && self.height>=0 && self.height<=1024 && math::is_finite(self.tracking) && self.tracking>=-128 && self.tracking<=128;
fn LineOptions? LineOptions.canonical(self)
{
    if (!self.valid()) return INVALID_TEXT~;
    return {self.height == 0 ? 0.0f : self.height,self.tracking == 0 ? 0.0f : self.tracking};
}
fn LineOptions? line_options(float height=0,float tracking=0) => ((LineOptions){height,tracking}).canonical();
fn bool same_options(LineOptions a,LineOptions b) @private => a.height == b.height && a.tracking == b.tracking;
