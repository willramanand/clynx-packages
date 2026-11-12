// Private SDK ABI and selected GPUI COLR translation contracts. Zed Industries,
// Apache-2.0; Microsoft declarations pinned by tools/bindings/dwrite.py.
module platform::windows::dwrite @private;
import text, text::backend @public, platform::windows::dwrite::slots @public, render::color, std::math;
struct NativePoint { float x,y; }
struct NativeColor { float r,g,b,a; }
struct NativeColorRun
{
    GlyphRun run; GlyphDescription* description; float x,y;
    NativeColor color; ushort palette;
}
struct NativeColorRun1 { NativeColorRun base; uint format,measuring; }
alias TranslateColor=fn int(Object*,NativePoint,GlyphRun*,GlyphDescription*,uint,uint,Matrix*,uint,Object**);
alias MoveColor=fn int(Object*,int*);
alias CurrentColor=fn int(Object*,NativeColorRun1**);
Guid factory4_guid={0x4b0b5bd3,0x0797,0x4549,{0x8a,0xc5,0xfe,0x91,0x5c,0xc5,0x38,0x56}};
Guid color_enumerator1_guid={0x7c5f86da,0xc7a1,0x4f05,{0xb8,0xe1,0x55,0xa1,0x79,0xfe,0x5a,0x35}};
const int COLOR_ABSENT=-2003283956; // SDK HRESULT 0x8898500c.
const uint COLOR_FORMATS=7; // TRUETYPE | CFF | COLR; retain ordinary mixed glyphs.
const int COLOR_FULL=-2147024882;
struct ColorContext @private
{
    backend::ColorLayerInfo[text::COLOR_LAYER_LIMIT] layers;
    Object*[text::FONT_RUN_LIMIT] effects; color::Linear[text::FONT_RUN_LIMIT] colors;
    color::Linear foreground;
    uint group_count,palette,capacity,count,ordinal,target;
    bool collecting,rastered;
}
fn bool Layout.enable_colors(&self)
{
    if (self.color_factory) return true;
    if (!self.factory) return false;
    int status=((QueryObject)self.factory.table[0])(self.factory,&factory4_guid,&self.color_factory);
    if (!acquired(status,self.color_factory)) { release(&self.color_factory); return false; }
    return true;
}
fn bool color_foreground(ColorContext* context,Object* effect) @private
{
    for (uint i=0;i<context.group_count;i++)
    { if (context.effects[i]==effect) { context.foreground=context.colors[i]; return true; } }
    return false;
}
fn bool valid_color_run(GlyphRun* run) @private
{
    if (!run || !run.face || !run.indices || !run.count || run.count>ROW_GLYPH_LIMIT || !math::is_finite(run.size) || run.size<=0 || run.size>1000000) return false;
    for (uint i=0;i<run.count;i++)
    {
        if (run.advances && (!math::is_finite(run.advances[i]) || math::abs(run.advances[i])>1000000)) return false;
        if (run.offsets)
        {
            GlyphOffset offset=((GlyphOffset*)run.offsets)[i];
            if (!math::is_finite(offset.advance) || !math::is_finite(offset.ascender) || math::abs(offset.advance)>1000000 || math::abs(offset.ascender)>1000000) return false;
        }
    }
    return true;
}
fn int color_piece(Callback* callback,GlyphRun* run,float x,float y,uint measuring,color::Linear ink,bool palette) @private
{
    ColorContext* context=callback.colors;
    if (!run || !run.count) return 0;
    if (!valid_color_run(run) || !ink.bounded() || !math::is_finite(x) || !math::is_finite(y)) return -2147024809;
    if (context.ordinal==4096) return COLOR_FULL;
    uint ordinal=context.ordinal++;
    if (context.collecting)
    {
        Callback probe={.factory=callback.factory,.measuring=true,.raster_scale=callback_scale(callback)};
        int status=analyse_glyphs(&probe,x,y,measuring,run); if (status<0) return status;
        if (!probe.has_ink) return 0;
        if (context.count==context.capacity) return COLOR_FULL;
        Rect bounds=probe.ink;
        context.layers[context.count++]={
            {(float)bounds.left,(float)bounds.top,(float)(bounds.right-bounds.left),(float)(bounds.bottom-bounds.top)},ink,ordinal,palette};
        return 0;
    }
    if (context.target!=ordinal) return 0;
    int status=analyse_glyphs(callback,x,y,measuring,run);
    if (status>=0) context.rastered=true;
    return status;
}
fn int color_glyphs(Callback* callback,float x,float y,uint measuring,GlyphRun* run) @private
{
    ColorContext* context=callback.colors;
    Object* enumerator; defer release(&enumerator);
    int status=((TranslateColor)callback.color_factory.table[slots::IDWRITEFACTORY4_TRANSLATECOLORGLYPHRUN])(
        callback.color_factory,{x,y},run,null,COLOR_FORMATS,measuring,null,context.palette,&enumerator);
    bool opened=acquired(status,enumerator);
    if (status==COLOR_ABSENT) return color_piece(callback,run,x,y,measuring,context.foreground,false);
    if (!opened) return status<0 ? status : -2147467259;
    uint pieces=0;
    while (true)
    {
        int next;
        status=((MoveColor)enumerator.table[slots::IDWRITECOLORGLYPHRUNENUMERATOR_MOVENEXT])(enumerator,&next);
        if (status<0) return status;
        if (!next) return pieces ? 0 : -2147467259;
        if (++pieces>4096) return COLOR_FULL;
        NativeColorRun1* layer;
        status=((CurrentColor)enumerator.table[slots::IDWRITECOLORGLYPHRUNENUMERATOR1_GETCURRENTRUN])(enumerator,&layer);
        if (status<0 || !layer) return status<0 ? status : -2147467259;
        bool colr=(layer.format&~3u)==4;
        if (!colr && layer.format!=1 && layer.format!=2) return -2147467259;
        bool palette=colr && layer.base.palette!=65535;
        color::Linear ink=context.foreground;
        if (palette)
        {
            NativeColor native=layer.base.color;
            color::Linear encoded={native.r,native.g,native.b,native.a};
            if (!encoded.bounded()) return -2147024809;
            ink={color::decode_channel(native.r),color::decode_channel(native.g),color::decode_channel(native.b),native.a};
        }
        status=color_piece(callback,&layer.base.run,layer.base.x,layer.base.y,layer.measuring,ink,palette);
        if (status<0) return status;
    }
}
fn int draw_part(Callback* callback,float x,float y,uint measuring,GlyphRun* run)
{
    if (callback.colors) return color_glyphs(callback,x,y,measuring,run);
    return analyse_glyphs(callback,x,y,measuring,run);
}
fn bool color_context(Layout* layout,color::Linear[] colors,uint palette,ColorContext* context) @private
{
    if (!layout.layout || !layout.enable_colors() || colors.len!=layout.effect_count || colors.len>text::FONT_RUN_LIMIT || palette>65535) return false;
    context.group_count=(uint)colors.len; context.palette=palette;
    foreach (i,ink : colors)
    {
        if (!ink.bounded()) return false;
        context.colors[i]=ink; context.effects[i]=(Object*)&layout.effects[i];
    }
    return true;
}
fn int Layout.collect_colors(&self,float x,float y,char[] included,color::Linear[] colors,uint palette,backend::ColorLayerInfo[] output,uint* count,float scale=1)
{
    if (!count || !included.len || included.len>2048 || !math::is_finite(x) || !math::is_finite(y) || !math::is_finite(scale) || scale<=0 || scale>8) return -2147024809;
    ColorContext* context=mem::new(ColorContext); defer mem::free(context);
    if (!color_context(self,colors,palette,context)) return -2147024809;
    context.collecting=true; context.capacity=(uint)math::min(output.len,(sz)text::COLOR_LAYER_LIMIT);
    Callback callback={.table=&callback_table,.factory=self.factory,.refs=1,.active=true,.included=included.ptr,.included_length=(uint)included.len,.color_factory=self.color_factory,.colors=context,.raster_scale=scale};
    int status=((Draw)self.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(self.layout,null,&callback,x,y);
    callback.active=false;
    if (callback.draw_error<0) return callback.draw_error;
    if (status<0 || callback.refs!=1) return status<0 ? status : -2147467259;
    foreach (i,layer : context.layers[:context.count]) output[i]=layer;
    *count=context.count; return 0;
}
fn bool Layout.raster_color(&self,char[] bitmap,uint width,uint height,float x,float y,char[] included,color::Linear[] colors,uint palette,uint ordinal,float scale=1)
{
    if (!width || !height || width>2048 || height>1024 || bitmap.len!=(sz)(width*height) || !included.len || included.len>2048 || !math::is_finite(x) || !math::is_finite(y) || ordinal>=4096) return false;
    if(!math::is_finite(scale)||scale<=0||scale>8)return false;
    ColorContext* context=mem::new(ColorContext); defer mem::free(context);
    if (!color_context(self,colors,palette,context)) return false;
    context.target=ordinal;
    Callback callback={.table=&callback_table,.factory=self.factory,.bitmap=bitmap.ptr,.width=width,.height=height,.refs=1,.active=true,.included=included.ptr,.included_length=(uint)included.len,.color_factory=self.color_factory,.colors=context,.raster_scale=scale};
    int status=((Draw)self.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(self.layout,null,&callback,x,y);
    callback.active=false;
    return status>=0 && !callback.draw_error && callback.refs==1 && context.rastered;
}

module text::backend;
import text, text::geometry, render::color, platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn ColorResult Layout.color_layers(&self,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,color::Linear[] colors,uint palette,ColorLayerInfo[] output,uint* count,float scale=1)
{
    dw::Layout* state=self.state; if (!state) return ColorResult.FAILED;
    char[2048] included; uint length;
    if (!row_mask(value,clusters,visual,first,last,included[..],&length)) return ColorResult.FAILED;
    int status=state.collect_colors(x,y,included[:length],colors,palette,output,count,scale);
    return status>=0 ? ColorResult.OK : status==dw::COLOR_FULL ? ColorResult.FULL : ColorResult.FAILED;
}
fn bool Layout.raster_color(&self,char[] bitmap,uint width,uint height,float x,float y,String value,text::ShapedCluster[] clusters,uint[] visual,uint first,uint last,color::Linear[] colors,uint palette,uint ordinal,float scale=1)
{
    dw::Layout* state=self.state; if (!state) return false;
    char[2048] included; uint length;
    if (!row_mask(value,clusters,visual,first,last,included[..],&length)) return false;
    return state.raster_color(bitmap,width,height,x,y,included[:length],colors,palette,ordinal,scale);
}
