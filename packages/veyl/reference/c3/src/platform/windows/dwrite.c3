// Private DirectWrite ABI. Slots generated from pinned SDK inheritance.
module platform::windows::dwrite @private;
import platform::windows::dwrite::slots @public, std::math, text @public;
alias s = module platform::windows::dwrite::slots;
struct Guid { uint a; ushort b, c; char[8] d; }
struct Object { void** table; }
struct Metrics { float left, top, width, trailing_width, height, layout_width, layout_height; uint bidi_depth, lines; }
struct Overhang { float left, top, right, bottom; }
struct Rect { int left, top, right, bottom; }
struct Matrix { float a, b, c, d, x, y; }
struct GlyphRun { Object* face; float size; uint count; ushort* indices; float* advances; void* offsets; int sideways; uint bidi; }
struct HitMetrics { uint position, length; float x, y, width, height; uint bidi; int is_text, trimmed; }
struct LineMetrics { uint length,trailing,newline; float height,baseline; int trimmed; }
alias GetLineMetrics=fn int(Object*,LineMetrics*,uint,uint*);
struct Layout { ShapedCapture* shaped; Object* color_factory; Object* factory; Object* collection; Object* format; Object* layout; Object* typography; Metrics metrics; Overhang overhang; text::SourcePin font_pin; text::FontFallbacks fallback_pin; text::Font selected; RangeFont[text::FONT_RUN_LIMIT] range_fonts; Effect[text::FONT_RUN_LIMIT] effects; uint effect_count; float baseline; bool uniform; }
alias AddRef = fn uint(Object*);
alias Release = fn uint(Object*);
alias CreateFormat = fn int(Object*, ushort*, Object*, uint, uint, uint, float, ushort*, Object**);
alias GetCollection = fn int(Object*,Object**,int);
alias FindFamily = fn int(Object*,ushort*,uint*,int*);
alias GetFaceValue = fn uint(Object*);
alias CreateLayout = fn int(Object*, ushort*, uint, Object*, float, float, Object**);
alias SetWrapping = fn int(Object*, uint);
alias SetDimension = fn int(Object*, float);
alias GetMetrics = fn int(Object*, Metrics*);
alias GetOverhang = fn int(Object*, Overhang*);
alias Draw = fn int(Object*, void*, Callback*, float, float);
alias Analyse = fn int(Object*, GlyphRun*, float, Matrix*, uint, uint, float, float, Object**);
alias AlphaBounds = fn int(Object*, uint, Rect*);
alias Alpha = fn int(Object*, uint, Rect*, char*, uint);
alias HitPoint = fn int(Object*, float, float, int*, int*, HitMetrics*);
alias HitPosition = fn int(Object*, uint, int, float*, float*, HitMetrics*);
alias HitRange = fn int(Object*, uint, uint, float, float, HitMetrics*, uint, uint*);
extern fn int create_factory(uint type, Guid* iid, Object** output) @cname("DWriteCreateFactory");
extern fn int to_utf16(uint codepage, uint flags, char* source, int count, ushort* output, int capacity) @cname("MultiByteToWideChar");
uint live_objects;
Guid factory_guid = {0xb859ee5a, 0xd838, 0x4b5b, {0xa2, 0xe8, 0x1a, 0xdc, 0x7d, 0x93, 0xdb, 0x48}};
Guid unknown_guid = {0, 0, 0, {0xc0, 0, 0, 0, 0, 0, 0, 0x46}};
Guid renderer_guid = {0xef8a8135, 0x5cc6, 0x45fe, {0x88, 0x25, 0xc5, 0xa0, 0x72, 0x4e, 0xb8, 0x19}};
Guid snapping_guid = {0xeaf3a2da, 0xecf4, 0x4d24, {0xb6, 0x44, 0xb3, 0x4f, 0x68, 0x42, 0x02, 0x4b}};
fn bool equals(Guid a, Guid b)
{
    if (a.a != b.a || a.b != b.b || a.c != b.c) return false;
    foreach (index, c : a.d) if (c != b.d[index]) return false;
    return true;
}
fn bool acquired(int status, Object* object)
{
    if (object) live_objects++;
    return status >= 0 && object;
}
fn void release(Object** object)
{
    if (!*object) return;
    (void)((Release)(*object).table[2])(*object);
    *object = null; live_objects--;
}
fn void Layout.close(&self)
{
    close_shaped(&self.shaped);
    release(&self.layout);
    foreach (&effect : self.effects[:self.effect_count]) effect.close();
    self.effect_count=0;
    foreach (&entry : self.range_fonts) entry.close();
    release(&self.color_factory); release(&self.typography); release(&self.format); release(&self.collection); release(&self.factory);
    self.font_pin.dispose(); self.fallback_pin.dispose(); self.uniform=false;
}
fn bool Layout.open(&self, ushort[] value, float size)
    => self.open_font(value,size,text::font()!!);
fn bool Layout.open_font(&self,ushort[] value,float size,text::Font font,bool allow_multiline=false)
{
    if (self.factory || self.format || self.layout || self.collection || self.typography || !math::is_finite(size) || size<=0 || size > 128) return false;
    text::Font? selected=text::canonical_font(font);
    if (catch selected) return false;
    self.selected=selected;
    ushort[128] family;
    if (!family_to_utf16((String)selected.storage[:selected.length],family[..])) return false;
    int status = create_factory(0, &factory_guid, &self.factory);
    if (!acquired(status, self.factory)) return false;
    if (text::sourced(selected))
    {
        text::SourcePin? pin=text::pin_font_source(selected);
        if (catch pin) return false;
        self.font_pin=pin;
        FontCollection* source=text::source_data(self.font_pin)!!.state;
        self.collection=source.collection;
        (void)((AddRef)self.collection.table[1])(self.collection); live_objects++;
    }
    else
    {
        status=((GetCollection)self.factory.table[s::IDWRITEFACTORY_GETSYSTEMFONTCOLLECTION])(self.factory,&self.collection,0);
        if (!acquired(status,self.collection)) return false;
    }
    uint family_index; int exists;
    if (((FindFamily)self.collection.table[s::IDWRITEFONTCOLLECTION_FINDFAMILYNAME])(self.collection,&family[0],&family_index,&exists) < 0 || !exists) return false;
    ushort[6] locale = {'e','n','-','u','s',0};
    status = ((CreateFormat)self.factory.table[s::IDWRITEFACTORY_CREATETEXTFORMAT])(
        self.factory, &family[0], self.collection, selected.weight, (uint)selected.slant, (uint)selected.stretch, (float)size, &locale[0], &self.format);
    if (!acquired(status, self.format)) return false;
    if (!self.apply_fallbacks(selected)) return false;
    if (((SetWrapping)self.format.table[s::IDWRITETEXTFORMAT_SETWORDWRAPPING])(self.format, 1) < 0) return false;
    status = ((CreateLayout)self.factory.table[s::IDWRITEFACTORY_CREATETEXTLAYOUT])(
        self.factory, value.ptr, (uint)value.len, self.format, 2048, 1024, &self.layout);
    if (!acquired(status, self.layout)) return false;
    if (!apply_features(self.factory,self.layout,selected.features,(uint)value.len,&self.typography)) return false;
    return self.refresh_metrics(allow_multiline);
}
fn bool Layout.refresh_metrics(&self,bool allow_multiline=false)
{
    if (((GetMetrics)self.layout.table[s::IDWRITETEXTLAYOUT_GETMETRICS])(self.layout, &self.metrics) < 0) return false;
    if (!math::is_finite(self.metrics.trailing_width) || !math::is_finite(self.metrics.height) || self.metrics.trailing_width < 0 || self.metrics.height <= 0) return false;
    // Isolated wrapper scalars can be mandatory breaks. Their source-style Draw
    // width capture needs no one-line caret/raster geometry or dimension reset.
    if (allow_multiline) return self.metrics.lines>0 && self.metrics.lines<=2;
    LineMetrics line; uint lines;
    if (((GetLineMetrics)self.layout.table[s::IDWRITETEXTLAYOUT_GETLINEMETRICS])(self.layout,&line,1,&lines)<0 || lines != 1 || !math::is_finite(line.baseline) || (!self.uniform && (line.baseline<0 || line.baseline>self.metrics.height))) return false;
    self.baseline=line.baseline;
    float width = self.metrics.trailing_width > 0 ? self.metrics.trailing_width : 1;
    if (((SetDimension)self.layout.table[s::IDWRITETEXTLAYOUT_SETMAXWIDTH])(self.layout, width) < 0 ||
        ((SetDimension)self.layout.table[s::IDWRITETEXTLAYOUT_SETMAXHEIGHT])(self.layout, self.metrics.height) < 0) return false;
    return ((GetOverhang)self.layout.table[s::IDWRITETEXTLAYOUT_GETOVERHANGMETRICS])(self.layout, &self.overhang) >= 0;
}
fn uint Layout.font_weight(&self) => ((GetFaceValue)self.format.table[s::IDWRITETEXTFORMAT_GETFONTWEIGHT])(self.format);
fn uint Layout.font_slant(&self) => ((GetFaceValue)self.format.table[s::IDWRITETEXTFORMAT_GETFONTSTYLE])(self.format);
fn uint Layout.font_stretch(&self) => ((GetFaceValue)self.format.table[s::IDWRITETEXTFORMAT_GETFONTSTRETCH])(self.format);
alias Query = fn int(Callback*, Guid*, void**);
alias Ref = fn uint(Callback*);
alias Snapping = fn int(Callback*, void*, int*);
alias Transform = fn int(Callback*, void*, Matrix*);
alias Pixels = fn int(Callback*, void*, float*);
alias Glyphs = fn int(Callback*, void*, float, float, uint, GlyphRun*, void*, Object*);
alias Decoration = fn int(Callback*, void*, float, float, void*, Object*);
alias Inline = fn int(Callback*, void*, float, float, Object*, int, int, Object*);
struct CallbackTable { Query query; Ref add, release; Snapping snapping; Transform transform; Pixels pixels; Glyphs glyphs; Decoration underline, strike; Inline inline_object; }
struct Callback { CallbackTable* table; Object* factory; char* bitmap; uint width, height, refs, runs; bool active; Object* effect; bool filtering; char* included; uint included_length; bool measuring,has_ink; Rect ink; Object* color_factory; ColorContext* colors; int draw_error; ShapedCapture* capture; float raster_scale,row_destination_x,row_source_origin; }
fn uint retain(Callback* self) { self.refs++; return self.refs; }
fn uint retire(Callback* self) { if (self.refs) self.refs--; return self.refs; }
fn int query(Callback* self, Guid* iid, void** result)
{
    if (!result) return -2147467261;
    *result = null;
    if (!iid || !self.active) return -2147467262;
    if (!equals(*iid, unknown_guid) && !equals(*iid, renderer_guid) && !equals(*iid, snapping_guid)) return -2147467262;
    *result = self; (void)retain(self); return 0;
}
fn int snapping(Callback* self, void* context, int* disabled) { *disabled = 0; return 0; }
fn int transform(Callback* self, void* context, Matrix* matrix) { *matrix = {1,0,0,1,0,0}; return 0; }
fn float callback_scale(Callback* self) => self.raster_scale ? self.raster_scale : 1;
fn int pixels(Callback* self, void* context, float* value) { *value = callback_scale(self); return 0; }
fn int draw_fault(Callback* self,int status)
{ if (status<0 && !self.draw_error) self.draw_error=status; return status; }
fn int decoration(Callback* self, void* context, float x, float y, void* data, Object* effect) => draw_fault(self,-2147467263);
fn int inline_object(Callback* self, void* context, float x, float y, Object* object, int sideways, int rtl, Object* effect) => draw_fault(self,-2147467263);
fn int glyphs(Callback* self, void* context, float x, float y, uint measuring, GlyphRun* run, void* description, Object* effect)
{
    if (self.draw_error<0) return self.draw_error;
    if (!self.active || !run || !math::is_finite(x) || !math::is_finite(y)) return draw_fault(self,-2147024809);
    if (self.capture) return draw_fault(self,capture_glyphs(self,x,y,run,(GlyphDescription*)description));
    if (self.filtering && effect != self.effect) return 0;
    if (self.colors && !color_foreground(self.colors,effect)) return draw_fault(self,-2147024809);
    int status=self.included ? row_glyphs(self,x,y,measuring,run,(GlyphDescription*)description) : draw_part(self,x,y,measuring,run);
    return draw_fault(self,status);
}
fn int analyse_glyphs(Callback* self,float x,float y,uint measuring,GlyphRun* run)
{
    Object* analysis;
    defer release(&analysis);
    int status = ((Analyse)self.factory.table[s::IDWRITEFACTORY_CREATEGLYPHRUNANALYSIS])(
        self.factory, run, callback_scale(self), null, 5, measuring, x, y, &analysis);
    if (!acquired(status, analysis)) return -2147467259;
    for (uint kind = 0; kind < 2; kind++)
    {
        Rect bounds;
        if (((AlphaBounds)analysis.table[s::IDWRITEGLYPHRUNANALYSIS_GETALPHATEXTUREBOUNDS])(analysis, kind, &bounds) < 0) return -2147467259;
        if (self.measuring)
        {
            if (bounds.right<bounds.left || bounds.bottom<bounds.top || bounds.left < -1000000 || bounds.top < -1000000 || bounds.right>1000000 || bounds.bottom>1000000) return -2147024809;
            if (bounds.right>bounds.left && bounds.bottom>bounds.top)
            {
                if (!self.has_ink) { self.ink=bounds; self.has_ink=true; }
                else { self.ink.left=math::min(self.ink.left,bounds.left); self.ink.top=math::min(self.ink.top,bounds.top); self.ink.right=math::max(self.ink.right,bounds.right); self.ink.bottom=math::max(self.ink.bottom,bounds.bottom); }
            }
            continue;
        }
        if (bounds.left < 0) bounds.left = 0;
        if (bounds.top < 0) bounds.top = 0;
        if (bounds.right > (int)self.width) bounds.right = (int)self.width;
        if (bounds.bottom > (int)self.height) bounds.bottom = (int)self.height;
        if (bounds.right <= bounds.left || bounds.bottom <= bounds.top) continue;
        uint width = (uint)(bounds.right - bounds.left);
        uint height = (uint)(bounds.bottom - bounds.top);
        uint channels = kind ? 3 : 1;
        uint length = width * height * channels;
        char[] mask = mem::new_array(char, length);
        defer mem::free(mask);
        if (((Alpha)analysis.table[s::IDWRITEGLYPHRUNANALYSIS_CREATEALPHATEXTURE])(analysis, kind, &bounds, mask.ptr, length) < 0) return -2147467259;
        for (uint row = 0; row < height; row++)
        {
            for (uint col = 0; col < width; col++)
            {
                uint offset = (row * width + col) * channels;
                uint coverage = mask[offset];
                if (kind) coverage = (coverage + mask[offset + 1] + mask[offset + 2] + 1) / 3;
                uint target = ((uint)bounds.top + row) * self.width + (uint)bounds.left + col;
                uint prior = self.bitmap[target];
                self.bitmap[target] = (char)(coverage + prior * (255 - coverage) / 255);
            }
        }
    }
    self.runs++; return 0;
}
CallbackTable callback_table = {&query, &retain, &retire, &snapping, &transform, &pixels, &glyphs, &decoration, &decoration, &inline_object};
fn bool Layout.raster(&self, char[] bitmap, uint width, uint height, float x, float y,float scale=1)
    => self.raster_effect(bitmap,width,height,x,y,null,false,scale);
fn bool Layout.raster_effect(&self,char[] bitmap,uint width,uint height,float x,float y,Object* effect,bool filtering,float scale=1)
{
    if (!width || !height || width > 2048 || height > 1024 || bitmap.len != (sz)(width * height)) return false;
    if(!math::is_finite(scale) || scale<=0 || scale>8)return false;
    Callback callback = {.table=&callback_table,.factory=self.factory,.bitmap=bitmap.ptr,.width=width,.height=height,.refs=1,.active=true,.raster_scale=scale};
    callback.effect=effect; callback.filtering=filtering;
    int status = ((Draw)self.layout.table[s::IDWRITETEXTLAYOUT_DRAW])(self.layout, null, &callback, x, y);
    callback.active = false;
    return status >= 0 && !callback.draw_error && callback.refs == 1;
}
fn bool Layout.point(&self, float x, float y, int* trailing, int* inside, HitMetrics* hit) =>
    ((HitPoint)self.layout.table[s::IDWRITETEXTLAYOUT_HITTESTPOINT])(self.layout, x, y, trailing, inside, hit) >= 0;
fn bool Layout.position(&self, uint offset, float* x, float* y, HitMetrics* hit) =>
    ((HitPosition)self.layout.table[s::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION])(self.layout, offset, 0, x, y, hit) >= 0;
fn bool Layout.regions(&self, uint offset, uint length, HitMetrics[] output, uint* count) =>
    ((HitRange)self.layout.table[s::IDWRITETEXTLAYOUT_HITTESTTEXTRANGE])(self.layout, offset, length, 0, 0, output.ptr, (uint)output.len, count) >= 0;
