// Original composition of checked ordered color-glyph coverage layers.
module ui;
import text @public, std::math;
fn void? Scene.color_run(&self,text::ColorRun run,float x,float y,float opacity=1)
{
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(opacity) || opacity<0 || opacity>1) return INVALID_RECT~;
    text::ColorCache* cached=text::color_resolve(&self.atlas,run)!;
    text::ColorText* line=&cached.text;
    if (line.count>line.layers.len || line.rectangle_count>line.rectangles.len) return text::INVALID_TEXT~;
    foreach (layer : line.layers[:line.count])
    {
        if (!layer.color.bounded() || layer.run.x>text::WIDTH || layer.run.y>text::HEIGHT || layer.run.pixel_width>text::WIDTH-layer.run.x || layer.run.pixel_height>text::HEIGHT-layer.run.y) return text::INVALID_TEXT~;
    }
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        if (!rectangle.color.bounded() || !((Rect){rectangle.bounds.x,rectangle.bounds.y,rectangle.bounds.width,rectangle.bounds.height}).valid() || (rectangle.wavy && !rectangle.decoration)) return INVALID_RECT~;
    }
    sz previous=self.count; defer catch self.count=previous;
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        Color ink=rectangle.color; ink.a*=opacity;
        if (!rectangle.decoration) self.quad({x+rectangle.bounds.x,y+rectangle.bounds.y,rectangle.bounds.width,rectangle.bounds.height},ink)!;
    }
    foreach (layer : line.layers[:line.count])
    { Color ink=layer.color; ink.a*=opacity; self.shaped_run(layer.run,x,y,ink)!; }
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        if (rectangle.decoration && rectangle.bounds.width && rectangle.bounds.height)
        {
            Color ink=rectangle.color; ink.a*=opacity;
            text::Decoration style=text::decoration(rectangle.bounds.height/(rectangle.wavy ? 3.0f : 1.0f),rectangle.wavy)!;
            self.underline(x+rectangle.bounds.x,y+rectangle.bounds.y,rectangle.bounds.width,style,ink)!;
        }
    }
}
