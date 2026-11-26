module text;
import std::math;
struct LineWrapOptions { bool enabled; float width; uint max_lines; }
fn LineWrapOptions? line_wrap(float width,uint max_lines=0)
{
    if (!math::is_finite(width) || width<0 || width>1000000 || max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    return {true,width,max_lines};
}
fn LineWrapOptions? LineWrapOptions.canonical(self)
{
    if (!self.enabled)
    {
        if (self.width!=0 || self.max_lines) return INVALID_TEXT~;
        return {};
    }
    return line_wrap(self.width,self.max_lines);
}
fn bool same_line_wrap(LineWrapOptions a,LineWrapOptions b) @private
{ return a.enabled==b.enabled && a.width==b.width && a.max_lines==b.max_lines; }
