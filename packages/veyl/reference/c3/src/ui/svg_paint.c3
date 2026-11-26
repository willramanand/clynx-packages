// Paint-time affine transforms do not participate in the SVG raster cache key.
// Selected GPUI window.rs paint_svg contract, Zed Industries, Apache-2.0.
module ui;
import svg,image,gpu,std::math;
// The cache returns an explicit image lease; this call releases its temporary
// lease after Scene has copied the raster. No source authority enters Quad.
fn void? Scene.svg(&self,svg::Cache* cache,String name,Rect original,Color ink,SpriteTransform transform={1,0,0,1,0,0},float density=1)
{
    if(!original.valid() || !ink.bounded() || !transform.valid() || !math::is_finite(density) || density<=0 || density>8)return INVALID_RECT~;
    if(!original.width || !original.height)return;
    gpu::Quad preflight;
    if(!transform.is_identity() && !transform_sprite_quad(&preflight,original,transform,self.clip_bounds,self.clipping)!)return;
    double width=math::ceil((double)original.width*density*2);
    double height=math::ceil((double)original.height*density*2);
    if(width>image::WIDTH || height>image::HEIGHT)return svg::INVALID_SVG~;
    image::Owner raster=cache.rasterize(name,{(uint)width,(uint)height},svg::Mode.ALPHA)!;
    defer raster.release()!!;
    self.sprite(raster,original,ink,transform)!;
}
