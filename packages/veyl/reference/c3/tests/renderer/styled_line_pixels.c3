// Independent direct SDK masks and linear composition, never production atlas
// samples. SDK10.0.26100.0 declarations; selected GPUI raster concepts from
// Zed Industries, Apache-2.0. Original fixture source/CPAL data.
module styled_line_pixel_check;
import text @public, text::backend @public, platform::windows::dwrite @public;
import gpu @public, ui, font_fixture, render::color, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
const W=96;
const H=80;
uint comparisons,mismatches,maximum_error,maximum_interval_span,frames;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("STYLED LINE GPU V197 FAILED: %s",message); libc::exit(1); } }
// Deliberately separate SDK declarations and literal SDK slots from the driver.
struct OracleOffset { float advance,ascender; }
struct OracleRun { dw::Object* face; float em; uint count; ushort* glyphs; float* advances; OracleOffset* offsets; int sideways; uint bidi; }
struct OraclePoint { float x,y; }
struct OracleColorRun { OracleRun run; void* description; float x,y; color::Linear color; ushort palette; }
struct OracleColorRun1 { OracleColorRun base; uint format,measuring; }
alias SdkRecommend=fn int(dw::Object*,float,float,float,dw::Matrix*,int,uint,uint,dw::Object*,uint*,uint*);
alias SdkAnalyse=fn int(dw::Object*,OracleRun*,dw::Matrix*,uint,uint,uint,uint,float,float,dw::Object**);
alias SdkTranslate=fn int(dw::Object*,OraclePoint,OracleRun*,void*,uint,uint,dw::Matrix*,uint,dw::Object**);
alias SdkCurrent=fn int(dw::Object*,OracleColorRun1**);
dw::Guid sdk_factory3={0x9a1b41c3,0xd3bb,0x466a,{0x87,0xfc,0xfe,0x67,0x55,0x6a,0x3b,0x65}};
dw::Guid sdk_factory4={0x4b0b5bd3,0x0797,0x4549,{0x8a,0xc5,0xfe,0x91,0x5c,0xc5,0x38,0x56}};
struct Oracle
{
    text::GlyphRasterInfo info;
    text::GlyphRasterLayer[64] layers;
    char[65536] masks; // Fixture oracle only; all authored sample sizes fit.
}
fn float linear(float value)
{ return value<=0.04045f ? value/12.92f : math::pow((value+0.055f)/1.055f,2.4f); }
fn bool close(float a,float b) => math::abs(a-b)<0.000002f;
fn bool bounds_equal(text::GlyphRasterBounds a,text::GlyphRasterBounds b)
{ return a.x==b.x && a.y==b.y && a.width==b.width && a.height==b.height; }
fn bool info_equal(text::GlyphRasterInfo a,text::GlyphRasterInfo b)
{ return bounds_equal(a.bounds,b.bounds) && a.layers==b.layers && a.mask_bytes==b.mask_bytes && a.kind==b.kind; }
fn bool color_equal(color::Linear a,color::Linear b)
{ return close(a.r,b.r) && close(a.g,b.g) && close(a.b,b.b) && close(a.a,b.a); }
fn void oracle_layer(Oracle* result,dw::Object* factory,OracleRun* run,float x,float y,uint mode,uint fit,color::Linear ink,bool foreground)
{
    dw::Object* analysis; defer dw::release(&analysis);
    int status=((SdkAnalyse)factory.table[31])(factory,run,null,mode,0,fit,1,x,y,&analysis);
    check(dw::acquired(status,analysis),"Independent Factory3 SDK grayscale analysis opens on the retained physical glyph");
    dw::Rect rect;
    check(((dw::AlphaBounds)analysis.table[3])(analysis,0,&rect)>=0 && rect.right>=rect.left && rect.bottom>=rect.top,"Independent SDK A8 bounds are ordered signed device coordinates");
    if (rect.right==rect.left || rect.bottom==rect.top) return;
    uint width=(uint)(rect.right-rect.left); uint height=(uint)(rect.bottom-rect.top);
    uint length=width*height; uint offset=result.info.mask_bytes;
    check(result.info.layers<64 && length<=result.masks.len-offset,"Independent authored-fixture masks fit the oracle's explicit bound");
    check(((dw::Alpha)analysis.table[4])(analysis,0,&rect,&result.masks[offset],length)>=0,"Independent SDK supplies raw single-channel grayscale coverage");
    text::GlyphRasterBounds bounds={rect.left,rect.top,width,height};
    result.layers[result.info.layers++]={bounds,offset,length,ink,foreground}; result.info.mask_bytes+=length;
    // Compute the union from all signed native rectangles independently.
    int left=rect.left; int top=rect.top; int right=rect.right; int bottom=rect.bottom;
    foreach (layer : result.layers[:result.info.layers])
    {
        left=math::min(left,layer.bounds.x); top=math::min(top,layer.bounds.y);
        right=math::max(right,layer.bounds.x+(int)layer.bounds.width); bottom=math::max(bottom,layer.bounds.y+(int)layer.bounds.height);
    }
    result.info.bounds={left,top,(uint)(right-left),(uint)(bottom-top)};
}
fn void oracle(text::TextLine line,text::ShapedFontId font,ushort glyph,text::GlyphRasterOptions options,Oracle* result)
{
    *result={}; dw::Layout* source=text::line_resource(line)!!.layout.state;
    dw::Object* factory; dw::Object* colors; dw::Object* enumerator;
    defer { dw::release(&enumerator); dw::release(&colors); dw::release(&factory); }
    dw::Object* face=source.shaped.faces[font.index].face;
    int status=((dw::QueryObject)source.factory.table[0])(source.factory,&sdk_factory3,&factory);
    check(dw::acquired(status,factory),"Independent SDK oracle obtains a temporary Factory3 interface");
    float em=(float)((double)options.font_size*(double)options.scale);
    uint mode=uint::max; uint fit=uint::max;
    check(((SdkRecommend)face.table[44])(face,em,96,96,null,0,0,0,null,&mode,&fit)>=0,"Independent actual Face3 selects rendering/grid-fit mode at device em");
    if (mode==6) mode=5; // Chosen raster policy: outline recommendation -> symmetric natural bitmap.
    float advance=0; OracleOffset offset;
    OracleRun run={face,em,1,&glyph,&advance,&offset,0,0}; float phase=(float)options.phase.x*0.25f;
    if (options.mode==text::GlyphRasterMode.OUTLINE)
    {
        result.info.kind=text::GlyphRasterKind.OUTLINE;
        oracle_layer(result,factory,&run,phase,0,mode,fit,{1,1,1,1},true);
    }
    else
    {
        status=((dw::QueryObject)source.factory.table[0])(source.factory,&sdk_factory4,&colors);
        check(dw::acquired(status,colors),"Independent SDK oracle obtains a temporary Factory4 color interface");
        status=((SdkTranslate)colors.table[40])(colors,{phase,0},&run,null,7,0,null,options.palette,&enumerator);
        bool opened=dw::acquired(status,enumerator);
        if (status==-2003283956)
        {
            check(!enumerator,"Independent SDK reports explicit NOCOLOR without a returned enumerator");
            result.info.kind=text::GlyphRasterKind.OUTLINE;
            oracle_layer(result,factory,&run,phase,0,mode,fit,{1,1,1,1},true);
        }
        else
        {
            check(opened,"Independent SDK singleton color translation succeeds for authored COLR glyphs");
            bool colr=false;
            while (true)
            {
                int next=0; check(((dw::MoveColor)enumerator.table[3])(enumerator,&next)>=0,"Independent color enumerator advances");
                if (!next) break;
                OracleColorRun1* layer;
                check(((SdkCurrent)enumerator.table[5])(enumerator,&layer)>=0 && layer,"Independent color enumerator returns an ordered native layer");
                bool palette=(layer.format&4)!=0 && layer.base.palette!=65535;
                color::Linear ink={1,1,1,1};
                if (palette) { ink={linear(layer.base.color.r),linear(layer.base.color.g),linear(layer.base.color.b),layer.base.color.a}; }
                oracle_layer(result,factory,&layer.base.run,layer.base.x,layer.base.y,mode,fit,ink,!palette);
                colr=colr || (layer.format&4)!=0;
            }
            result.info.kind=colr ? text::GlyphRasterKind.COLR : text::GlyphRasterKind.OUTLINE;
        }
    }
    if (!result.info.layers) result.info={};
}
struct Interval { color::Linear ideal,low,high; }
fn float srgb_encode(float value)
{ return value<=0.0031308f ? 12.92f*value : 1.055f*math::pow(value,1.0f/2.4f)-0.055f; }
// Exact b/255 native A8 coverage. Microsoft D3D11.3 functional spec §17.5
// (inherited baseline for D3D12) permits fixed-target blending at output-format
// precision. Bound incoming color components and correlated source-alpha /
// one-minus-alpha factors by adjacent UNORM8 values (not independent weights).
// Each draw blends in linear
// space into RGBA8-sRGB: retain floor/ceil encoded-byte endpoints after EVERY
// layer (alpha is UNORM8), then decode RGB for the next draw. No final padding.
// https://microsoft.github.io/DirectX-Specs/d3d/archive/D3D11_3_FunctionalSpec.htm
// The separately reported ideal intentionally omits intermediate quantization.
fn void blend(Interval* target,color::Linear ink,float coverage)
{
    float a=coverage*ink.a;
    float alpha_low=math::floor(a*255)/255; float alpha_high=math::ceil(a*255)/255;
    float[4] source={ink.r,ink.g,ink.b,1};
    float[4] ideal={target.ideal.r,target.ideal.g,target.ideal.b,target.ideal.a};
    float[4] low={target.low.r,target.low.g,target.low.b,target.low.a};
    float[4] high={target.high.r,target.high.g,target.high.b,target.high.a};
    for (uint i=0;i<4;i++)
    {
        ideal[i]=source[i]*a+ideal[i]*(1-a);
        float source_low=math::floor(source[i]*255)/255; float source_high=math::ceil(source[i]*255)/255;
        float l=math::min(source_low*alpha_low+low[i]*(1-alpha_low),source_low*alpha_high+low[i]*(1-alpha_high));
        float h=math::max(source_high*alpha_low+high[i]*(1-alpha_low),source_high*alpha_high+high[i]*(1-alpha_high));
        float encoded_low=i==3 ? l : srgb_encode(l); float encoded_high=i==3 ? h : srgb_encode(h);
        float qlow=math::clamp(math::floor(encoded_low*255),0.0f,255.0f)/255;
        float qhigh=math::clamp(math::ceil(encoded_high*255),0.0f,255.0f)/255;
        low[i]=i==3 ? qlow : linear(qlow); high[i]=i==3 ? qhigh : linear(qhigh);
    }
    target.ideal={ideal[0],ideal[1],ideal[2],ideal[3]};
    target.low={low[0],low[1],low[2],low[3]}; target.high={high[0],high[1],high[2],high[3]};
}
fn void reference(Oracle* source,Interval[] expected,ui::GlyphPlacement placement,color::Linear foreground,float opacity,bool clipped)
{
    ui::Rect clip={12,13,72,49};
    foreach (layer : source.layers[:source.info.layers])
    {
        color::Linear ink=layer.foreground ? foreground : layer.color; ink.a*=opacity;
        int left=placement.device_x+layer.bounds.x; int top=placement.device_y+layer.bounds.y;
        for (uint row=0;row<layer.bounds.height;row++) for (uint col=0;col<layer.bounds.width;col++)
        {
            int x=left+(int)col; int y=top+(int)row;
            if (x<0 || y<0 || x>=W || y>=H || (clipped && !clip.contains((float)x+0.5f,(float)y+0.5f))) continue;
            char mask=source.masks[layer.offset+row*layer.bounds.width+col];
            if (mask) blend(&expected[y*W+x],ink,(float)mask/255);
        }
    }
}
fn void compare(char[] actual,Interval[] expected,uint sample,uint phase,float scale)
{
    for (uint pixel=0;pixel<W*H;pixel++)
    {
        Interval value=expected[pixel];
        float[4] ideal={value.ideal.r,value.ideal.g,value.ideal.b,value.ideal.a};
        float[4] low={value.low.r,value.low.g,value.low.b,value.low.a};
        float[4] high={value.high.r,value.high.g,value.high.b,value.high.a};
        for (uint c=0;c<4;c++)
        {
            int target=(int)math::round((c==3 ? ideal[c] : srgb_encode(ideal[c]))*255);
            int lower=(int)math::round((c==3 ? low[c] : srgb_encode(low[c]))*255);
            int upper=(int)math::round((c==3 ? high[c] : srgb_encode(high[c]))*255);
            maximum_interval_span=math::max(maximum_interval_span,(uint)(upper-lower));
            int byte=actual[pixel*4+c]; comparisons++; maximum_error=math::max(maximum_error,(uint)math::abs(byte-target));
            if (byte<lower || byte>upper)
            {
                if (mismatches<8) io::eprintfn("Styled-line GPU sample%d phase%d scale%f pixel%d,%d channel%d: %d expected%d (%d..%d)",sample,phase,scale,pixel%W,pixel/W,c,byte,target,lower,upper);
                mismatches++;
            }
        }
    }
}
// Independent original Draw origin collector, with literal SDK slots. No
// effective glyph copy, production force helper, or placement helper is used
// to compute reference positions. The raw callback's run order is preserved.
struct SdkFaceMetrics { ushort units,ascent,descent; short gap; ushort cap,xheight; short underline; ushort underline_size; short strike; ushort strike_size; }
struct SdkGlyphMetrics { int left; uint advance_width; int right,top; uint advance_height; int bottom,vertical; }
alias ReadSdkMetrics=fn void(dw::Object*,SdkFaceMetrics*);
alias ReadSdkGlyph=fn int(dw::Object*,ushort*,uint,SdkGlyphMetrics*,int);
struct SourceGlyph { ushort id; float x,y,em; uint run,index; }
struct Source { SourceGlyph[64] glyphs; uint count,runs; float baseline,descent,width; String value; }
struct SdkDescription { ushort* locale; ushort* string; uint length; ushort* clusters; uint position; }
struct SdkLineMetrics { uint length,trailing,newline; float height,baseline; int trimmed; }
struct SdkTextMetrics { float left,top,width,trailing_width,height,layout_width,layout_height; uint depth,lines; }
alias SdkLine=fn int(dw::Object*,SdkLineMetrics*,uint,uint*);
alias SdkMetrics=fn int(dw::Object*,SdkTextMetrics*);
fn uint source_byte(String value,uint requested)
{
    uint bytes=0; uint units=0;
    while (bytes<value.len && units<requested)
    { char first=value[bytes]; bytes+=first<0x80 ? 1 : first<0xe0 ? 2 : first<0xf0 ? 3 : 4; units+=first>=0xf0 ? 2 : 1; }
    return units==requested ? bytes : uint::max;
}
fn int raw_glyphs(dw::Callback* ignored,void* context,float x,float y,uint measuring,dw::GlyphRun* native,void* description,dw::Object* effect)
{
    Source* source=context; OracleRun* run=(OracleRun*)native;
    check(run && !run.sideways && run.count<=64-source.count,"Independent original SDK Draw collector receives bounded horizontal glyphs");
    SdkFaceMetrics metrics; ((ReadSdkMetrics)run.face.table[8])(run.face,&metrics); check(metrics.units>0,"Independent raw face supplies design units");
    SdkDescription* desc=description; check(desc && desc.clusters,"Independent SDK provides original cluster descriptions");
    uint[64] indices; foreach (&index : indices) *index=uint::max;
    for (uint unit=0;unit<desc.length;unit++)
    { uint index=source_byte(source.value,desc.position+unit); if (index!=uint::max) indices[desc.clusters[unit]]=math::min(indices[desc.clusters[unit]],index); }
    uint preceding=0;
    float pen=0;
    for (uint i=0;i<run.count;i++)
    {
        OracleOffset offset; if (run.offsets) offset=run.offsets[i];
        float origin=x+pen+offset.advance;
        if (run.bidi&1)
        {
            SdkGlyphMetrics glyph;
            check(((ReadSdkGlyph)run.face.table[10])(run.face,&run.glyphs[i],1,&glyph,0)>=0,"Independent raw RTL origin uses the physical glyph design advance");
            origin=x-pen-offset.advance-(float)glyph.advance_width*run.em/(float)metrics.units;
        }
        if (indices[i]!=uint::max) preceding=indices[i];
        source.glyphs[source.count++]={run.glyphs[i],origin,y-source.baseline-offset.ascender,run.em,source.runs,preceding};
        pen+=run.advances[i];
    }
    source.runs++; return 0;
}
fn void original_positions(text::TextLine line,Source* result)
{
    dw::Layout* original=text::line_resource(line)!!.layout.state;
    SdkLineMetrics metrics; uint lines; SdkTextMetrics dimensions;
    check(((SdkLine)original.layout.table[59])(original.layout,&metrics,1,&lines)>=0 && lines==1,"Independent SDK reads original single-line metrics");
    check(((SdkMetrics)original.layout.table[60])(original.layout,&dimensions)>=0,"Independent SDK reads original unforced width");
    result.baseline=metrics.baseline; result.descent=metrics.height-metrics.baseline; result.width=dimensions.trailing_width;
    dw::CallbackTable table=dw::callback_table; table.glyphs=&raw_glyphs;
    dw::Callback callback={.table=&table,.refs=1,.active=true};
    check(((dw::Draw)original.layout.table[58])(original.layout,result,&callback,0,0)>=0 && !callback.draw_error,"Independent SDK draws the original layout only for reference origin capture"); callback.active=false;
}
fn void independently_force(Source* source,float cell)
{
    float previous=0; float adjusted=0; uint ordinal=0;
    foreach (i,&glyph : source.glyphs[:source.count])
    {
        float original=glyph.x;
        if (!i || original>previous+cell/2)
        {
            float target=(float)ordinal*cell;
            if (math::abs(original-target)>1) glyph.x=target;
            previous=original; adjusted=glyph.x; ordinal++;
        }
        else { glyph.x=adjusted+(original-previous); }
    }
}
fn ui::GlyphPlacement independently_place(float x,float y,float scale)
{
    double sx=(double)x*(double)scale; double sy=(double)y*(double)scale;
    double q=math::ceil(math::abs(sx*4)-0.5); if (sx<0) q=-q;
    double row=math::ceil(math::abs(sy)-0.5); if (sy<0) row=-row;
    double column=math::floor(q/4);
    return {(int)column,(int)row,{(uint)(q-column*4),0},scale};
}
fn float snap(float value) => math::copysign(math::ceil(math::abs(value)-0.5f),value);
fn float stroke(float value) => value==0 ? 0 : math::max(1.0f,snap(value));
fn bool inside(float x,float y,ui::Rect rect) => x>=rect.x && y>=rect.y && x<rect.x+rect.width && y<rect.y+rect.height;
fn void rectangle(Interval[] expected,ui::Rect rect,color::Linear ink,bool clipped,bool wavy=false,float thickness=1)
{
    ui::Rect clip={12,13,72,49};
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float px=(float)x+0.5f; float py=(float)y+0.5f;
        if (!inside(px,py,rect) || (clipped && !inside(px,py,clip))) continue;
        float coverage=1;
        if (wavy)
        {
            float frequency=3.14159265358979323846f*2*thickness/rect.height;
            float amplitude=thickness*0.8f/rect.height;
            float phase=(px-rect.x)/rect.height*frequency;
            float slope=math::cos(phase)*amplitude*frequency;
            float distance=((py-rect.y)/rect.height-0.5f-math::sin(phase)*amplitude)*rect.height/math::sqrt(1+slope*slope);
            coverage=math::clamp(0.5f-(math::abs(distance)-thickness*0.5f),0.0f,1.0f);
        }
        if (coverage) blend(&expected[y*W+x],ink,coverage);
    }
}
struct SdkMetrics1
{
    ushort units,ascent,descent; short gap; ushort cap,xheight;
    short underline; ushort underline_thickness; short strike; ushort strike_thickness;
    short left,top,right,bottom; short[8] script; int typographic;
}
alias SdkReadMetrics1=fn void(dw::Object*,SdkMetrics1*);
dw::Guid sdk_face1={0xa71efdb4,0x9fdb,0x4838,{0xad,0x90,0xcf,0xc3,0xbe,0x8c,0x3d,0xaf}};
fn float max_glyph_width(text::TextLine line,text::ShapedRun run,float size)
{
    dw::Layout* original=text::line_resource(line)!!.layout.state;
    dw::Object* face=original.shaped.faces[run.font.index].face; dw::Object* extended; defer dw::release(&extended);
    check(dw::acquired(((dw::QueryObject)face.table[0])(face,&sdk_face1,&extended),extended),"Independent Face1 metrics interface succeeds");
    SdkMetrics1 metrics; ((SdkReadMetrics1)extended.table[18])(extended,&metrics);
    check(metrics.units && metrics.right>=metrics.left,"Independent physical-face bounding box is ordered");
    return (float)(metrics.right-metrics.left)*size/(float)metrics.units;
}
fn uint style_for(text::TextRun[] styles,uint index)
{
    uint end=0; foreach (i,style : styles) { end+=style.length; if (index<end) return (uint)i; }
    check(false,"Independent fixture styles cover every original SDK glyph byte"); return 0;
}
fn void decoration(Interval[] expected,float first,float last,float y,float scale,text::Decoration style,color::Linear foreground,float opacity,bool clipped,float box)
{
    if (!style.enabled) return;
    if (first==last) first-=box/2;
    float width=last-first; float device_width=width<0 ? 1 : width*scale;
    float thickness=stroke(style.thickness*scale);
    ui::Rect rect={snap(first*scale),snap(y*scale),stroke(device_width),thickness*(style.wavy ? 3.0f : 1.0f)};
    color::Linear ink=style.colored ? style.color : foreground; ink.a*=opacity;
    rectangle(expected,rect,ink,clipped,style.wavy,thickness);
}
fn void backgrounds(Interval[] expected,Source* positions,text::TextRun[] styles,float x,float y,float line_height,float offset,float scale,float opacity,bool clipped,text::TextLine line,text::ShapedRun[] runs,float size)
{
    if (!positions.count) return;
    uint group=0;
    while (group<positions.count)
    {
        uint style=style_for(styles,positions.glyphs[group].index); uint end=group+1;
        while (end<positions.count && style_for(styles,positions.glyphs[end].index)==style) end++;
        if (styles[style].has_background)
        {
            float first=x+offset+positions.glyphs[group].x;
            float last=end<positions.count ? x+offset+positions.glyphs[end].x : x+positions.width;
            float width=last-first;
            if (first==last)
            {
                uint physical=end<positions.count ? positions.glyphs[end].run : positions.glyphs[positions.count-1].run;
                first-=max_glyph_width(line,runs[physical],size)/2;
                // Source transition computes width before the zero-width shift;
                // only the final background recomputes its width afterward.
                if (end==positions.count) width=last-first;
            }
            float left=snap(first*scale); float right=math::max(left,snap((first+width)*scale));
            float top=snap(y*scale); float bottom=math::max(top,snap((y+line_height)*scale));
            color::Linear ink=styles[style].background; ink.a*=opacity;
            rectangle(expected,{left,top,right-left,bottom-top},ink,clipped);
        }
        group=end;
    }
}
fn void foreground(Interval[] expected,Source* positions,text::TextRun[] styles,float x,float y,float height,float offset,float scale,float opacity,bool clipped,text::TextLine line,text::ShapedRun[] runs,text::GlyphRasterMode mode,uint palette,float size,bool recolored)
{
    float baseline=(height-positions.baseline-positions.descent)/2+positions.baseline;
    float underline=y+baseline+positions.descent*0.618f;
    float strike=y+(positions.baseline*0.5f+baseline)*0.5f;
    Oracle* mask=mem::new(Oracle); defer mem::free(mask);
    uint group=0;
    foreach (i,glyph : positions.glyphs[:positions.count])
    {
        uint style=style_for(styles,glyph.index);
        if (i && style!=style_for(styles,positions.glyphs[i-1].index))
        {
            uint prior=style_for(styles,positions.glyphs[group].index);
            float first=x+offset+positions.glyphs[group].x; float last=x+offset+glyph.x;
            float box=max_glyph_width(line,runs[glyph.run],size);
            decoration(expected,first,last,underline,scale,styles[prior].underline,styles[prior].color,opacity,clipped,box);
            decoration(expected,first,last,strike,scale,styles[prior].strikethrough,styles[prior].color,opacity,clipped,box);
            group=(uint)i;
        }
        ui::GlyphPlacement placement=independently_place(x+offset+glyph.x,y+baseline+glyph.y,scale);
        text::GlyphRasterOptions options={.font_size=glyph.em,.scale=scale,.phase=placement.phase,.palette=palette,.mode=mode};
        oracle(line,runs[glyph.run].font,glyph.id,options,mask);
        reference(mask,expected,placement,recolored ? (color::Linear){0.2f,0.5f,0.07f,0.65f} : styles[style].color,opacity,clipped);
    }
    if (positions.count)
    {
        uint style=style_for(styles,positions.glyphs[group].index);
        float first=x+offset+positions.glyphs[group].x;
        float last=x+offset+positions.glyphs[0].x+positions.width;
        float box=max_glyph_width(line,runs[positions.glyphs[positions.count-1].run],size);
        decoration(expected,first,last,underline,scale,styles[style].underline,styles[style].color,opacity,clipped,box);
        decoration(expected,first,last,strike,scale,styles[style].strikethrough,styles[style].color,opacity,clipped,box);
    }
}
fn void? capture_case(gpu::Offscreen* device,uint sample,uint variant) @noinline
{
    uint baseline=dw::live_objects; float scale=variant ? 1.25f : 1; uint phase=variant;
    float size=variant ? 15.5f : 20; float height=size+8;
    text::FontRegistry fonts; fonts.init()!; text::FontFile file,primary,target; text::FontFallbacks fallback;
    text::Font font; String value=sample==0 ? "m0" : sample==1 ? "ABAB" : sample==2 ? "AA" : sample==3 ? "AB" : sample==4 ? "BBBB" : "x\u0301\u0300";
    if (sample==5) { font=text::font("Segoe UI")!; }
    else
    {
        file=text::font_bytes(&fonts,sample==0 ? font_fixture::METRICS[..] : sample==1 ? font_fixture::COLOR[..] : sample==2 ? font_fixture::FEATURES[..] : sample==4 ? font_fixture::BEARING[..] : font_fixture::NARROW[..])!;
        font=file.select(sample==0 ? "GPUI-C3-MetricFont" : sample==1 ? "GPUI-C3-ColorFont" : sample==2 ? "GPUI-C3-FeatureFont" : sample==4 ? "GPUI-C3-BearingFont" : "GPUI-C3-TestFont")!;
    }
    if (sample==3)
    {
        primary=text::font_bytes(&fonts,font_fixture::ONLY_A[..])!; target=text::font_bytes(&fonts,font_fixture::ONLY_B[..])!;
        text::Font[1] targets={target.select("GPUI-C3-OnlyB")!}; fallback=text::font_fallback_sources(&fonts,targets[..])!;
        font=primary.select("GPUI-C3-OnlyA")!.with_fallbacks(fallback)!;
    }
    color::Linear red={0.6f,0.04f,0.02f,0.75f}; color::Linear blue={0.03f,0.07f,0.4f,0.6f};
    color::Linear[4] bg={{0.1f,0.02f,0.04f,0.3f},{0.02f,0.12f,0.04f,0.35f},{0.12f,0.03f,0.01f,0.4f},{0.01f,0.03f,0.12f,0.3f}};
    text::TextRun[4] styles; uint style_count=sample==1 || sample==4 ? 4 : 2;
    for (uint i=0;i<style_count;i++)
    {
        styles[i]={.length=sample==5 && i==1 ? 4 : 1,.font=font,.color=(sample==1 || sample==4 || !(i%2)) ? red : blue,.background=bg[i],.has_background=sample!=5};
        if (sample!=1 && sample!=4)
        { styles[i].underline=text::decoration(1,i%2!=0)!; styles[i].strikethrough=text::decoration()!; }
    }
    if (sample==2) styles[1].font=font.with_features(text::disable_ligatures())!;
    text::TextSystem system; system.init()!; text::WindowTextSystem service; service.init(&system)!;
    float cell=sample==4 ? 6 : sample==0 && variant ? 40 : 8;
    text::StyledTextLine decorated=service.shape_line(value,size,styles[:style_count],{},text::line_force_width(cell)!)!;
    text::TextLine line=decorated.layout()!; text::ShapedCounts counts=line.shaped_counts()!;
    Source* positions=mem::new(Source); defer mem::free(positions); positions.value=value; original_positions(line,positions); independently_force(positions,cell);
    text::ShapedRun[16] runs; uint run_count=line.copy_shaped_runs(0,runs[..])!;
    check(run_count==positions.runs && counts.glyphs==positions.count,"Independent SDK original run traversal matches only retained counts, not production geometry");
    if (sample==0 || sample==2 || sample==3) check(math::abs(positions.width-size*1.5f)<0.0001f,"Authored metric/feature/fallback original width is1.5em");
    if (sample==1) check(positions.count==2 && math::abs(positions.width-size*1.8f)<0.0001f,"Authored two AB ligatures retain original1.8em width and partial style byte transitions");
    uint align=sample%3; text::TextAlignment alignment=bitcast(align,text::TextAlignment);
    float reference_width=sample==0 ? 0 : sample==1 ? 18 : size;
    float offset=align==0 ? 0 : (reference_width-positions.width)/(align==1 ? 2.0f : 1.0f);
    float x=(20+(float)phase*0.25f)/scale; float y=8/scale;
    float second_x=x+20/scale; float second_y=y+34/scale;
    text::GlyphRasterMode mode=sample==1 ? text::GlyphRasterMode.PREFER_COLR : text::GlyphRasterMode.OUTLINE;
    ui::GlyphLinePaintPass pass=sample==4 ? ui::GlyphLinePaintPass.BACKGROUND : sample==5 ? ui::GlyphLinePaintPass.FOREGROUND : ui::GlyphLinePaintPass.BOTH;
    bool clipped=variant!=0; uint palette=variant;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    ui::StyledGlyphInstance[64] first,second; ui::StyledGlyphOp[64] first_ops,second_ops;
    text::StyledTextLine adjusted=decorated.with_len(sample%2 ? uint::max : 0)!;
    check(adjusted.length()! == (sample%2 ? uint::max : 0) && decorated.length()! == value.len,"Styled metadata override preserves independent source length");
    // Exercise lazy first fill through either the original owner or its view.
    ui::StyledGlyphLineInfo first_info=scene.prepare_styled_line_glyphs(variant ? adjusted : decorated,first[..],first_ops[..],x,y,height,scale,alignment,{reference_width,true},mode,palette,pass)!;
    uint uploads=scene.atlas.glyphs.count;
    ui::StyledGlyphLineInfo second_info=scene.prepare_styled_line_glyphs(variant ? decorated : adjusted,second[..],second_ops[..],second_x,second_y,height,scale,alignment,{reference_width,true},mode,palette,pass)!;
    adjusted.release()!;
    check(scene.atlas.glyphs.count==uploads,"Integer device translation reuses exact raster/Atlas keys");
    foreach (&instance : second[:second_info.instances]) instance.foreground={0.2f,0.5f,0.07f,0.65f};
    Interval[] expected=mem::new_array(Interval,W*H); defer mem::free(expected);
    for (uint draw=0;draw<2;draw++)
    {
        float px=draw ? second_x : x; float py=draw ? second_y : y; float opacity=draw ? 0.75f : 0.5f;
        if (pass!=ui::GlyphLinePaintPass.FOREGROUND) backgrounds(expected,positions,styles[:style_count],px,py,height,offset,scale,opacity,clipped,line,runs[:run_count],size);
        if (pass!=ui::GlyphLinePaintPass.BACKGROUND) foreground(expected,positions,styles[:style_count],px,py,height,offset,scale,opacity,clipped,line,runs[:run_count],mode,palette,size,draw!=0);
        foreach (i,glyph : positions.glyphs[:pass==ui::GlyphLinePaintPass.BACKGROUND ? 0 : positions.count])
        {
            ui::GlyphPlacement wanted=independently_place(px+offset+glyph.x,py+(height-positions.baseline-positions.descent)/2+positions.baseline+glyph.y,scale);
            ui::GlyphPlacement actual=(draw ? second[i] : first[i]).instance.placement;
            check(actual.device_x==wanted.device_x && actual.device_y==wanted.device_y && actual.phase.x==wanted.phase.x,"Styled placement matches independent original SDK origins, strict forced transform, paint baseline and quantization");
        }
    }
    line.release()!; decorated.release()!; service.close()!; system.close()!;
    if (fallback.registry) fallback.release()!; if (primary.registry) primary.release()!; if (target.registry) target.release()!; if (file.registry) file.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"Styled packet reference and all source/native owners retire before Scene/GPU use");
    if (pass==ui::GlyphLinePaintPass.BACKGROUND) scene.reset_text()!;
    if (clipped)
    { scene.@clip({12,13,72,49}) { scene.styled_glyph_line(first[:first_info.instances],first_ops[:first_info.operations],0.5f)!; scene.styled_glyph_line(second[:second_info.instances],second_ops[:second_info.operations],0.75f)!; }!; }
    else { scene.styled_glyph_line(first[:first_info.instances],first_ops[:first_info.operations],0.5f)!; scene.styled_glyph_line(second[:second_info.instances],second_ops[:second_info.operations],0.75f)!; }
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    compare(bytes,expected,sample,phase,scale); frames++;
}
// Whole-line SDK masks remain the independent oracle. Reassemble preserved
// source glyphs from direct splits or a forward cursor at their source advances.
struct FragmentPaint @private
{
    ui::StyledGlyphInstance[8] instances; ui::StyledGlyphOp[24] operations;
    ui::StyledGlyphLineInfo info;
}
fn void? capture_fragments(gpu::Offscreen* device,uint sample,bool incremental) @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!;
    char[] bytes_font=sample==0 ? (char[])font_fixture::NARROW[..] : sample==1 ? (char[])font_fixture::LIGATURE[..] : (char[])font_fixture::COLOR[..];
    text::FontFile file=text::font_bytes(&fonts,bytes_font)!;
    text::Font font=file.select(sample==0 ? "GPUI-C3-TestFont" : sample==1 ? "GPUI-C3-LigatureFont" : "GPUI-C3-ColorFont")!;
    text::TextSystem system; system.init()!; text::WindowTextSystem service; service.init(&system)!;
    float size=sample==0 ? 15.5f : 20; float scale=sample==0 ? 1.25f : 1.5f;
    float x=11.0625f/scale; float y=6.0625f/scale; float height=22.5f;
    text::TextRun[1] styles={{.length=4,.font=font,.color={0.2f,0.5f,0.07f,0.65f}}};
    text::StyledTextLine source=service.shape_line("ABAB",size,styles[..])!;
    text::TextLine original=source.layout()!;
    Source* positions=mem::new(Source); defer mem::free(positions); positions.value="ABAB"; original_positions(original,positions);
    text::ShapedRun[16] runs; uint count=original.copy_shaped_runs(0,runs[..])!;
    text::GlyphRasterMode mode=sample==2 ? text::GlyphRasterMode.PREFER_COLR : text::GlyphRasterMode.OUTLINE;
    Interval[] expected=mem::new_array(Interval,W*H); defer mem::free(expected);
    foreground(expected,positions,styles[..],x,y,height,0,scale,0.65f,false,original,runs[:count],mode,0,size,false);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    FragmentPaint whole; whole.info=scene.prepare_styled_line_glyphs(source,whole.instances[..],whole.operations[..],x,y,height,scale,text::TextAlignment.START,{},mode,0,ui::GlyphLinePaintPass.FOREGROUND)!;
    uint uploads=scene.atlas.glyphs.count;
    FragmentPaint[4] pieces; uint used=0;
    if (incremental)
    {
        text::StyledLineCursor cursor=source.cursor()!;
        for (uint at=1;at<=4;at++)
        {
            float origin=cursor.x_offset()!;
            text::StyledTextLine piece=cursor.take_until(at)!;
            FragmentPaint* paint=&pieces[used++];
            paint.info=scene.prepare_styled_line_glyphs(piece,paint.instances[..],paint.operations[..],x+origin,y,height,scale,text::TextAlignment.START,{},mode,0,ui::GlyphLinePaintPass.FOREGROUND)!;
            piece.release()!;
        }
        cursor.release()!;
    }
    else
    {
        text::StyledTextLineSplit split=source.split_at(1)!;
        float offset=split.prefix.measurements()!.width;
        pieces[0].info=scene.prepare_styled_line_glyphs(split.prefix,pieces[0].instances[..],pieces[0].operations[..],x,y,height,scale,text::TextAlignment.START,{},mode,0,ui::GlyphLinePaintPass.FOREGROUND)!;
        pieces[1].info=scene.prepare_styled_line_glyphs(split.suffix,pieces[1].instances[..],pieces[1].operations[..],x+offset,y,height,scale,text::TextAlignment.START,{},mode,0,ui::GlyphLinePaintPass.FOREGROUND)!;
        used=2; split.dispose();
    }
    check(scene.atlas.glyphs.count==uploads,"Stored fragments reuse exact original physical raster/Atlas identities");
    original.release()!; source.release()!; service.close()!; system.close()!; file.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"All original/fragment/cursor native owners retire before prepared fragment GPU use");
    foreach (&paint : pieces[:used]) scene.styled_glyph_line(paint.instances[:paint.info.instances],paint.operations[:paint.info.operations],0.65f)!;
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    compare(bytes,expected,6+sample,incremental ? 1 : 0,scale); frames++;
}
fn void? run(gpu::PixelBackend selected={})
{
    comparisons=0;mismatches=0;maximum_error=0;frames=0;maximum_interval_span=0;
    gpu::Offscreen device; gpu::open_offscreen_backend(&device,W,H,selected)!; defer device.close()!!;
    for (uint sample=0;sample<6;sample++) for (uint variant=0;variant<2;variant++) capture_case(&device,sample,variant)!;
    for (uint sample=0;sample<3;sample++) { capture_fragments(&device,sample,false)!; capture_fragments(&device,sample,true)!; }
    io::printfn("Actual styled-glyph GPU: %d representative frames, %d channel comparisons, %d mismatches, max ideal error%d/255, max propagated interval span%d; independent SDK origins/masks, authored styles/source endpoint formulas; fractional/forced/features/fallback/COLR/combining, allalignments/zero+narrow widths, BG-only reset/recolor/translation/clip after source closure. Exhaustive phase/scale/platform matrix deferred; no window",frames,comparisons,mismatches,maximum_error,maximum_interval_span);
}
fn int main() @if(!$defined(gpu::BACKEND_PIXEL_MATRIX))
{
    if (catch err=run()) { io::eprintfn("Styled-line GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
