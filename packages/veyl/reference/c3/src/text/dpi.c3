// Logical layout/font sizes are independent of physical text-mask density.
module text;
import platform,std::math;
fn float Run.pixel_scale(self) => self.raster_scale ? self.raster_scale : 1;
fn float Atlas.raster_scale(&self) => self.raster_density ? self.raster_density : 1;
// Changing density is an explicit Atlas reset: borrowed runs/masks and checked
// glyph/color epochs expire together. No previously rasterized bitmap is resized.
fn void? Atlas.set_raster_scale(&self,float value)
{
    if(!math::is_finite(value) || value<=0 || value>8)return INVALID_TEXT~;
    if(self.thread && self.thread!=platform::thread_id())return WRONG_THREAD~;
    if(value==self.raster_scale())return;
    self.reset()!;self.raster_density=value;
}
