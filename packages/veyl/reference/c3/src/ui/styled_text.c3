// Original scene composition for copied shared-layout text layers.
module ui;
import text, std::math;
fn void? Scene.styled_run(&self,text::StyledLine line,float x,float y)
{
    if (line.count>line.layers.len || line.rectangle_count>line.rectangles.len) return text::INVALID_TEXT~;
    if (!math::is_finite(x) || !math::is_finite(y) || !math::is_finite(line.width) || !math::is_finite(line.height) || line.width<0 || line.height<0) return INVALID_RECT~;
    foreach (layer : line.layers[:line.count])
    {
        if (!layer.color.bounded() || layer.run.x>text::WIDTH || layer.run.y>text::HEIGHT || layer.run.pixel_width>text::WIDTH-layer.run.x || layer.run.pixel_height>text::HEIGHT-layer.run.y) return text::INVALID_TEXT~;
    }
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        if (!rectangle.color.bounded() || !((Rect){rectangle.bounds.x,rectangle.bounds.y,rectangle.bounds.width,rectangle.bounds.height}).valid()) return INVALID_RECT~;
        if (rectangle.wavy && !rectangle.decoration) return text::INVALID_TEXT~;
    }
    sz previous=self.count; defer catch self.count=previous;
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        if (!rectangle.decoration) self.quad({x+rectangle.bounds.x,y+rectangle.bounds.y,rectangle.bounds.width,rectangle.bounds.height},rectangle.color)!;
    }
    foreach (layer : line.layers[:line.count]) self.shaped_run(layer.run,x,y,layer.color)!;
    foreach (rectangle : line.rectangles[:line.rectangle_count])
    {
        if (rectangle.decoration && rectangle.bounds.width && rectangle.bounds.height)
        {
            text::Decoration style=text::decoration(rectangle.bounds.height/(rectangle.wavy ? 3.0f : 1.0f),rectangle.wavy)!;
            self.underline(x+rectangle.bounds.x,y+rectangle.bounds.y,rectangle.bounds.width,style,rectangle.color)!;
        }
    }
}
