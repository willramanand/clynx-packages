// Original private selection adapter: retain whole-line shaping while moving
// complete clusters into visual rows. No native glyph pointers escape Draw.
module platform::windows::dwrite;
import std::math, platform::windows::dwrite::slots @public;
struct GlyphOffset { float advance,ascender; }
struct GlyphDescription { ushort* locale; ushort* string; uint length; ushort* clusters; uint position; }
const ROW_GLYPH_LIMIT=8192;
fn bool select_row_glyphs(GlyphRun* run,GlyphDescription* description,char[] included,char[] selected)
{
    if (!run || !description || !run.count || run.count>ROW_GLYPH_LIMIT || selected.len<run.count ||
        !run.indices || !run.advances || !description.clusters || !description.length ||
        description.position>included.len || description.length>included.len-description.position ||
        !math::is_finite(run.size) || run.size<=0) return false;
    char[ROW_GLYPH_LIMIT] boundaries;
    char[ROW_GLYPH_LIMIT] choices;
    for (uint i=0;i<description.length;i++)
    {
        uint glyph=description.clusters[i]; if (glyph>=run.count) return false;
        boundaries[glyph]=1;
        char choice=included[description.position+i]; if (choice>1) return false;
        // A selected row must contain all UTF16 units of each shaped cluster.
        char state=choice ? 2 : 1;
        if (choices[glyph] && choices[glyph]!=state) return false;
        choices[glyph]=state;
    }
    if (!boundaries[0]) return false;
    char choice=0;
    for (uint i=0;i<run.count;i++)
    {
        if (!math::is_finite(run.advances[i]) || math::abs(run.advances[i])>1000000) return false;
        if (run.offsets)
        {
            GlyphOffset offset=((GlyphOffset*)run.offsets)[i];
            if (!math::is_finite(offset.advance) || !math::is_finite(offset.ascender) || math::abs(offset.advance)>1000000 || math::abs(offset.ascender)>1000000) return false;
        }
        if (boundaries[i]) choice=choices[i]==2 ? 1 : 0;
        selected[i]=choice;
    }
    return true;
}
fn int row_glyphs(Callback* callback,float x,float y,uint measuring,GlyphRun* run,GlyphDescription* description)
{
    if (!run.count) return 0;
    char[ROW_GLYPH_LIMIT] selected;
    if (!select_row_glyphs(run,description,callback.included[:callback.included_length],selected[..])) return -2147024809;
    uint first=0; double advance=0;
    while (first<run.count)
    {
        if (!selected[first]) { advance+=(double)run.advances[first++]; continue; }
        uint end=first+1; while (end<run.count && selected[end]) end++;
        GlyphRun part=*run; part.count=end-first;
        part.indices=run.indices+first; part.advances=run.advances+first;
        part.offsets=run.offsets ? (void*)((GlyphOffset*)run.offsets+first) : null;
        // Preserve the original run coordinate until row-local cancellation.
        // Passing destination-source through Draw first loses fractional phase.
        double origin=(double)x+((run.bidi&1) ? -advance : advance)-(double)callback.row_source_origin+(double)callback.row_destination_x;
        if (!math::is_finite(origin) || math::abs(origin)>1000000) return -2147024809;
        int status=draw_part(callback,(float)origin,y,measuring,&part); if (status<0) return status;
        while (first<end) advance+=(double)run.advances[first++];
    }
    return 0;
}
fn bool Layout.raster_row(&self,char[] bitmap,uint width,uint height,float x,float y,char[] included,Object* effect=null,bool filtering=false,float scale=1,float source_origin=0)
{
    if (!self.layout || !included.len || included.len>2048 || !width || !height || width>2048 || height>1024 || bitmap.len!=(sz)(width*height) || !math::is_finite(x) || !math::is_finite(y)) return false;
    if(!math::is_finite(scale)||scale<=0||scale>8||!math::is_finite(source_origin))return false;
    Callback callback={.table=&callback_table,.factory=self.factory,.bitmap=bitmap.ptr,.width=width,.height=height,.refs=1,.active=true,.included=included.ptr,.included_length=(uint)included.len,.effect=effect,.filtering=filtering,.raster_scale=scale,.row_destination_x=x,.row_source_origin=source_origin};
    int status=((Draw)self.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(self.layout,null,&callback,0,y);
    callback.active=false;
    return status>=0 && !callback.draw_error && callback.refs==1;
}
fn bool Layout.row_bounds(&self,float x,float y,char[] included,Rect* output,float scale=1,float source_origin=0)
{
    if (!self.layout || !included.len || included.len>2048 || !math::is_finite(x) || !math::is_finite(y)) return false;
    if(!math::is_finite(scale)||scale<=0||scale>8||!math::is_finite(source_origin))return false;
    Callback callback={.table=&callback_table,.factory=self.factory,.refs=1,.active=true,.included=included.ptr,.included_length=(uint)included.len,.measuring=true,.raster_scale=scale,.row_destination_x=x,.row_source_origin=source_origin};
    int status=((Draw)self.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(self.layout,null,&callback,0,y);
    callback.active=false;
    if (status<0 || callback.draw_error<0 || callback.refs!=1) return false;
    *output=callback.ink; return true;
}

module text::backend;
import text, text::unicode, text::geometry, platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn bool row_mask(String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,char[] included,uint* count) @private
{
    if (first>last || last>visual.len || clusters.len>2048 || value.len>2048 || included.len<2048) return false;
    uint? length=unicode::utf16_offset(value,(uint)value.len); if (catch length) return false;
    for (uint i=first;i<last;i++)
    {
        if (visual[i]>=clusters.len) return false;
        text::ShapedCluster cluster=clusters[visual[i]];
        uint? start=unicode::utf16_offset(value,cluster.start); if (catch start) return false;
        uint? end=unicode::utf16_offset(value,cluster.end); if (catch end) return false;
        if (start>=end || end>length) return false;
        for (uint j=start;j<end;j++) included[j]=1;
    }
    *count=length; return true;
}
fn bool Layout.raster_row(&self,char[] bitmap,uint width,uint height,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,uint layer=uint::max,float scale=1,float source_origin=0)
{
    dw::Layout* state=self.state; if (!state) return false;
    char[2048] included; uint length;
    if (!row_mask(value,clusters,visual,first,last,included[..],&length)) return false;
    if (layer!=uint::max && layer>=state.effect_count) return false;
    dw::Object* effect=layer==uint::max ? null : (dw::Object*)&state.effects[layer];
    return state.raster_row(bitmap,width,height,x,y,included[:length],effect,layer!=uint::max,scale,source_origin);
}
fn bool Layout.row_bounds(&self,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,geometry::Rect* output,float scale=1,float source_origin=0)
{
    dw::Layout* state=self.state; if (!state) return false;
    char[2048] included; uint length;
    if (!row_mask(value,clusters,visual,first,last,included[..],&length)) return false;
    dw::Rect bounds;
    if (!state.row_bounds(x,y,included[:length],&bounds,scale,source_origin)) return false;
    *output={(float)bounds.left/scale,(float)bounds.top/scale,(float)(bounds.right-bounds.left)/scale,(float)(bounds.bottom-bounds.top)/scale};
    return true;
}
