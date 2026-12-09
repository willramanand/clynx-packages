module text::backend;
import platform::windows::dwrite @public, text::unicode, text::geometry, text @public;
alias dw = module platform::windows::dwrite;
fn void Layout.close(&self)
{
    if (!self.state) return;
    dw::Layout* state = self.state;
    state.close(); mem::free(state); self.state = null;
}
fn bool Layout.open(&self, String value, float size) => self.open_font(value,size,{});
fn bool Layout.open_font(&self, String value, float size, text::Font font)
{
    text::Font? selected=text::canonical_font(font);
    if (catch selected) return false;
    if (self.state || value.len > 2048) return false;
    ushort[2048] wide;
    int length = value.len ? dw::to_utf16(65001, 8, value.ptr, (int)value.len, &wide[0], 2048) : 0;
    if (value.len && !length) return false;
    dw::Layout* state = mem::new(dw::Layout);
    self.state = state;
    if (!state.open_font(wide[:length], size,selected)) { self.close(); return false; }
    self.metrics = {state.metrics.trailing_width, state.metrics.height,state.baseline};
    self.overhang = {state.overhang.left, state.overhang.top, state.overhang.right, state.overhang.bottom};
    return true;
}
fn bool Layout.raster(&self, char[] bitmap, uint width, uint height, float x, float y,float scale=1)
{
    dw::Layout* state = self.state;
    return state && state.raster(bitmap, width, height, x, y,scale);
}
fn bool Layout.open_runs(&self,String value,float size,text::FontRuns runs)
{
    text::FontRuns? selected=runs.canonical(value); if (catch selected) return false;
    if (self.state || value.len>2048) return false;
    ushort[2048] wide; uint[text::FONT_RUN_LIMIT] lengths;
    int length=value.len ? dw::to_utf16(65001,8,value.ptr,(int)value.len,&wide[0],2048) : 0;
    if (value.len && !length) return false;
    uint offset=0; uint previous=0;
    foreach (i,entry : selected.entries[:selected.count])
    {
        offset+=entry.length; uint end=unicode::utf16_offset(value,offset)!!;
        lengths[i]=end-previous; previous=end;
    }
    dw::Layout* state=mem::new(dw::Layout); self.state=state;
    if (!state.open_runs(wide[:length],size,selected,lengths[:selected.count])) { self.close(); return false; }
    self.metrics={state.metrics.trailing_width,state.metrics.height,state.baseline};
    self.overhang={state.overhang.left,state.overhang.top,state.overhang.right,state.overhang.bottom};
    return true;
}
fn bool Layout.apply_boundaries(&self,String value,float size,uint[] bytes)
{
    dw::Layout* state=self.state;
    if (!state || bytes.len>text::FONT_RUN_LIMIT) return false;
    uint[text::FONT_RUN_LIMIT] lengths;
    uint offset=0; uint previous=0;
    foreach (i,length : bytes)
    {
        if (!length || length>value.len-offset) return false;
        offset+=length;
        uint? end=unicode::utf16_offset(value,offset); if (catch end) return false;
        lengths[i]=end-previous; previous=end;
    }
    if (offset!=value.len || !state.set_effects(lengths[:bytes.len],size)) return false;
    self.metrics={state.metrics.trailing_width,state.metrics.height,state.baseline};
    self.overhang={state.overhang.left,state.overhang.top,state.overhang.right,state.overhang.bottom};
    return true;
}
fn bool Layout.open_styled(&self,String value,float size,text::TextRuns runs)
{
    text::TextRuns? selected=runs.canonical(value); if (catch selected) return false;
    if (!self.open_runs(value,size,text::font_runs_for_styles(selected))) return false;
    text::TextRuns groups=text::glyph_groups(selected); uint[text::FONT_RUN_LIMIT] lengths;
    foreach (i,entry : groups.entries[:groups.count]) lengths[i]=entry.length;
    if (!self.apply_boundaries(value,size,lengths[:groups.count])) { self.close(); return false; }
    return true;
}
fn bool Layout.raster_layer(&self,char[] bitmap,uint width,uint height,float x,float y,uint layer,float scale=1)
{
    dw::Layout* state=self.state;
    return state && layer<state.effect_count && state.raster_effect(bitmap,width,height,x,y,(dw::Object*)&state.effects[layer],true,scale);
}
fn bool Layout.configure(&self,String value,text::LineOptions options)
{
    dw::Layout* state=self.state; if (!state || !options.valid()) return false;
    self.ascent=self.metrics.baseline; self.descent=self.metrics.height-self.metrics.baseline;
    uint? length=unicode::utf16_offset(value,(uint)value.len); if (catch length) return false;
    if (!state.apply_options(options,length)) return false;
    self.metrics={state.metrics.trailing_width,state.metrics.height,state.baseline};
    self.overhang={state.overhang.left,state.overhang.top,state.overhang.right,state.overhang.bottom};
    return true;
}
fn bool Layout.caret(&self, String value, uint byte_offset, geometry::Caret* output)
{
    dw::Layout* state = self.state;
    if (!state) return false;
    if (try offset = unicode::utf16_offset(value, byte_offset))
    {
        dw::HitMetrics hit;
        if (!state.position(offset, &output.x, &output.y, &hit)) return false;
        output.height = hit.height;
        if (state.uniform) { output.y=0; output.height=self.metrics.height; }
        return true;
    }
    return false;
}
fn bool Layout.hit(&self, String value, float x, float y, geometry::Hit* output)
{
    dw::Layout* state = self.state;
    if (!state) return false;
    dw::HitMetrics hit;
    int trailing;
    int inside;
    if (!state.point(x, y, &trailing, &inside, &hit)) return false;
    if (try offset = unicode::utf8_offset(value, hit.position + (trailing ? hit.length : 0)))
    {
        if (state.uniform) inside=x>=0 && x<self.metrics.trailing_width && y>=0 && y<self.metrics.height ? 1 : 0;
        *output = {offset, (bool)inside, (bool)trailing}; return true;
    }
    return false;
}
fn bool Layout.regions(&self, String value, uint start, uint end, geometry::Regions* output)
{
    dw::Layout* state = self.state;
    if (!state || start > end) return false;
    uint? first = unicode::utf16_offset(value, start);
    uint? last = unicode::utf16_offset(value, end);
    if (catch first) return false;
    if (catch last) return false;
    if (start == end) { *output = {}; return true; }
    dw::HitMetrics[64] metrics;
    uint count;
    if (!state.regions((uint)first, (uint)last - (uint)first, metrics[..], &count) || count > 64) return false;
    geometry::Regions candidate;
    candidate.count = count;
    for (uint i = 0; i < count; i++) candidate.storage[i] = {metrics[i].x, state.uniform ? 0.0f : metrics[i].y, metrics[i].width, state.uniform ? self.metrics.height : metrics[i].height};
    *output = candidate; return true;
}
