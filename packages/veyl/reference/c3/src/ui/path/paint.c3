module ui;
import ui::path @public, gpu @public, std::math;
alias paths=module ui::path;
fn gpu::Quad? path_quad(Scene* scene,paths::Triangle t,paths::Point origin,Color color) @private
{
    t.a.x+=origin.x; t.a.y+=origin.y; t.b.x+=origin.x; t.b.y+=origin.y; t.c.x+=origin.x; t.c.y+=origin.y;
    if (!paths::point_valid(t.a) || !paths::point_valid(t.b) || !paths::point_valid(t.c)) return INVALID_RECT~;
    float left=math::min(t.a.x,math::min(t.b.x,t.c.x)); float top=math::min(t.a.y,math::min(t.b.y,t.c.y));
    float right=math::max(t.a.x,math::max(t.b.x,t.c.x)); float bottom=math::max(t.a.y,math::max(t.b.y,t.c.y));
    Rect rect={left,top,right-left,bottom-top};
    if (scene.clipping) rect=rect.intersection(scene.clip_bounds)!;
    return {.x=rect.x,.y=rect.y,.width=rect.width,.height=rect.height,.r=color.r,.g=color.g,.b=color.b,.a=color.a,
        .shape_x=t.a.x,.shape_y=t.a.y,.shape_width=t.b.x,.shape_height=t.b.y,.radius=t.c.x,.stroke=t.c.y,.image_mode=2};
}
fn void? Scene.path(&self,paths::Path path,paths::Point origin,Color color)
{
    paths::Resource* mesh=paths::resource(path)!;
    if (!math::is_finite(origin.x) || !math::is_finite(origin.y) || !math::is_finite(color.r) || !math::is_finite(color.g) || !math::is_finite(color.b) || !math::is_finite(color.a)) return INVALID_RECT~;
    sz needed=0;
    foreach (triangle : mesh.triangles)
    {
        gpu::Quad quad=path_quad(self,triangle,origin,color)!;
        if (quad.width && quad.height) needed++;
    }
    if (self.count > self.quads.len || needed > self.quads.len-self.count) return SCENE_FULL~;
    foreach (triangle : mesh.triangles)
    {
        gpu::Quad quad=path_quad(self,triangle,origin,color)!!;
        if (quad.width && quad.height) self.quads[self.count++]=quad;
    }
}
