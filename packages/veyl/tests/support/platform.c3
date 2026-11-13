// Deterministic test-only backend. No project window, GPU or text backend. Standard-library threads use OS synchronization.
module platform;
fn OperatingSystem current() => OperatingSystem.WINDOWS;
fn Capabilities capabilities() => {};
import std::atomic;
tlocal uint local_thread;
uint next_thread = 1;
fn uint thread_id()
{
    if (!local_thread) local_thread = atomic::fetch_add(&next_thread, (uint)1);
    return local_thread;
}
fn ulong ticks() => 0;

module text::backend;
import text::geometry, text @public, font_fixture, render::color, std::math;
// Synthetic rich adapter for deterministic multi-layer failure/publication tests.
// Only the deliberately nonexistent probe family is accepted; no native evidence.
uint rich_calls;
uint rich_fail_layer=uint::max;
uint rich_region_count=1;
bool rich_reverse_regions;
uint wrap_calls,wrap_fail_call;
uint retained_raster_calls;
bool retained_raster_fail;
bool retained_caret_fail,retained_hit_fail,retained_regions_fail;
uint retained_open_calls,retained_configure_calls,retained_cluster_calls;
uint retained_boundary_calls;
bool retained_boundary_fail;
struct RichProbe
{
    text::TextRuns styles; uint metric_scalar; text::Font font; bool shape_probe,shape_ready;
    ShapeRun* shape_runs; text::ShapedGlyph* shape_glyphs; text::ShapedCounts shape_counts;
}
uint shape_capture_calls,shape_info_calls,shape_family_calls,shape_metric_calls,shape_closed;
bool shape_fail_capture,shape_full_capture,shape_fail_info,shape_fail_family,shape_fail_metrics;
bool shape_bad_info,shape_bad_family,shape_bad_metrics;
uint fallback_opened,fallback_closed;
bool fallback_fail;
fn bool FallbackData.open(&self,text::Font[] families)
{
    if (self.state || fallback_fail) return false;
    self.state=mem::new(char); fallback_opened++; return true;
}
fn void FallbackData.close(&self)
{ if (self.state) { mem::free(self.state); self.state=null; fallback_closed++; } }
fn bool Layout.open(&self, String value, float size) => false;
fn bool Layout.open_font(&self, String value, float size, text::Font font)
{
    retained_open_calls++; if (face_fail_layout) return false;
    if (!self.state && size==20 && (String)font.storage[:font.length]=="GPUI-C3-ShapedProbe")
    {
        RichProbe* probe=mem::new(RichProbe); probe.font=font; probe.shape_probe=true; self.state=probe;
        self.metrics={(float)value.len*12,20,16}; return true;
    }
    if (!self.state && math::is_finite(size) && size>0 && size<=128 && (String)font.storage[:font.length]=="GPUI-C3-MetricsProbe")
    {
        if (face_fail_layout || value.len!=1 || (value!="A" && value!="B" && value!="m" && value!="0")) return false;
        RichProbe* probe=mem::new(RichProbe); probe.metric_scalar=1; probe.font=font; self.state=probe;
        float width=value=="m" ? 20 : value=="0" ? 10 : value=="B" && text::sourced_fallbacks(font) ? 18 : 12;
        self.metrics={width*(size/20),size,size*0.8f}; face_layout_opened++; return true;
    }
    if (self.state || size!=20 || (value!="AB" && value!="ABAB") || (String)font.storage[:font.length]!="GPUI-C3-WrapProbe") return false;
    RichProbe* probe=mem::new(RichProbe); probe.font=font; self.state=probe; self.metrics={(float)value.len*12,20,16}; self.overhang={}; return true;
}
fn bool Layout.open_runs(&self,String value,float size,text::FontRuns runs) => false;
fn bool Layout.apply_boundaries(&self,String value,float size,uint[] lengths)
{
    retained_boundary_calls++;
    if (!self.state || retained_boundary_fail || lengths.len>text::FONT_RUN_LIMIT || !math::is_finite(size) || size<=0 || size>128) return false;
    uint total=0;
    foreach (length : lengths) { if (!length || length>value.len-total) return false; total+=length; }
    return total==value.len;
}
fn bool Layout.open_styled(&self,String value,float size,text::TextRuns runs)
{
    if (self.state || value != "AB" || size != 20 || !runs.count) return false;
    foreach (entry : runs.entries[:runs.count])
    { String family=(String)entry.font.storage[:entry.font.length]; if (family!="GPUI-C3-RichProbe" && family!="GPUI-C3-ColorProbe") return false; }
    RichProbe* probe=mem::new(RichProbe); probe.styles=runs;
    self.state=probe; self.metrics={24,20,16}; self.overhang={}; return true;
}
fn bool Layout.raster_layer(&self,char[] pixels,uint width,uint height,float x,float y,uint layer,float scale=1)
{
    if (!self.state || !math::is_finite(scale) || scale<=0 || scale>8) return false; rich_calls++;
    foreach (&byte : pixels) *byte=layer ? 200 : 120;
    return layer != rich_fail_layer;
}
// Explicit synthetic color provider; these masks are never native evidence.
uint color_fail_layer=uint::max;
uint color_raster_calls;
fn ColorResult Layout.color_layers(&self,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,color::Linear[] colors,uint palette,ColorLayerInfo[] output,uint* count,float scale=1)
{
    if (!self.state || value!="AB" || !colors.len || first>last || last>2 || !math::is_finite(scale) || scale<=0 || scale>8) return ColorResult.FAILED;
    RichProbe* probe=self.state; text::Font font=probe.styles.entries[0].font;
    if ((String)font.storage[:font.length]!="GPUI-C3-ColorProbe") return ColorResult.FAILED;
    uint needed=last-first;
    if (output.len<needed) return ColorResult.FULL;
    for (uint i=first;i<last;i++) output[i-first]={{math::floor((x+12*(float)i)*scale),math::floor(y*scale),12*scale,20*scale},i==0 ? (color::Linear){1,0,0,1} : colors[colors.len-1],i,i==0};
    *count=needed; return ColorResult.OK;
}
fn bool Layout.raster_color(&self,char[] bitmap,uint width,uint height,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,color::Linear[] colors,uint palette,uint ordinal,float scale=1)
{
    if (!self.state || value!="AB" || ordinal<first || ordinal>=last || ordinal>=2 || bitmap.len!=(sz)(width*height) || !math::is_finite(scale) || scale<=0 || scale>8) return false;
    color_raster_calls++;
    for (uint row=0;row<height;row++) for (uint col=0;col<width;col++)
    { if ((float)col>=(x+12*(float)ordinal)*scale && (float)col<(x+12*(float)ordinal+12)*scale && (float)row>=y*scale && (float)row<(y+20)*scale) bitmap[row*width+col]=(char)(ordinal ? 180 : 140); }
    return ordinal!=color_fail_layer;
}
fn bool Layout.configure(&self,String value,text::LineOptions options)
{
    retained_configure_calls++;
    if (!self.state || !options.valid()) return false;
    RichProbe* probe=self.state;
    if (probe.metric_scalar && face_fail_configure) return false;
    self.ascent=self.metrics.baseline; self.descent=self.metrics.height-self.metrics.baseline;
    self.metrics.trailing_width+=(probe.metric_scalar ? 1.0f : 2.0f)*options.tracking;
    if (options.height) { self.metrics.baseline+=(options.height-self.metrics.height)/2; self.metrics.height=options.height; }
    return true;
}
fn void Layout.close(&self)
{
    RichProbe* probe=self.state;
    if (probe && probe.metric_scalar) face_layout_closed++;
    if (probe)
    {
        mem::free(probe.shape_runs); mem::free(probe.shape_glyphs);
        if (probe.shape_ready) shape_closed++;
    }
    mem::free(self.state); self.state=null;
}
fn bool Layout.raster(&self, char[] pixels, uint width, uint height, float x, float y,float scale=1)
{
    RichProbe* probe=self.state;
    if (!probe || !probe.metric_scalar || pixels.len!=(sz)(width*height) || !math::is_finite(scale) || scale<=0 || scale>8) return false;
    retained_raster_calls++;
    for (uint row=0;row<height;row++) for (uint col=0;col<width;col++)
    { if ((float)col>=x*scale && (float)col<(x+self.metrics.trailing_width)*scale && (float)row>=y*scale && (float)row<(y+self.metrics.height)*scale) pixels[row*width+col]=150; }
    return !retained_raster_fail;
}
fn bool Layout.caret(&self, String value, uint offset, geometry::Caret* output)
{
    RichProbe* probe=self.state;
    if (!probe || retained_caret_fail) return false;
    if (!probe.metric_scalar && !probe.styles.count && (value=="AB" || value=="ABAB"))
    { if (offset>value.len) return false; *output={(float)offset*12,0,self.metrics.height}; return true; }
    if (!probe.metric_scalar || value.len!=1 || offset>1) return false;
    *output={offset ? self.metrics.trailing_width : 0,0,self.metrics.height}; return true;
}
fn bool Layout.hit(&self, String value, float x, float y, geometry::Hit* output)
{
    RichProbe* probe=self.state;
    if (!probe || retained_hit_fail) return false;
    if (!probe.metric_scalar && !probe.styles.count && (value=="AB" || value=="ABAB"))
    {
        float column=math::clamp(x,0.0f,self.metrics.trailing_width);
        uint offset=(uint)math::round(column/12);
        *output={offset,x>=0 && x<self.metrics.trailing_width && y>=0 && y<self.metrics.height,column>(float)(uint)(column/12)*12+6}; return true;
    }
    if (!probe.metric_scalar || value.len!=1) return false;
    *output={x>self.metrics.trailing_width/2 ? 1 : 0,x>=0 && x<=self.metrics.trailing_width && y>=0 && y<self.metrics.height,x>self.metrics.trailing_width/2}; return true;
}
fn bool Layout.regions(&self, String value, uint start, uint end, geometry::Regions* output)
{
    RichProbe* probe=self.state;
    if (retained_regions_fail) return false;
    if (probe && probe.metric_scalar && value.len==1)
    {
        if (start>end || end>1) return false;
        *output={};
        if (start!=end) { output.count=1; output.storage[0]={0,0,self.metrics.trailing_width,self.metrics.height}; }
        return true;
    }
    if (!self.state || (value!="AB" && value!="ABAB") || start>end || end>value.len) return false;
    *output={};
    if (start != end)
    {
        if (rich_region_count>64) return false;
        output.count=rich_region_count;
        foreach (i,&region : output.storage[:output.count])
        {
            uint ordinal=rich_reverse_regions ? output.count-1-(uint)i : (uint)i;
            *region={(float)start*12+(float)ordinal,0,(float)(end-start)*12,20};
        }
    }
    return true;
}
fn bool Layout.font_metrics(&self,text::FontMetrics* output) => false;
fn bool Layout.clusters(&self,String value,text::ShapedCluster[] output,uint* count)
{
    retained_cluster_calls++;
    if (!self.state || output.len<value.len) return false;
    RichProbe* probe=self.state;
    if (probe.shape_probe)
    {
        uint cursor;
        foreach (i,byte : value)
        {
            if ((byte&0xc0)==0x80) continue;
            uint length=byte<0x80 ? 1 : byte<0xe0 ? 2 : byte<0xf0 ? 3 : 4;
            output[cursor]={(uint)i,(uint)i+length,(float)cursor*12,12,false}; cursor++;
        }
        *count=cursor; return true;
    }
    if (probe.metric_scalar)
    {
        if (face_fail_clusters) return false;
        *count=1; output[0]={0,1,0,self.metrics.trailing_width,false}; return true;
    }
    foreach (i,byte : value) output[i]={(uint)i,(uint)i+1,(float)i*12,12,false};
    *count=(uint)value.len; return true;
}
fn bool Layout.raster_row(&self,char[] bitmap,uint width,uint height,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,uint layer=uint::max,float scale=1,float source_origin=0)
{
    if (!self.state || !math::is_finite(scale) || scale<=0 || scale>8) return false;
    wrap_calls++;
    if (layer!=uint::max)
    {
        rich_calls++;
        foreach (&byte : bitmap) *byte=(char)(120+layer);
        return wrap_calls!=wrap_fail_call && layer!=rich_fail_layer;
    }
    foreach (&byte : bitmap) *byte=(char)(100+wrap_calls);
    return wrap_calls!=wrap_fail_call;
}
fn bool Layout.row_bounds(&self,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,geometry::Rect* output,float scale=1,float source_origin=0)
{ if (!self.state || first>=last) return false; *output={x+clusters[visual[first]].x-source_origin,y,(float)(last-first)*12,20}; return true; }
fn bool Layout.character_metrics(&self,uint scalar,uint pixels,text::GlyphMeasurements* output) => false;
// Deterministic copied physical shaping. Failure never publishes staged state.
fn ShapeResult Layout.shaped_counts(&self,String value,text::ShapedCounts* output)
{
    RichProbe* probe=self.state;
    if (!probe) return ShapeResult.FAILED;
    if (!probe.shape_ready)
    {
        shape_capture_calls++;
        if (shape_fail_capture) return ShapeResult.FAILED;
        if (shape_full_capture) return ShapeResult.FULL;
        uint count;
        foreach (byte : value) if ((byte&0xc0)!=0x80) count++;
        if (count>text::SHAPED_RUN_LIMIT) return ShapeResult.FULL;
        if (count)
        {
            probe.shape_runs=mem::new_array(ShapeRun,count).ptr;
            probe.shape_glyphs=mem::new_array(text::ShapedGlyph,count).ptr;
        }
        uint cursor;
        foreach (i,byte : value)
        {
            if ((byte&0xc0)==0x80) continue;
            uint glyph=byte=='m' ? 5 : byte=='0' ? 4 : byte=='B' ? 3 : 2;
            probe.shape_runs[cursor]={0,cursor,1,20,cursor%2==1,false};
            probe.shape_glyphs[cursor]={{glyph},{(float)cursor*12,0},(uint)i,false}; cursor++;
        }
        probe.shape_counts={count ? 1 : 0,count,count}; probe.shape_ready=true;
    }
    *output=probe.shape_counts; return ShapeResult.OK;
}
fn ShapeRun[] Layout.shaped_runs(&self)
{ RichProbe* probe=self.state; if (!probe || !probe.shape_ready) return {}; return probe.shape_runs[:probe.shape_counts.runs]; }
fn text::ShapedGlyph[] Layout.shaped_glyphs(&self)
{ RichProbe* probe=self.state; if (!probe || !probe.shape_ready) return {}; return probe.shape_glyphs[:probe.shape_counts.glyphs]; }
fn bool Layout.shaped_font_info(&self,uint index,text::LineFontInfo* output)
{
    shape_info_calls++; RichProbe* probe=self.state;
    if (!probe || !probe.shape_ready || index>=probe.shape_counts.fonts || shape_fail_info) return false;
    *output={{1000,800,-200,0,-100,50,700,500,{50,0,900,700}},512,probe.font.weight,probe.font.slant,probe.font.stretch,false};
    if (shape_bad_info) output.metrics.units_per_em=0;
    return true;
}
fn uint Layout.shaped_font_family(&self,uint index,char[] output)
{
    shape_family_calls++; RichProbe* probe=self.state;
    if (!probe || !probe.shape_ready || index>=probe.shape_counts.fonts || shape_fail_family || output.len<probe.font.length) return 0;
    foreach (i,byte : probe.font.storage[:probe.font.length]) output[i]=byte;
    if (shape_bad_family) output[0]=0;
    return probe.font.length;
}
fn bool Layout.shaped_glyph_metrics(&self,uint font,uint glyph,text::GlyphMeasurements* output)
{
    shape_metric_calls++; RichProbe* probe=self.state;
    if (!probe || !probe.shape_ready || font>=probe.shape_counts.fonts || glyph>=512 || shape_fail_metrics) return false;
    float width=glyph==1 ? 300 : glyph==4 ? 500 : glyph==5 ? 1000 : 600;
    *output={glyph,width,0,glyph==1 ? (text::geometry::Rect){} : (text::geometry::Rect){50,0,width-100,700},glyph==0};
    if (shape_bad_metrics) output.bounds.width=-1;
    return true;
}
// Explicit test-only provider; no native font parsing or shaping is implied.
uint font_set_opened,font_set_closed;
bool font_set_fail;
bool font_set_fail_find;
uint font_set_find_calls;
bool font_names_probe_enabled;
String[] font_names_probe;
uint font_names_extra;
// Portable stub: `borrow` is accepted unchecked (no image/read-only memory test).
fn bool FontData.open(&self,char[] bytes,bool borrow=false)
{
    if (self.state || ((String)bytes != (String)font_fixture::NARROW[..] && (String)bytes != (String)font_fixture::WIDE[..])) return false;
    self.state=mem::new(char); return true;
}
fn bool FontData.open_sources(&self,FontData[] sources)
{
    if (self.state || font_set_fail || sources.len>65) return false;
    foreach (source : sources) if (!source.state) return false;
    bool system;
    foreach (source : sources) { char mode=*(char*)source.state; system=system || mode==3 || mode==4; }
    char* mode=mem::new(char); *mode=sources.len ? (system ? 4 : 2) : 1; self.state=mode; font_set_opened++; return true;
}
fn bool FontData.open_system(&self)
{
    if (self.state || font_set_fail) return false;
    char* mode=mem::new(char); *mode=3; self.state=mode; font_set_opened++; return true;
}
fn void FontData.close(&self)
{ if (self.state && *(char*)self.state) font_set_closed++; mem::free(self.state); self.state=null; }
fn uint FontData.family_count(&self)
{
    if (!self.state) return 0;
    char mode=*(char*)self.state;
    if (mode==3 && font_names_probe_enabled) return (uint)font_names_probe.len+font_names_extra;
    return mode==1 ? 0 : (mode==4 ? 2 : 1);
}
fn bool FontData.contains(&self,String name)
{
    if (!self.state || *(char*)self.state==1) return false;
    char mode=*(char*)self.state;
    if (mode==4) return name=="GPUI-C3-SystemProbe" || name=="GPUI-C3-TestFont";
    return name==(mode==3 ? "GPUI-C3-SystemProbe" : "GPUI-C3-TestFont");
}
fn bool FontData.find_family(&self,String name,bool* exists)
{
    font_set_find_calls++;
    if (!self.state || !exists || font_set_fail_find) return false;
    *exists=self.contains(name); return true;
}
fn uint FontData.family(&self,uint index,char[] output)
{
    if (index>=self.family_count()) return 0;
    char mode=*(char*)self.state;
    if (mode==3 && font_names_probe_enabled)
    {
        if (index>=font_names_probe.len) return 0;
        String selected=font_names_probe[index];
        if (output.len<selected.len) return 0;
        foreach (i,byte : selected) output[i]=byte;
        return (uint)selected.len;
    }
    String name=mode==3 || (mode==4 && !index) ? "GPUI-C3-SystemProbe" : "GPUI-C3-TestFont";
    if (output.len<name.len) return 0;
    foreach (i,byte : name) output[i]=byte;
    return (uint)name.len;
}

module image::backend;
import image;
fn Decoded? decode(char[] bytes, Format format, image::Limits limits, image::Cancel* cancel) => image::UNSUPPORTED_FORMAT~;

module input::keyboard::backend;
import input::keyboard;
fn void? capture(keyboard::Snapshot* output) => keyboard::UNAVAILABLE~;
module platform;
// Portable fallback: realtime threads run at normal priority.
fn bool realtime_threads_supported() => false;
fn bool elevate_current_thread_realtime() => false;
fn bool current_thread_realtime() => false;
