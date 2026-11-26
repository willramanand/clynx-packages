// Owned physical primitives and exact sampler-neighbour patches. No source
// Atlas handle/native glyph object survives capture; checked pixels are copied.
module ui::views;
import ui @public,gpu,text,image,std::math;
fn void CachePackets.dispose(&self)
{ mem::free(self.quads); mem::free(self.patches); mem::free(self.bytes); mem::free(self.patch_for_quad); *self={}; }
fn CacheSkip? capture_cache_packets(ui::Scene* scene,uint first,uint last,CachePackets* output) @private
{CacheRange[1] range={{first,last}};return capture_cache_ranges(scene,range[..],output);}
fn CacheSkip? capture_cache_ranges(ui::Scene* scene,CacheRange[] ranges,CachePackets* output) @private
{
    if(!scene || !output || !ranges.len || ranges.len>CACHE_NODE_LIMIT || scene.count>scene.quads.len)return ui::INVALID_RECT~;
    uint[CACHE_QUAD_LIMIT] source_indices;uint count;
    foreach(ordinal,range:ranges)
    {
        if(range.first>range.last || range.last>(uint)scene.count)return ui::INVALID_RECT~;
        uint length=range.last-range.first;
        if(length)for(sz prior=0;prior<ordinal;prior++)
        {CacheRange earlier=ranges[prior];if(earlier.first<earlier.last && range.first<earlier.last && earlier.first<range.last)return ui::INVALID_RECT~;}
        if(length>CACHE_QUAD_LIMIT-count)return CacheSkip.QUAD_BUDGET;
        for(uint index=range.first;index<range.last;index++)source_indices[count++]=index;
    }
    CachePatch[CACHE_PATCH_LIMIT] patches; uint[CACHE_QUAD_LIMIT] mapping; uint patch_count=0; uint bytes=0;
    for (uint index=0;index<count;index++)
    {
        gpu::Quad quad=scene.quads[source_indices[index]];
        if (quad.image_mode!=0 && quad.image_mode!=1 && quad.image_mode!=7 && quad.image_mode!=8) continue;
        if (quad.image_mode==0 && quad.u==0 && quad.v==0 && ((!quad.uw && !quad.vh) || (quad.uw==1 && quad.vh==1))) continue;
        bool rgba=quad.image_mode==1 || quad.image_mode==7;
        image::Page source_page;
        if(rgba)source_page=scene.images.page(quad.image_page)!;
        uint width=rgba ? source_page.width : text::WIDTH; uint height=rgba ? source_page.height : text::HEIGHT;
        if (!math::is_finite(quad.u) || !math::is_finite(quad.v) || !math::is_finite(quad.uw) || !math::is_finite(quad.vh) || quad.u<0 || quad.v<0 || quad.uw<0 || quad.vh<0 || quad.u+quad.uw>(float)width || quad.v+quad.vh>(float)height) return gpu::INVALID_SCENE~;
        uint left=(uint)math::max(0.0f,math::floor(quad.u)-1); uint top=(uint)math::max(0.0f,math::floor(quad.v)-1);
        uint right=(uint)math::min((float)width,math::ceil(quad.u+quad.uw)+1); uint bottom=(uint)math::min((float)height,math::ceil(quad.v+quad.vh)+1);
        uint found=patch_count;
        foreach (p,patch : patches[:patch_count]) if (patch.x==left && patch.y==top && patch.width==right-left && patch.height==bottom-top && patch.image==rgba && patch.page==quad.image_page && patch.coverage==(quad.image_mode==7)) { found=(uint)p; break; }
        if (found==patch_count)
        {
            if (patch_count==CACHE_PATCH_LIMIT) return CacheSkip.PIXEL_BUDGET;
            uint area=(right-left)*(bottom-top)*(rgba ? 4 : 1);
            if (area>CACHE_PATCH_BYTES-bytes) return CacheSkip.PIXEL_BUDGET;
            patches[patch_count++]={left,top,right-left,bottom-top,bytes,rgba,quad.image_page,quad.image_mode==7}; bytes+=area;
        }
        mapping[index]=found+1;
    }
    CachePackets candidate;
    candidate.quads=mem::new_array(gpu::Quad,count);
    candidate.patch_for_quad=mem::new_array(uint,count);
    candidate.patches=mem::new_array(CachePatch,patch_count);
    candidate.bytes=mem::new_array(char,bytes);
    foreach (index,quad_index : source_indices[:count]) candidate.quads[index]=scene.quads[quad_index];
    foreach (index,value : mapping[:count]) candidate.patch_for_quad[index]=value;
    foreach (index,patch : patches[:patch_count])
    {
        candidate.patches[index]=patch;
        image::Page source_page;
        if(patch.image)source_page=scene.images.page(patch.page)!;
        uint channels=patch.image ? 4 : 1; uint stride=patch.image ? source_page.width : text::WIDTH;
        char[] source=patch.image ? source_page.pixels : scene.atlas.pixels[..];
        for (uint y=0;y<patch.height;y++) for (uint x=0;x<patch.width*channels;x++)
        { candidate.bytes[patch.offset+y*patch.width*channels+x]=source[((patch.y+y)*stride+patch.x)*channels+x]; }
    }
    *output=candidate; return CacheSkip.NONE;
}
struct PatchPlacement @private { uint x,y,page; }
fn bool pack_patch(CachePatch patch,uint width,uint height,uint* x,uint* y,uint* shelf,PatchPlacement* placement) @private
{
    if (patch.width>width || patch.height>height) return false;
    if (*x+patch.width>width) { *x=0; *y+=*shelf; *shelf=0; }
    if (*y+patch.height>height) return false;
    *placement={*x,*y,0}; *x+=patch.width; *shelf=math::max(*shelf,patch.height); return true;
}
fn bool? import_cache_packets(ui::Scene* scene,CachePackets* packets,gpu::Quad[]* output) @private
{
    PatchPlacement[CACHE_PATCH_LIMIT] placements;
    uint tx=scene.atlas.x; uint ty=math::max(scene.atlas.y,2U); uint ts=scene.atlas.shelf_height;
    uint ix=scene.images.x; uint iy=scene.images.y; uint ishelf=scene.images.shelf;
    image::Page[image::EXTRA_PAGE_LIMIT] pages=scene.images.extra;
    uint page_count=scene.images.extra_count;
    sz page_bytes=scene.images.extra_bytes;
    bool[image::EXTRA_PAGE_LIMIT] owned;
    defer {foreach(index,yes:owned)if(yes)mem::free(pages[index].pixels);}
    foreach (index,patch : packets.patches)
    {
        if(!patch.image)
        {
            if(!pack_patch(patch,text::WIDTH,text::HEIGHT,&tx,&ty,&ts,&placements[index]))return false;
            continue;
        }
        uint px=ix;uint py=iy;uint ps=ishelf;
        if(pack_patch(patch,image::WIDTH,image::HEIGHT,&px,&py,&ps,&placements[index]))
        {ix=px;iy=py;ishelf=ps;continue;}
        if(patch.coverage)return false;
        sz bytes=(sz)patch.width*patch.height*4;
        if(page_count==image::EXTRA_PAGE_LIMIT || patch.width>image::MAX_DIMENSION || patch.height>image::MAX_DIMENSION || bytes>image::EXTRA_PAGE_BYTES-page_bytes)return false;
        pages[page_count]={patch.width,patch.height,mem::new_array(char,bytes)};
        owned[page_count]=true;page_count++;page_bytes+=bytes;
        placements[index]={0,0,page_count};
    }
    gpu::Quad[] quads=mem::new_array(gpu::Quad,packets.quads.len); defer catch mem::free(quads);
    foreach (index,source : packets.quads)
    {
        gpu::Quad quad=source; uint patch_index=packets.patch_for_quad[index];
        if (patch_index)
        {
            CachePatch patch=packets.patches[patch_index-1]; PatchPlacement at=placements[patch_index-1];
            if(quad.image_mode==1 && quad.stop0)
            {
                // Source run shrinks to the copied patch (uv run plus one texel
                // margin), so filtering never reads texels the cache did not copy.
                float x0=math::max(quad.gradient_x,(float)patch.x); float y0=math::max(quad.gradient_y,(float)patch.y);
                float x1=math::min(quad.gradient_x+quad.stop0,(float)(patch.x+patch.width));
                float y1=math::min(quad.gradient_y+quad.stop1,(float)(patch.y+patch.height));
                quad.gradient_x=x0+(float)at.x-(float)patch.x; quad.gradient_y=y0+(float)at.y-(float)patch.y;
                quad.stop0=x1-x0; quad.stop1=y1-y0;
            }
            quad.u+=(float)at.x-(float)patch.x; quad.v+=(float)at.y-(float)patch.y;
            if(patch.image)quad.image_page=at.page;
        }
        quads[index]=quad;
    }
    gpu::validate_scene(quads,scene.atlas.pixels[..],scene.images.pixels[..],pages[:page_count])!;
    // Packing/UV checks finish before either destination Atlas changes.
    foreach (index,patch : packets.patches)
    {
        PatchPlacement at=placements[index]; uint channels=patch.image ? 4 : 1;
        uint stride=patch.image ? (at.page ? pages[at.page-1].width : image::WIDTH) : text::WIDTH;
        char[] target=patch.image ? (at.page ? pages[at.page-1].pixels : scene.images.pixels[..]) : scene.atlas.pixels[..];
        for (uint y=0;y<patch.height;y++) for (uint x=0;x<patch.width*channels;x++)
        { target[((at.y+y)*stride+at.x)*channels+x]=packets.bytes[patch.offset+y*patch.width*channels+x]; }
    }
    scene.atlas.x=tx; scene.atlas.y=ty; scene.atlas.shelf_height=ts;
    scene.images.x=ix; scene.images.y=iy; scene.images.shelf=ishelf;
    scene.images.extra=pages;scene.images.extra_count=page_count;scene.images.extra_bytes=page_bytes;owned={};
    *output=quads; return true;
}
