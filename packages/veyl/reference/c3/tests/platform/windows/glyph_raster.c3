// Independent native SDK oracle for original project font outlines/COLR data.
// Microsoft SDK declarations: dwrite.h/dwrite_3.h, 10.0.26100.0. Selected GPUI
// raster concepts: Zed Industries, Apache-2.0; no production raster helper used.
module native_glyph_raster_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
import font_fixture, fallback_checks, ownership, render::color, std::math, std::io;
alias dw=module platform::windows::dwrite;
alias checks=module fallback_checks;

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
alias SdkCreateParams=fn int(dw::Object*,dw::Object**);
alias SdkParamsFloat=fn float(dw::Object*);
alias SdkParamsGeometry=fn uint(dw::Object*);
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
fn void oracle_layer(Oracle* result,dw::Object* factory,OracleRun* run,float x,float y,uint mode,uint fit,color::Linear ink,bool foreground,bool subpixel=false)
{
    dw::Object* analysis; defer dw::release(&analysis);
    int status=((SdkAnalyse)factory.table[31])(factory,run,null,mode,0,fit,subpixel ? 0 : 1,x,y,&analysis);
    checks::check(dw::acquired(status,analysis),"Independent Factory3 SDK grayscale analysis opens on the retained physical glyph");
    dw::Rect rect;
    checks::check(((dw::AlphaBounds)analysis.table[3])(analysis,subpixel ? 1 : 0,&rect)>=0 && rect.right>=rect.left && rect.bottom>=rect.top,"Independent SDK selected texture bounds are ordered signed device coordinates");
    if (rect.right==rect.left || rect.bottom==rect.top) return;
    uint width=(uint)(rect.right-rect.left); uint height=(uint)(rect.bottom-rect.top);
    uint area=width*height; uint length=area*(subpixel ? 4 : 1); uint offset=result.info.mask_bytes;
    checks::check(result.info.layers<64 && length<=result.masks.len-offset,"Independent authored-fixture masks fit the oracle's explicit bound");
    if (subpixel)
    {
        char[] raw=mem::new_array(char,(sz)area*3); defer mem::free(raw);
        checks::check(((dw::Alpha)analysis.table[4])(analysis,1,&rect,raw.ptr,area*3)>=0,"Independent SDK supplies three distinct ClearType channels");
        for (uint pixel=0;pixel<area;pixel++)
        {
            for (uint channel=0;channel<3;channel++) result.masks[offset+pixel*4+channel]=raw[pixel*3+channel];
            result.masks[offset+pixel*4+3]=0;
        }
    }
    else { checks::check(((dw::Alpha)analysis.table[4])(analysis,0,&rect,&result.masks[offset],length)>=0,"Independent SDK supplies raw single-channel grayscale coverage"); }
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
    checks::check(dw::acquired(status,factory),"Independent SDK oracle obtains a temporary Factory3 interface");
    float em=(float)((double)options.font_size*(double)options.scale);
    uint mode=uint::max; uint fit=uint::max;
    checks::check(((SdkRecommend)face.table[44])(face,em,96,96,null,0,0,0,null,&mode,&fit)>=0,"Independent actual Face3 selects rendering/grid-fit mode at device em");
    if (mode==6) mode=5; // Chosen raster policy: outline recommendation -> symmetric natural bitmap.
    float advance=0; OracleOffset offset;
    OracleRun run={face,em,1,&glyph,&advance,&offset,0,0}; float phase=(float)options.phase.x*0.25f;
    if (options.mode!=text::GlyphRasterMode.PREFER_COLR)
    {
        bool subpixel=options.mode==text::GlyphRasterMode.SUBPIXEL;
        result.info.kind=subpixel ? text::GlyphRasterKind.SUBPIXEL : text::GlyphRasterKind.OUTLINE;
        oracle_layer(result,factory,&run,phase,0,mode,fit,{1,1,1,1},true,subpixel);
    }
    else
    {
        status=((dw::QueryObject)source.factory.table[0])(source.factory,&sdk_factory4,&colors);
        checks::check(dw::acquired(status,colors),"Independent SDK oracle obtains a temporary Factory4 color interface");
        status=((SdkTranslate)colors.table[40])(colors,{phase,0},&run,null,7,0,null,options.palette,&enumerator);
        bool opened=dw::acquired(status,enumerator);
        if (status==-2003283956)
        {
            checks::check(!enumerator,"Independent SDK reports explicit NOCOLOR without a returned enumerator");
            result.info.kind=text::GlyphRasterKind.OUTLINE;
            oracle_layer(result,factory,&run,phase,0,mode,fit,{1,1,1,1},true);
        }
        else
        {
            checks::check(opened,"Independent SDK singleton color translation succeeds for authored COLR glyphs");
            bool colr=false;
            while (true)
            {
                int next=0; checks::check(((dw::MoveColor)enumerator.table[3])(enumerator,&next)>=0,"Independent color enumerator advances");
                if (!next) break;
                OracleColorRun1* layer;
                checks::check(((SdkCurrent)enumerator.table[5])(enumerator,&layer)>=0 && layer,"Independent color enumerator returns an ordered native layer");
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
fn void agree(text::TextLine line,text::ShapedFontId font,ushort glyph,text::GlyphRasterOptions options)
{
    uint live=dw::live_objects;
    Oracle* expected=mem::new(Oracle); defer mem::free(expected); oracle(line,font,glyph,options,expected);
    checks::check(dw::live_objects==live,"Independent SDK oracle retires every temporary factory/enumerator/analysis reference");
    text::GlyphRasterInfo info=line.shaped_glyph_raster_info(font,{glyph},options)!!;
    checks::check(info_equal(info,expected.info) && dw::live_objects==live,"Public raster size query exactly matches independent signed bounds, layer count and packed A8 capacity");
    char[] masks=mem::new_array(char,(sz)info.mask_bytes+8); defer mem::free(masks);
    text::GlyphRasterLayer[] layers=mem::new_array(text::GlyphRasterLayer,(sz)info.layers+1); defer mem::free(layers);
    foreach (&byte : masks) *byte=0xa5;
    layers[info.layers].bounds.x=777; layers[info.layers].offset=991;
    text::GlyphRasterInfo filled=line.rasterize_shaped_glyph(font,{glyph},options,masks,layers)!!;
    checks::check(info_equal(info,filled) && dw::live_objects==live,"Fill returns the same exact query capacities and balances every native scratch reference");
    for (uint i=0;i<info.layers;i++)
    {
        text::GlyphRasterLayer actual=layers[i]; text::GlyphRasterLayer reference=expected.layers[i];
        checks::check(bounds_equal(actual.bounds,reference.bounds) && actual.offset==reference.offset && actual.length==reference.length && actual.foreground==reference.foreground && color_equal(actual.color,reference.color),"Each copied ordered layer matches independent native rectangle, packed offset, foreground role and linear palette color");
    }
    for (uint i=0;i<info.mask_bytes;i++) checks::check(masks[i]==expected.masks[i],"Every copied selected-format byte matches independent Factory3 coverage at the requested phase and scaled em");
    if (info.kind==text::GlyphRasterKind.SUBPIXEL)
    {
        for (uint i=3;i<info.mask_bytes;i+=4) checks::check(!masks[i],"RGB0 reserved alpha remains zero for every copied pixel");
    }
    foreach (byte : masks[info.mask_bytes:8]) checks::check(byte==0xa5,"Fill preserves caller byte capacity beyond the exact mask payload");
    checks::check(layers[info.layers].bounds.x==777 && layers[info.layers].offset==991,"Fill preserves caller layer capacity beyond its exact output");
    if (info.layers)
    {
        foreach (&byte : masks) *byte=0xa5; layers[0].bounds.x=333;
        checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{glyph},options,masks[:info.mask_bytes-1],layers),text::TEXT_FULL) && layers[0].bounds.x==333,"Short mask capacity leaves copied layer metadata unchanged");
        foreach (byte : masks) checks::check(byte==0xa5,"Short mask capacity leaves every caller byte unchanged");
        checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{glyph},options,masks,layers[:info.layers-1]),text::TEXT_FULL) && layers[0].bounds.x==333,"Short layer capacity leaves both caller outputs unchanged");
        foreach (byte : masks) checks::check(byte==0xa5,"Short layer capacity publishes no partial masks");
    }
    checks::check(dw::live_objects==live,"Exact/oversized/short caller capacity paths retire native resources");
}

enum Failure { NONE, UNAVAILABLE, QUERY_REF, RECOMMEND, BAD_RECOMMEND, ANALYSIS_REF, SECOND_BOUNDS, BAD_BOUNDS, HUGE_BOUNDS, UNION_BOUNDS, SECOND_ALPHA, THIRD_NEXT, THIRD_CURRENT, BAD_COLOR, UNSUPPORTED, MANY_LAYERS }
Failure failure;
dw::GlyphRasterApi saved_api;
uint queries,recommendations,analyses,bounds_calls,alphas,next_calls,current_calls,draws;
bool expect_subpixel;
dw::NativeColorRun1 synthetic;
dw::Object* selected_face;
ushort synthetic_index=5;
float synthetic_advance;
dw::GlyphOffset synthetic_offset;
fn int query(dw::Object* source,dw::Guid* iid,dw::Object** output)
{
    queries++;
    if (failure==Failure.UNAVAILABLE) { *output=null; return -2147467262; }
    int status=saved_api.query(source,iid,output);
    return failure==Failure.QUERY_REF ? -2147467259 : status;
}
fn int recommend(dw::Object* face,float em,float xdpi,float ydpi,dw::Matrix* transform,int sideways,uint threshold,uint measuring,dw::Object* parameters,uint* mode,uint* fit)
{
    recommendations++;
    checks::check(face==selected_face && xdpi==96 && ydpi==96 && !transform && !sideways && !threshold && !measuring && !parameters,"Production recommendation uses the exact retained Face3 and pinned natural 96dpi policy");
    if (failure==Failure.RECOMMEND) return -2147467259;
    int status=saved_api.recommend(face,em,xdpi,ydpi,transform,sideways,threshold,measuring,parameters,mode,fit);
    if (failure==Failure.BAD_RECOMMEND) *mode=uint::max;
    return status;
}
fn int analyse(dw::Object* factory,dw::GlyphRun* run,dw::Matrix* transform,uint mode,uint measuring,uint fit,uint antialias,float x,float y,dw::Object** output)
{
    analyses++; checks::check(!transform && !measuring && antialias==(expect_subpixel ? 0U : 1U),"Production analyses use selected grayscale/ClearType antialias, natural measuring and no caller transform");
    int status=saved_api.analyse(factory,run,transform,mode,measuring,fit,antialias,x,y,output);
    return failure==Failure.ANALYSIS_REF && analyses==(expect_subpixel ? 1U : 2U) ? -2147467259 : status;
}
fn int bounds(dw::Object* analysis,uint kind,dw::Rect* output)
{
    bounds_calls++; checks::check(kind==(expect_subpixel ? 1U : 0U),"Production raster requests selected A8/ClearType texture bounds");
    int status=saved_api.bounds(analysis,kind,output);
    if (failure==Failure.SECOND_BOUNDS && bounds_calls==(expect_subpixel ? 1U : 2U)) return -2147467259;
    if (failure==Failure.BAD_BOUNDS) output.right=output.left-1;
    if (failure==Failure.HUGE_BOUNDS) { output.right=output.left+2049; output.bottom=output.top+1; }
    if (failure==Failure.UNION_BOUNDS && bounds_calls==2) { *output={3000,0,3010,10}; }
    return status;
}
fn int alpha(dw::Object* analysis,uint kind,dw::Rect* rect,char* output,uint length)
{
    alphas++; checks::check(kind==(expect_subpixel ? 1U : 0U) && length==(uint)(rect.right-rect.left)*(uint)(rect.bottom-rect.top)*(expect_subpixel ? 3U : 1U),"Production alpha extraction requests exact native A8 or three-channel byte length");
    int status=saved_api.alpha(analysis,kind,rect,output,length);
    return failure==Failure.SECOND_ALPHA && alphas==(expect_subpixel ? 1U : 2U) ? -2147467259 : status;
}
fn int next(dw::Object* enumerator,int* output)
{
    next_calls++;
    if (failure==Failure.MANY_LAYERS) { *output=1; return 0; }
    int status=saved_api.next(enumerator,output);
    return failure==Failure.THIRD_NEXT && next_calls==3 ? -2147467259 : status;
}
fn int current(dw::Object* enumerator,dw::NativeColorRun1** output)
{
    current_calls++;
    if (failure==Failure.MANY_LAYERS)
    {
        synthetic={.base={.run={.face=selected_face,.size=20,.count=1,.indices=&synthetic_index,.advances=&synthetic_advance,.offsets=&synthetic_offset},.color={1,0,0,1}},.format=4};
        *output=&synthetic; return 0;
    }
    int status=saved_api.current(enumerator,output);
    if (failure==Failure.THIRD_CURRENT && current_calls==3) return -2147467259;
    if (status>=0 && *output && (failure==Failure.BAD_COLOR || failure==Failure.UNSUPPORTED))
    {
        synthetic=**output;
        if (failure==Failure.BAD_COLOR) { synthetic.base.color.r=bitcast(0x7fc00000U,float); }
        else { synthetic.format=8; }
        *output=&synthetic;
    }
    return status;
}
fn int unexpected_draw(dw::Object* ignored,void* context,dw::Callback* callback,float x,float y)
{ draws++; return -2147467259; }
fn void reset_counts() { queries=recommendations=analyses=bounds_calls=alphas=next_calls=current_calls=0; }
fn void failures(text::TextLine line,text::ShapedFontId font)
{
    dw::Layout* native=text::line_resource(line)!!.layout.state; selected_face=native.shaped.faces[font.index].face;
    saved_api=dw::glyph_raster_api; defer { dw::glyph_raster_api=saved_api; failure=Failure.NONE; selected_face=null; }
    dw::glyph_raster_api={&query,&recommend,&analyse,saved_api.translate,&next,&current,&bounds,&alpha};
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR;
    reset_counts(); uint live=dw::live_objects;
    (void)line.shaped_glyph_raster_info(font,{2},options)!!;
    checks::check(!alphas && analyses==3 && bounds_calls==3 && dw::live_objects==live,"Info query computes exact COLR layer capacities without creating any mask pixels");
    char[4096] masks; text::GlyphRasterLayer[4] layers;
    Failure[14] probes={Failure.UNAVAILABLE,Failure.QUERY_REF,Failure.RECOMMEND,Failure.BAD_RECOMMEND,Failure.ANALYSIS_REF,Failure.SECOND_BOUNDS,Failure.BAD_BOUNDS,Failure.HUGE_BOUNDS,Failure.UNION_BOUNDS,Failure.SECOND_ALPHA,Failure.THIRD_NEXT,Failure.THIRD_CURRENT,Failure.BAD_COLOR,Failure.UNSUPPORTED};
    foreach (probe : probes)
    {
        failure=probe; reset_counts(); foreach (&byte : masks) *byte=0xa5; layers[0].bounds.x=777; layers[0].offset=991;
        fault expected=probe==Failure.UNAVAILABLE ? text::GLYPH_RASTER_UNAVAILABLE : probe==Failure.UNSUPPORTED ? text::GLYPH_RASTER_UNSUPPORTED : (probe==Failure.HUGE_BOUNDS || probe==Failure.UNION_BOUNDS) ? text::TEXT_FULL : text::TEXT_FAILED;
        checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..]),expected),"Injected query/recommendation/late layer/analysis/bounds/alpha faults have explicit native outcomes");
        checks::check(layers[0].bounds.x==777 && layers[0].offset==991 && dw::live_objects==live,"Every early/late native failure preserves caller metadata and retires factories/enumerator/staged analyses");
        foreach (byte : masks) checks::check(byte==0xa5,"Even an alpha failure after earlier mask extraction publishes no caller bytes");
    }
    failure=Failure.MANY_LAYERS; reset_counts();
    checks::check(checks::@fault_is(line.shaped_glyph_raster_info(font,{2},options),text::TEXT_FULL) && dw::live_objects==live,"Unbounded successful native layer stream stops at64 pieces and closes every staged analysis");
    failure=Failure.NONE; reset_counts();
    text::GlyphRasterOptions invalid=options; invalid.phase.y=1;
    checks::check(checks::@fault_is(line.shaped_glyph_raster_info(font,{2},invalid),text::INVALID_TEXT) && checks::@fault_is(line.shaped_glyph_raster_info(font,{11},options),text::INVALID_GLYPH_ID) && !queries && !recommendations,"Invalid options/glyphs reject before raster ABI calls");
    dw::Object* original=native.layout; dw::Object* original_colors=native.color_factory;
    void*[slots::IDWRITETEXTLAYOUT_DRAW+1] table; table[slots::IDWRITETEXTLAYOUT_DRAW]=(void*)&unexpected_draw;
    dw::Object shim={&table[0]}; native.layout=&shim; defer native.layout=original; draws=0;
    (void)line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..])!!;
    checks::check(!draws && native.color_factory==original_colors && dw::live_objects==live,"Successful retry uses retained physical face without another layout Draw or retained color-factory mutation");
}
fn void subpixel_failures(text::TextLine line,text::ShapedFontId font)
{
    dw::Layout* native=text::line_resource(line)!!.layout.state; selected_face=native.shaped.faces[font.index].face;
    saved_api=dw::glyph_raster_api; expect_subpixel=true;
    defer { dw::glyph_raster_api=saved_api; failure=Failure.NONE; selected_face=null; expect_subpixel=false; }
    dw::glyph_raster_api={&query,&recommend,&analyse,saved_api.translate,&next,&current,&bounds,&alpha};
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.SUBPIXEL;
    char[16384] masks; text::GlyphRasterLayer[1] layers; uint live=dw::live_objects;
    Failure[9] probes={Failure.UNAVAILABLE,Failure.QUERY_REF,Failure.RECOMMEND,Failure.BAD_RECOMMEND,Failure.ANALYSIS_REF,Failure.SECOND_BOUNDS,Failure.BAD_BOUNDS,Failure.HUGE_BOUNDS,Failure.SECOND_ALPHA};
    foreach (probe : probes)
    {
        failure=probe; reset_counts(); foreach (&byte : masks) *byte=0xa5; layers[0].offset=991;
        fault expected=probe==Failure.UNAVAILABLE ? text::GLYPH_RASTER_UNAVAILABLE : probe==Failure.HUGE_BOUNDS ? text::TEXT_FULL : text::TEXT_FAILED;
        checks::check(checks::@fault_is(line.rasterize_shaped_glyph(font,{2},options,masks[..],layers[..]),expected),"Injected ClearType query/analysis/bounds/extraction faults return checked errors");
        checks::check(layers[0].offset==991 && dw::live_objects==live,"ClearType failure preserves caller metadata and releases partial returned interfaces");
        foreach (byte : masks) checks::check(byte==0xa5,"ClearType extraction failure publishes no partially expanded RGB0 pixels");
    }
    failure=Failure.NONE; reset_counts();
    text::GlyphRasterInfo info=line.shaped_glyph_raster_info(font,{2},options)!!;
    checks::check(info.kind==text::GlyphRasterKind.SUBPIXEL && !alphas && analyses==1 && bounds_calls==1,"ClearType size query performs one texture1 bounds query without requesting pixels");
    agree(line,font,2,options);
}
int policy_query_result=1;
uint policy_query_value=2;
fn int policy_query(uint action,uint size,void* output,uint flags)
{
    checks::check(action==0x200a && !size && output && !flags,"System text policy queries only SPI_GETFONTSMOOTHINGTYPE with source flags");
    *(uint*)output=policy_query_value; return policy_query_result;
}
dw::SubpixelSettingsApi saved_settings_api;
uint settings_failure;
fn int settings_factory(uint kind,dw::Guid* guid,dw::Object** output)
{
    int status=saved_settings_api.factory(kind,guid,output);
    return settings_failure==1 ? -2147467259 : status;
}
fn int settings_parameters(dw::Object* factory,dw::Object** output)
{
    int status=saved_settings_api.parameters(factory,output);
    return settings_failure==2 ? -2147467259 : status;
}
fn float settings_gamma(dw::Object* parameters)
{ return settings_failure==3 ? bitcast(0x7fc00000U,float) : settings_failure==4 ? 0 : saved_settings_api.gamma(parameters); }
fn float settings_contrast(dw::Object* parameters)
{ return settings_failure==5 ? -1 : settings_failure==11 ? 1.75f : saved_settings_api.contrast(parameters); }
fn uint settings_geometry(dw::Object* parameters)
{ return settings_failure==6 ? 3 : saved_settings_api.geometry(parameters); }
fn int settings_params1(dw::Object* params,dw::Guid* guid,dw::Object** output)
{ int status=saved_settings_api.params1(params,guid,output); return settings_failure==7 ? -2147467259 : status; }
fn float settings_grayscale(dw::Object* params)
{ return settings_failure==8 ? bitcast(0x7fc00000U,float) : settings_failure==9 ? -1 : settings_failure==10 ? 11 : settings_failure==11 ? 0.625f : saved_settings_api.grayscale_contrast(params); }
fn void settings()
{
    uint baseline=dw::live_objects;
    dw::Object* factory; dw::Object* parameters; dw::Object* extended; defer { dw::release(&extended); dw::release(&parameters); dw::release(&factory); }
    int status=dw::create_factory(0,&dw::factory_guid,&factory);
    checks::check(dw::acquired(status,factory),"Independent SDK settings creates scoped DirectWrite factory");
    status=((SdkCreateParams)factory.table[10])(factory,&parameters);
    checks::check(dw::acquired(status,parameters),"Independent SDK creates scoped native rendering parameters");
    float gamma=((SdkParamsFloat)parameters.table[3])(parameters);
    float contrast=((SdkParamsFloat)parameters.table[4])(parameters);
    uint geometry=((SdkParamsGeometry)parameters.table[6])(parameters);
    dw::Guid sdk_params1={0x94413cf4,0xa6fc,0x4248,{0x8b,0x50,0x66,0x74,0x34,0x8f,0xca,0xd3}};
    checks::check(dw::acquired(((dw::QueryObject)parameters.table[0])(parameters,&sdk_params1,&extended),extended),"Independent SDK RenderingParams1 interface opens");
    float grayscale=((SdkParamsFloat)extended.table[8])(extended);
    text::SubpixelSettings actual=text::system_subpixel_settings()!!;
    text::SubpixelSettings expected=text::subpixel_settings(gamma,contrast,geometry==2,grayscale);
    checks::check(actual.valid() && actual.grayscale_contrast==grayscale && actual.contrast==contrast && actual.bgr==(geometry==2) && dw::live_objects==baseline+3,"Public copied settings match independent native contrast/BGR and retire their temporary objects");
    for (uint i=0;i<4;i++) checks::check(actual.gamma_ratios[i]==expected.gamma_ratios[i],"System gamma is converted using the pinned gamma ratio table");
    text::SubpixelSettings identity=text::subpixel_settings(1,0,true);
    checks::check(identity.valid() && identity.bgr && !identity.contrast && !identity.gamma_ratios[0] && !identity.gamma_ratios[1] && !identity.gamma_ratios[2] && !identity.gamma_ratios[3],"Gamma1 and contrast0 explicitly disable correction while retaining BGR selection");
    expected=text::subpixel_settings(1.8f);
    checks::check(close(expected.gamma_ratios[0],0.14805487f) && close(expected.gamma_ratios[1],-0.89459449f) && close(expected.gamma_ratios[2],1.4759088f) && close(expected.gamma_ratios[3],-0.32466823f),"Gamma1.8 follows independently calculated pinned coefficients");
    checks::check(!text::subpixel_settings(bitcast(0x7fc00000U,float)).valid() && !text::subpixel_settings(1.8f,-1).valid(),"Malformed gamma/contrast stay invalid copied values");
    dw::SubpixelSystemQuery saved=dw::subpixel_system_query; dw::subpixel_system_query=&policy_query; defer dw::subpixel_system_query=saved;
    policy_query_result=1; policy_query_value=2; checks::check(text::system_subpixel_rendering(),"Successful ClearType SPI selects source subpixel preference");
    policy_query_value=1; checks::check(!text::system_subpixel_rendering(),"Successful standard smoothing SPI selects source grayscale preference");
    policy_query_result=0; checks::check(text::system_subpixel_rendering(),"SPI failure follows source intentional true fallback");
    saved_settings_api=dw::subpixel_settings_api;
    dw::subpixel_settings_api={&settings_factory,&settings_parameters,&settings_gamma,&settings_contrast,&settings_geometry,&settings_params1,&settings_grayscale};
    defer { dw::subpixel_settings_api=saved_settings_api; settings_failure=0; }
    for (uint probe=1;probe<=10;probe++)
    {
        settings_failure=probe;
        fault expected_fault=(probe==1 || probe==7) ? text::GLYPH_RASTER_UNAVAILABLE : text::TEXT_FAILED;
        checks::check(checks::@fault_is(text::system_subpixel_settings(),expected_fault) && dw::live_objects==baseline+3,
            "Native settings failure/partial returned references/nonfinite gamma/zero gamma/contrast/geometry reject and release all temporary objects");
    }
    settings_failure=11; actual=text::system_subpixel_settings()!!;
    checks::check(actual.grayscale_contrast==0.625f && actual.contrast==1.75f && dw::live_objects==baseline+3,"Independent grayscale contrast getter never substitutes the subpixel contrast");
    dw::subpixel_settings_api.params1=null;
    checks::check(checks::@fault_is(text::system_subpixel_settings(),text::GLYPH_RASTER_UNAVAILABLE) && dw::live_objects==baseline+3,"Missing extended getter interface rejects without temporary acquisitions");
}
fn text::ShapedFontId first_font(text::TextLine line)
{ text::ShapedRun[1] runs; checks::check(line.copy_shaped_runs(0,runs[..])!!==1,"Fixture line exposes its original physical run"); return runs[0].font; }
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::TextSystem system; system.init()!!;
    text::FontFile color_font=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    text::Font selected=color_font.select("GPUI-C3-ColorFont")!!;
    text::TextLine line=system.layout_line("A B",20,system.font_id(selected.with_features(text::disable_ligatures())!!)!!)!!;
    text::ShapedFontId font=first_font(line);
    for (uint phase=0;phase<4;phase++)
    {
        text::GlyphRasterOptions options=text::glyph_raster_options(15.5f,1.375f); options.phase.x=phase;
        agree(line,font,2,options); options.mode=text::GlyphRasterMode.SUBPIXEL;
        agree(line,font,2,options); agree(line,font,1,options); agree(line,font,0,options);
        options.mode=text::GlyphRasterMode.PREFER_COLR;
        for (uint palette=0;palette<2;palette++) { options.palette=palette; agree(line,font,2,options); }
        agree(line,font,3,options); agree(line,font,1,options); agree(line,font,0,options);
    }
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR;
    Oracle* palette=mem::new(Oracle); defer mem::free(palette); oracle(line,font,2,options,palette);
    checks::check(palette.info.layers==3 && !palette.layers[0].foreground && !palette.layers[1].foreground && palette.layers[2].foreground && color_equal(palette.layers[0].color,{linear(80.0f/255),linear(40.0f/255),linear(220.0f/255),1}) && close(palette.layers[1].color.a,128.0f/255),"Original authored COLR palette0 has ordered opaque/translucent palette layers followed by canonical foreground");
    uint maximum=0; text::GlyphRasterLayer translucent=palette.layers[1];
    foreach (byte : palette.masks[translucent.offset:translucent.length]) maximum=math::max(maximum,(uint)byte);
    checks::check(maximum>200,"A8 coverage remains independent of palette alpha rather than baking premultiplied color into the mask");
    failures(line,font);
    subpixel_failures(line,font); settings();
    text::TextLine ligature=system.layout_line("AB",20,system.font_id(selected)!!)!!;
    text::ShapedFontId ligature_font=first_font(ligature); text::ShapedGlyph[1] glyphs;
    checks::check(ligature.copy_shaped_glyphs(0,glyphs[..])!!==1 && glyphs[0].id.value==4,"Original AB fixture shapes to physical ligature4 before singleton raster");
    agree(ligature,ligature_font,4,options); options.palette=1; options.scale=0.75f; agree(ligature,ligature_font,4,options);
    text::FontFile bearing=text::font_bytes(&registry,font_fixture::BEARING[..])!!;
    text::TextLine bearing_line=system.layout_line("B",20,system.font_id(bearing.select("GPUI-C3-BearingFont")!!)!!)!!;
    text::ShapedFontId bearing_font=first_font(bearing_line); options=text::glyph_raster_options(20);
    agree(bearing_line,bearing_font,3,options);
    checks::check(bearing_line.shaped_glyph_raster_info(bearing_font,{3},options)!!.bounds.x<0,"Original negative-bearing glyph preserves signed left device origin");
    text::FontFile primary=text::font_bytes(&registry,font_fixture::ONLY_A[..])!!;
    text::Font[1] targets={selected}; text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!!;
    text::TextLine fallback=system.layout_line("AB",20,system.font_id(primary.select("GPUI-C3-OnlyA")!!.with_fallbacks(policy)!!)!!)!!;
    text::ShapedRun[2] runs; checks::check(fallback.copy_shaped_runs(0,runs[..])!!==2,"Sparse original fallback line retains both actual physical font views");
    foreach (run : runs) { (void)fallback.copy_shaped_glyphs(run.first,glyphs[..])!!; agree(fallback,run.font,(ushort)glyphs[0].id.value,options); }
    text::TextLine clone=line.clone()!!; line.release()!!; color_font.release()!!; bearing.release()!!; primary.release()!!; policy.release()!!; system.clear()!!;
    options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.PREFER_COLR; agree(clone,font,2,options);
    char[4096] copied; text::GlyphRasterLayer[4] copied_layers;
    text::GlyphRasterInfo copy=clone.rasterize_shaped_glyph(font,{2},options,copied[..],copied_layers[..])!!; char first=copied[0];
    clone.release()!!; ligature.release()!!; bearing_line.release()!!; fallback.release()!!; system.close()!!; registry.close()!!;
    checks::check(copy.layers==3 && copied[0]==first && copied_layers[2].foreground && dw::live_objects==baseline,"Copied mask/color layers survive source/line closure and all native owners return to the actual entry baseline");
    io::printn("Native glyph raster V179/V279 passed: independent SDK A8/COLR/ClearType RGB0 channels/bounds, phases/scales, native settings/SPI policy, atomic capacity/native failures and retained lifetimes");
}
