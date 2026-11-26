module ui;
import ui::path @public,text @public,gpu,platform,std::math;
alias aa=module ui::path;
const PATH_AA_PLACEMENTS=64;
// Numerical resource identity is copied while the source is checked. Placement
// lookup never follows a source registry pointer after the source is retired.
struct PathAASourceKey @private { uptr address; ulong registry; uint slot; ulong generation; }
struct PathAAPlacementKey @private { PathAASourceKey source; ulong epoch,serial; aa::AAKey raster; }
struct PathAAPlacement @private { PathAAPlacementKey key; uint x,y,width,height; }
struct PathAAPlacementCache @private { Scene* anchor; ulong reset_serial,uploads,hits; uint count; PathAAPlacement[PATH_AA_PLACEMENTS] entries; }
struct PathAAPlacementInfo { uint placements; ulong uploads,hits; }
fn bool same_aa_placement(PathAAPlacementKey a,PathAAPlacementKey b) @private
{
    return a.source.address==b.source.address && a.source.registry==b.source.registry && a.source.slot==b.source.slot && a.source.generation==b.source.generation &&
        a.epoch==b.epoch && a.serial==b.serial && aa::same_aa_key(a.raster,b.raster);
}
fn PathAASourceKey? path_aa_source(aa::Path path) @private
{aa::WeakPath weak=path.downgrade()!;return {(uptr)weak.token.registry,weak.token.registry_identity,weak.token.slot,weak.token.generation};}
fn void? path_aa_scene_ok(Scene* scene) @private
{
    if(scene.count<0 || scene.count>scene.quads.len)return SCENE_FULL~;
    if(scene.path_aa_cache.anchor && scene.path_aa_cache.anchor!=scene)return aa::STALE_AA_SCENE~;
    if(scene.path_aa_cache.count>PATH_AA_PLACEMENTS)return INVALID_RECT~;
}
fn PathAAPlacementInfo? Scene.path_aa_cache_info(&self)
{
    path_aa_scene_ok(self)!;
    return {self.path_aa_cache.reset_serial==self.atlas.reset_serial ? self.path_aa_cache.count : 0,self.path_aa_cache.uploads,self.path_aa_cache.hits};
}
// origin is logical; scale turns it and the clip into device pixels. Cached
// masks, output quads and UV extents are physical and are never stretched by
// Tree's final conversion. CustomContext supplies its actual Tree scale.
// Initialize the shared A8 Atlas first (Scene.reset_text, automatic in Tree).
fn void? Scene.path_aa(&self,aa::Path path,aa::Point origin,Color color,float scale=1) @noinline
{
    aa::Resource* source=aa::resource(path)!;
    path_aa_scene_ok(self)!;
    if(!color.bounded() || !math::is_finite(origin.x) || !math::is_finite(origin.y) || !math::is_finite(scale) || scale<=0 || scale>8 || (self.clipping && !self.clip_bounds.valid()))return INVALID_RECT~;
    double x=(double)origin.x*scale;double y=(double)origin.y*scale;
    if(!math::is_finite(x) || !math::is_finite(y) || math::abs(x)>1000000 || math::abs(y)>1000000)return INVALID_RECT~;
    double left=x+(double)source.bounds.x*scale;double top=y+(double)source.bounds.y*scale;
    double right=left+(double)source.bounds.width*scale;double bottom=top+(double)source.bounds.height*scale;
    if(math::abs(left)>1000000 || math::abs(top)>1000000 || math::abs(right)>1000000 || math::abs(bottom)>1000000)return INVALID_RECT~;
    Rect clip={self.clip_bounds.x*scale,self.clip_bounds.y*scale,self.clip_bounds.width*scale,self.clip_bounds.height*scale};
    if(self.clipping && !clip.valid())return INVALID_RECT~;
    if(!source.triangles.len || !color.a)return;
    Rect conservative={(float)math::floor(left)-1,(float)math::floor(top)-1,(float)(math::ceil(right)-math::floor(left)+2),(float)(math::ceil(bottom)-math::floor(top)+2)};
    if(self.clipping){Rect visible=conservative.intersection(clip)!;if(!visible.width || !visible.height)return;}
    if(self.count==self.quads.len)return SCENE_FULL~;
    text::glyph_atlas_ok(&self.atlas)!;
    if(!self.atlas.reset_serial)return text::INVALID_TEXT~;
    int anchor_x=(int)math::floor(x);int anchor_y=(int)math::floor(y);
    float phase_x=(float)(x-math::floor(x));float phase_y=(float)(y-math::floor(y));
    if(phase_x>=1){anchor_x++;phase_x=0;}if(phase_y>=1){anchor_y++;phase_y=0;}
    if(!phase_x)phase_x=0;if(!phase_y)phase_y=0;
    aa::AAKey raster={scale,phase_x,phase_y};
    aa::AAPlan* plan=mem::new(aa::AAPlan);defer{plan.dispose();mem::free(plan);}
    aa::stage_aa(source,raster,plan)!;
    aa::AAMask* mask=plan.mask;
    uint w=mask.info.width;uint h=mask.info.height;
    if(w>text::WIDTH || h>text::HEIGHT || mask.pixels.len!=(usz)w*h)return aa::INVALID_PATH~;
    Rect original={(float)anchor_x+(float)mask.info.x,(float)anchor_y+(float)mask.info.y,(float)w,(float)h};
    if(!original.valid() || math::abs(original.x)>1000000 || math::abs(original.y)>1000000 || math::abs(original.x+original.width)>1000000 || math::abs(original.y+original.height)>1000000)return INVALID_RECT~;
    Rect bounds=self.clipping ? original.intersection(clip)! : original;
    if(!bounds.width || !bounds.height)return;
    PathAAPlacementKey key={path_aa_source(path)!,aa::aa_epoch(&source.aa),mask.serial,raster};
    PathAAPlacementCache* cache=&self.path_aa_cache;
    uint used=cache.reset_serial==self.atlas.reset_serial ? cache.count : 0;
    uint index=used;bool found=false;
    foreach(i,entry:cache.entries[:used])if(same_aa_placement(entry.key,key)){index=(uint)i;found=true;break;}
    uint px;uint py;uint next_x=self.atlas.x;uint next_y=self.atlas.y;uint shelf=self.atlas.shelf_height;
    if(found)
    {
        PathAAPlacement entry=cache.entries[index];px=entry.x;py=entry.y;
        if(entry.width!=w || entry.height!=h || px>text::WIDTH || py>text::HEIGHT || w>text::WIDTH-px || h>text::HEIGHT-py)return aa::INVALID_PATH~;
        if(cache.hits==ulong::max)return aa::AA_IDENTITY_EXHAUSTED~;
    }
    else
    {
        if(used==PATH_AA_PLACEMENTS)return text::TEXT_FULL~;
        if(cache.uploads==ulong::max)return aa::AA_IDENTITY_EXHAUSTED~;
        if(next_x>text::WIDTH || next_y>text::HEIGHT || shelf>text::HEIGHT-next_y)return text::INVALID_TEXT~;
        if(w>text::WIDTH-next_x){next_x=0;next_y+=shelf;shelf=0;}
        if(h>text::HEIGHT-next_y)return text::TEXT_FULL~;
        px=next_x;py=next_y;next_x+=w;shelf=math::max(shelf,h);
    }
    gpu::Quad quad={.x=bounds.x,.y=bounds.y,.width=bounds.width,.height=bounds.height,
        .r=color.r,.g=color.g,.b=color.b,.a=color.a,.u=(float)px+bounds.x-original.x,.v=(float)py+bounds.y-original.y,.uw=bounds.width,.vh=bounds.height};
    // No fallible operation follows: cache eviction/hit counters, Atlas bytes /
    // shelf / placement, and visible quad publication commit together.
    if(!found)
    {
        for(uint row=0;row<h;row++)for(uint col=0;col<w;col++)self.atlas.pixels[(py+row)*text::WIDTH+px+col]=mask.pixels[row*w+col];
        self.atlas.x=next_x;self.atlas.y=next_y;self.atlas.shelf_height=shelf;
        cache.entries[used]={key,px,py,w,h};cache.count=used+1;cache.uploads++;
    }
    else {cache.count=used;cache.hits++;}
    cache.anchor=self;cache.reset_serial=self.atlas.reset_serial;
    aa::commit_aa(plan);
    self.quads[self.count]=quad;self.device_quads[self.count]=true;self.count++;
}
