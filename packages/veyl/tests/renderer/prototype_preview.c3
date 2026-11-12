// Capture the actual prototype through the production GPU pipeline, without a
// native window. Tile the existing bounded diagnostic; source geometry stays
// unchanged and all three triangle vertices translate together.
module gpu;
import waypoint, render::color, std::io, std::io::file;
fn void? preview(waypoint::Skin skin,waypoint::Screen screen,String output)
{
    waypoint::Session* session=mem::new(waypoint::Session); defer mem::free(session);
    session.init(true)!; defer session.dispose();
    waypoint::Model model=session.model.read(&session.app)!;
    model.skin=skin; model.screen=screen; session.publish(model)!;
    (void)session.refresh(true)!;
    const W=1160; const H=780; const TILE=512;
    char[] rgba=mem::new_array(char,W*H*4); defer mem::free(rgba);
    char[] tile=mem::new_array(char,TILE*TILE*4); defer mem::free(tile);
    Quad[] original=session.tree.quads()!;
    Quad[] shifted=mem::new_array(Quad,original.len); defer mem::free(shifted);
    Offscreen device; device.open(TILE,TILE)!; defer device.close()!!;
    for (uint y=0;y<H;y+=TILE) for (uint x=0;x<W;x+=TILE)
    {
        foreach (i,quad : original)
        {
            quad.x-=(float)x; quad.y-=(float)y;
            quad.shape_x-=(float)x; quad.shape_y-=(float)y;
            if (quad.image_mode==2)
            { quad.shape_width-=(float)x; quad.shape_height-=(float)y; quad.radius-=(float)x; quad.stroke-=(float)y; }
            shifted[i]=quad;
        }
        device.capture(shifted,tile,session.tree.text_pixels()!,session.tree.image_pixels()!,(color::Linear){0,0,0,1})!;
        uint width=x+TILE>W ? W-x : TILE; uint height=y+TILE>H ? H-y : TILE;
        for (uint row=0;row<height;row++) for (uint col=0;col<width*4;col++)
        { rgba[((y+row)*W+x)*4+col]=tile[row*TILE*4+col]; }
    }
    file::save(output,rgba)!;
    io::printfn("Prototype GPU preview: %s, %d production quads, 6 tiles, no window",output,original.len);
}
fn int main()
{
    if (catch error=preview(waypoint::Skin.GLACIER,waypoint::Screen.OVERVIEW,"build/windows-prototype/glacier-overview.rgba"))
    { io::eprintfn("Prototype GPU preview failed: %s",error); return 1; }
    if (catch error=preview(waypoint::Skin.COPPER,waypoint::Screen.LIBRARY,"build/windows-prototype/copper-library.rgba"))
    { io::eprintfn("Prototype GPU preview failed: %s",error); return 1; }
    return 0;
}
