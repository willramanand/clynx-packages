// Isolated-width capture follows pinned GPUI DirectWrite RendererContext:
// sum glyph advances, and HitTestTextPosition widths for invisible tab runs.
// Zed Industries, Apache-2.0. Private checked C3 callback/lifetime glue original.
module platform::windows::dwrite;
import std::math, platform::windows::dwrite::slots @public;
alias s=module platform::windows::dwrite::slots;
struct WrapperWidthCallback { Callback base; Object* layout; float width; int error; }
fn int wrapper_width_glyphs(Callback* base,void* context,float x,float y,uint measuring,GlyphRun* run,void* description,Object* effect)
{
    WrapperWidthCallback* self=(WrapperWidthCallback*)base;
    if (self.error<0) return self.error;
    if (!run || !description) { self.error=-2147024809; return self.error; }
    GlyphDescription* desc=(GlyphDescription*)description;
    if (!run.count || !run.indices)
    {
        if (desc.length && !desc.string) { self.error=-2147024809; return self.error; }
        for (uint i=0;i<desc.length;i++)
        {
            if (desc.string[i]!='\t') continue;
            float hit_x; float hit_y; HitMetrics hit;
            int status=((HitPosition)self.layout.table[s::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION])(self.layout,desc.position+i,0,&hit_x,&hit_y,&hit);
            if (status<0 || !math::is_finite(hit.width) || hit.width<0) { self.error=status<0 ? status : -2147024809; return self.error; }
            self.width+=hit.width;
        }
    }
    else
    {
        if (!run.advances || run.count>2048) { self.error=-2147024809; return self.error; }
        for (uint i=0;i<run.count;i++)
        {
            if (!math::is_finite(run.advances[i]) || run.advances[i]<0) { self.error=-2147024809; return self.error; }
            self.width+=run.advances[i];
        }
    }
    if (!math::is_finite(self.width) || self.width>1000000) self.error=-2147024809;
    return self.error;
}
CallbackTable wrapper_width_table={&query,&retain,&retire,&snapping,&transform,&pixels,&wrapper_width_glyphs,&decoration,&decoration,&inline_object};
fn bool Layout.wrapper_width(&self,float* output)
{
    if (!self.layout || !output) return false;
    WrapperWidthCallback callback={.base={.table=&wrapper_width_table,.refs=1,.active=true},.layout=self.layout};
    int status=((Draw)self.layout.table[s::IDWRITETEXTLAYOUT_DRAW])(self.layout,null,&callback.base,0,0);
    callback.base.active=false;
    if (status<0 || callback.error<0 || callback.base.refs!=1 || !math::is_finite(callback.width) || callback.width<0) return false;
    *output=callback.width; return true;
}

module text::backend;
import platform::windows::dwrite @public, text @public, text::unicode;
alias dw=module platform::windows::dwrite;
fn bool Layout.open_isolated_scalar(&self,String value,float size,text::Font font)
{
    if (self.state || !value.len || value.len>4 || !unicode::valid_utf8(value)) return false;
    ushort[2] wide;
    int length=dw::to_utf16(65001,8,value.ptr,(int)value.len,&wide[0],2);
    if (!length) return false;
    dw::Layout* state=mem::new(dw::Layout); self.state=state;
    if (!state.open_font(wide[:length],size,font,true) || !state.wrapper_width(&self.metrics.trailing_width)) { self.close(); return false; }
    return true;
}


