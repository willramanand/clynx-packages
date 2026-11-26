// Capture the actual prototype through the production GPU pipeline, without a
// native window. Tile the existing bounded diagnostic; source geometry stays
// unchanged and all three triangle vertices translate together.
module gpu;
import waypoint, render::color, wgpu::raw @public, std::io, std::io::file, std::math;
const TILE=512;
// Optional Auto|DX12|Vulkan argument; no argument keeps the default adapter.
PixelBackend preview_backend;
fn bool image_uv_tie(Quad[] quads,uint x,uint y)
{
    double px=(double)x+0.5; double py=(double)y+0.5;
    foreach(q:quads)
    {
        if(q.image_mode!=1 || q.width<=0 || q.height<=0 || px<q.x || py<q.y || px>=(double)q.x+q.width || py>=(double)q.y+q.height)continue;
        double u=(double)q.u+(px-q.x)*q.uw/q.width;
        double v=(double)q.v+(py-q.y)*q.vh/q.height;
        // Narrow nearest-image sampling ambiguity only; text masks never enter
        // this branch. Keep both captures and all locations for review.
        if(math::abs(u-math::round(u))<0.0001 || math::abs(v-math::round(v))<0.0001)return true;
    }
    return false;
}
// Two different tile origins must produce the same physical pixels, so a
// boundary cannot hide a clipping/UV/shape-origin regression in a screenshot.
fn void? capture_preview(waypoint::Session* session,Offscreen* device,char[] rgba,int offset)
{
    int width=(int)session.size.width; int height=(int)session.size.height;
    char[] tile=mem::new_array(char,TILE*TILE*4); defer mem::free(tile);
    Quad[] original=session.tree.quads()!;
    Quad[] shifted=mem::new_array(Quad,original.len); defer mem::free(shifted);
    for (int y=offset;y<height;y+=TILE) for (int x=offset;x<width;x+=TILE)
    {
        foreach (i,quad : original)
        {
            quad.x-=(float)x; quad.y-=(float)y;
            // Subpixel/grayscale glyphs (image_mode 7/8) keep zero shape lanes.
            if (quad.image_mode!=7 && quad.image_mode!=8) { quad.shape_x-=(float)x; quad.shape_y-=(float)y; }
            if (quad.image_mode==2)
            { quad.shape_width-=(float)x; quad.shape_height-=(float)y; quad.radius-=(float)x; quad.stroke-=(float)y; }
            shifted[i]=quad;
        }
        device.capture(shifted,tile,session.tree.text_pixels()!,session.tree.image_pixels()!,(color::Linear){0,0,0,1},session.tree.image_pages()!)!;
        int left=math::max(0,x); int top=math::max(0,y);
        int right=math::min(width,x+TILE); int bottom=math::min(height,y+TILE);
        for (int row=top;row<bottom;row++) for (int col=left;col<right;col++) for (uint channel=0;channel<4;channel++)
        { rgba[((sz)row*width+col)*4+channel]=tile[((sz)(row-y)*TILE+col-x)*4+channel]; }
    }
}
fn void? preview(waypoint::Skin skin,waypoint::Screen screen,String[] outputs)
{
    waypoint::Session* session=mem::new(waypoint::Session); defer mem::free(session);
    session.init(true)!; defer session.dispose();
    waypoint::Model model=session.model.read(&session.app)!;
    model.skin=skin; model.screen=screen; session.publish(model)!;
    float[4] densities={1,1.5,2,1};
    char[] first; defer mem::free(first);
    foreach (i,density : densities)
    {
        // Each density stays below the diagnostic's64-readback lifetime bound.
        Offscreen device; open_offscreen_backend(&device,TILE,TILE,preview_backend)!; defer device.close()!!;
        session.monitor_scale(density,{(uint)(1160*density),(uint)(780*density)})!;
        (void)session.refresh(true)!;
        sz bytes=(sz)session.size.width*session.size.height*4;
        char[] rgba=mem::new_array(char,bytes); defer mem::free(rgba);
        char[] overlap=mem::new_array(char,bytes); defer mem::free(overlap);
        capture_preview(session,&device,rgba,0)!;
        capture_preview(session,&device,overlap,-TILE/2)!;
        uint maximum=0; sz differences=0; sz image_ties=0;
        foreach (index,value : rgba)
        {
            uint delta=(uint)math::abs((int)value-(int)overlap[index]);
            maximum=math::max(maximum,delta);
            if(delta>1)
            {
                if(image_uv_tie(session.tree.quads()!,(uint)((index/4)%session.size.width),(uint)((index/4)/session.size.width))) { image_ties++; }
                else { differences++; }
            }
        }
        if(differences)
        {
            file::save("build/windows-prototype/tile-grid-reference.rgba",rgba)!;
            file::save("build/windows-prototype/tile-grid-offset.rgba",overlap)!;
            io::eprintfn("Tile difference: scale %f, %dx%d, %d channels, maximum %d",density,session.size.width,session.size.height,differences,maximum);
            uint reported=0;
            foreach(index,value:rgba)
            {
                if(math::abs((int)value-(int)overlap[index])<=1)continue;
                io::eprintfn("Tile pixel: %d,%d channel %d values %d/%d",(index/4)%session.size.width,(index/4)/session.size.width,index%4,value,overlap[index]);
                if(++reported==16)break;
            }
        }
        waypoint::ensure(!differences,"Changing GPU tile origins preserves every channel within one quantization step");
        if (!i) { first=mem::new_array(char,bytes); foreach(index,value:rgba) first[index]=value; }
        if (i==3)
        {
            waypoint::ensure(first.len==rgba.len,"Return96dpi preserves frame extent");
            foreach(index,value:rgba) waypoint::ensure(value==first[index],"Return96dpi reproduces every original GPU pixel");
        }
        else
        {
            file::save(outputs[i],rgba)!;
            char[512] name; String diagnostic=(String)io::bprintf(&name,"%s.tile-offset.rgba",outputs[i])!;
            file::save(diagnostic,overlap)!;
        }
        io::printfn("Prototype GPU DPI preview: %f scale, %dx%d, %d production quads, max tile delta %d, strict changed channels %d, permitted integer-image-UV channels %d, return96 %s, no window",density,session.size.width,session.size.height,session.tree.quads()!.len,maximum,differences+image_ties,image_ties,i==3?"exact":"pending");
    }
}
fn int main(String[] args)
{
    if (args.len>2) return 2;
    if (args.len==2)
    {
        switch (args[1])
        {
            case "Auto": preview_backend={};
            case "DX12": preview_backend.backend=wgpu::raw::BACKEND_TYPE_D3_D12;
            case "Vulkan": preview_backend.backend=wgpu::raw::BACKEND_TYPE_VULKAN;
            default: return 2;
        }
    }
    String[3] glacier={"build/windows-prototype/glacier-overview.rgba","build/windows-prototype/glacier-overview-144dpi.rgba","build/windows-prototype/glacier-overview-192dpi.rgba"};
    String[3] copper={"build/windows-prototype/copper-library.rgba","build/windows-prototype/copper-library-144dpi.rgba","build/windows-prototype/copper-library-192dpi.rgba"};
    if (catch error=preview(waypoint::Skin.GLACIER,waypoint::Screen.OVERVIEW,glacier[..]))
    { io::eprintfn("Prototype GPU preview failed: %s",error); return 1; }
    if (catch error=preview(waypoint::Skin.COPPER,waypoint::Screen.LIBRARY,copper[..]))
    { io::eprintfn("Prototype GPU preview failed: %s",error); return 1; }
    return 0;
}
