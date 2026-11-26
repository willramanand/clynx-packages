// Retained physical glyph grayscale/ClearType/flat-COLR raster plan. Selected GPUI
// direct_write.rs633–912 contracts, Zed f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. Original bounded staging; flat COLR colors remain linear,
// ClearType extracts native three-channel coverage into copied RGB0 pixels.
module platform::windows::dwrite @private;
import text @public, text::backend @public, platform::windows::dwrite::slots @public, render::color, std::math;
alias RasterResult=text::backend::GlyphRasterResult;
alias RecommendGlyphMode=fn int(Object*,float,float,float,Matrix*,int,uint,uint,Object*,uint*,uint*);
alias AnalyseGlyph3=fn int(Object*,GlyphRun*,Matrix*,uint,uint,uint,uint,float,float,Object**);
Guid raster_factory3_guid={0x9a1b41c3,0xd3bb,0x466a,{0x87,0xfc,0xfe,0x67,0x55,0x6a,0x3b,0x65}};
struct GlyphRasterApi
{
    QueryObject query; RecommendGlyphMode recommend; AnalyseGlyph3 analyse; TranslateColor translate;
    MoveColor next; CurrentColor current; AlphaBounds bounds; Alpha alpha;
}
fn int raster_query(Object* object,Guid* guid,Object** output) @private => ((QueryObject)object.table[0])(object,guid,output);
fn int raster_recommend(Object* face,float em,float xdpi,float ydpi,Matrix* transform,int sideways,uint threshold,uint measuring,Object* parameters,uint* mode,uint* fit) @private
    => ((RecommendGlyphMode)face.table[slots::IDWRITEFONTFACE3_GETRECOMMENDEDRENDERINGMODE])(face,em,xdpi,ydpi,transform,sideways,threshold,measuring,parameters,mode,fit);
fn int raster_analyse(Object* factory,GlyphRun* run,Matrix* transform,uint mode,uint measuring,uint fit,uint antialias,float x,float y,Object** output) @private
    => ((AnalyseGlyph3)factory.table[slots::IDWRITEFACTORY3_CREATEGLYPHRUNANALYSIS])(factory,run,transform,mode,measuring,fit,antialias,x,y,output);
fn int raster_translate(Object* factory,NativePoint origin,GlyphRun* run,GlyphDescription* description,uint formats,uint measuring,Matrix* transform,uint palette,Object** output) @private
    => ((TranslateColor)factory.table[slots::IDWRITEFACTORY4_TRANSLATECOLORGLYPHRUN])(factory,origin,run,description,formats,measuring,transform,palette,output);
fn int raster_next(Object* enumerator,int* next) @private => ((MoveColor)enumerator.table[slots::IDWRITECOLORGLYPHRUNENUMERATOR_MOVENEXT])(enumerator,next);
fn int raster_current(Object* enumerator,NativeColorRun1** current) @private => ((CurrentColor)enumerator.table[slots::IDWRITECOLORGLYPHRUNENUMERATOR1_GETCURRENTRUN])(enumerator,current);
fn int raster_bounds(Object* analysis,uint kind,Rect* output) @private => ((AlphaBounds)analysis.table[slots::IDWRITEGLYPHRUNANALYSIS_GETALPHATEXTUREBOUNDS])(analysis,kind,output);
fn int raster_alpha(Object* analysis,uint kind,Rect* rect,char* output,uint length) @private => ((Alpha)analysis.table[slots::IDWRITEGLYPHRUNANALYSIS_CREATEALPHATEXTURE])(analysis,kind,rect,output,length);
GlyphRasterApi glyph_raster_api={&raster_query,&raster_recommend,&raster_analyse,&raster_translate,&raster_next,&raster_current,&raster_bounds,&raster_alpha};
struct GlyphRasterPlan
{
    text::backend::GlyphRasterData data;
    Object*[text::GLYPH_RASTER_LAYER_LIMIT] analyses;
    uint count,mode,fit,texture;
    Object* factory;
}
fn void GlyphRasterPlan.close(&self)
{
    foreach (&analysis : self.analyses[:self.count]) release(analysis);
    self.data.close(); self.count=0;
}
fn RasterResult GlyphRasterPlan.append(&self,GlyphRun* run,float x,float y,color::Linear ink,bool foreground)
{
    if (!valid_color_run(run) || run.sideways || !math::is_finite(x) || !math::is_finite(y) || !ink.bounded()) return RasterResult.FAILED;
    Object* analysis; defer release(&analysis);
    int status=glyph_raster_api.analyse(self.factory,run,null,self.mode,0,self.fit,self.texture ? 0 : 1,x,y,&analysis);
    if (!acquired(status,analysis)) return RasterResult.FAILED;
    Rect native={int::max,int::max,int::min,int::min};
    if (glyph_raster_api.bounds(analysis,self.texture,&native)<0 || native.right<native.left || native.bottom<native.top) return RasterResult.FAILED;
    long width=(long)native.right-(long)native.left;
    long height=(long)native.bottom-(long)native.top;
    if (!width || !height) return RasterResult.OK;
    if (width>text::GLYPH_RASTER_WIDTH || height>text::GLYPH_RASTER_HEIGHT || self.count==text::GLYPH_RASTER_LAYER_LIMIT) return RasterResult.FULL;
    ulong area=(ulong)width*(ulong)height*(self.texture ? 4UL : 1UL);
    if (area>(ulong)(text::GLYPH_RASTER_BYTES-self.data.info.mask_bytes)) return RasterResult.FULL;
    text::GlyphRasterBounds bounds={native.left,native.top,(uint)width,(uint)height};
    if (self.count)
    {
        text::GlyphRasterBounds prior=self.data.info.bounds;
        long left=math::min((long)prior.x,(long)native.left); long top=math::min((long)prior.y,(long)native.top);
        long right=math::max((long)prior.x+(long)prior.width,(long)native.right);
        long bottom=math::max((long)prior.y+(long)prior.height,(long)native.bottom);
        if (right-left>text::GLYPH_RASTER_WIDTH || bottom-top>text::GLYPH_RASTER_HEIGHT) return RasterResult.FULL;
        self.data.info.bounds={(int)left,(int)top,(uint)(right-left),(uint)(bottom-top)};
    }
    else { self.data.info.bounds=bounds; }
    self.data.layers[self.count]={bounds,self.data.info.mask_bytes,(uint)area,ink,foreground};
    self.data.info.mask_bytes+=(uint)area;
    self.analyses[self.count++]=analysis; analysis=null;
    self.data.info.layers=self.count; return RasterResult.OK;
}
fn RasterResult raster_interface(Object* source,Guid* guid,Object** output) @private
{
    int status=glyph_raster_api.query(source,guid,output);
    if (acquired(status,*output)) return RasterResult.OK;
    return status==IMAGE_NO_INTERFACE && !*output ? RasterResult.UNAVAILABLE : RasterResult.FAILED;
}
fn RasterResult GlyphRasterPlan.collect_colr(&self,Object* factory,GlyphRun* run,float x,float y,uint palette,bool emoji=false)
{
    Object* enumerator; defer release(&enumerator);
    int status=glyph_raster_api.translate(factory,{x,y},run,null,emoji ? 4 : 7,0,null,palette,&enumerator);
    bool opened=acquired(status,enumerator);
    if (status==COLOR_ABSENT)
    {
        if (enumerator) return RasterResult.FAILED;
        if (emoji) return RasterResult.UNSUPPORTED;
        self.data.info.kind=text::GlyphRasterKind.OUTLINE;
        return self.append(run,x,y,{1,1,1,1},true);
    }
    if (!opened) return RasterResult.FAILED;
    uint pieces=0; bool has_colr=false;
    while (true)
    {
        int next=-1;
        if (glyph_raster_api.next(enumerator,&next)<0 || (next!=0 && next!=1)) return RasterResult.FAILED;
        if (!next) break;
        if (++pieces>text::GLYPH_RASTER_LAYER_LIMIT) return RasterResult.FULL;
        NativeColorRun1* layer;
        if (glyph_raster_api.current(enumerator,&layer)<0 || !layer) return RasterResult.FAILED;
        // The pinned renderer only collects COLR; other image planes do not
        // become substitute outlines. Raw extraction retains its old behavior.
        bool colr=(layer.format&~(emoji ? 1u : 3u))==4;
        if (emoji && !colr) continue;
        if (!colr && layer.format!=1 && layer.format!=2) return RasterResult.UNSUPPORTED;
        if (layer.measuring!=0) return RasterResult.FAILED;
        bool foreground=!colr || layer.base.palette==65535;
        color::Linear ink={1,1,1,1};
        if (!foreground)
        {
            NativeColor encoded=layer.base.color;
            color::Linear checked={encoded.r,encoded.g,encoded.b,encoded.a};
            if (!checked.bounded()) return RasterResult.FAILED;
            ink={color::decode_channel(encoded.r),color::decode_channel(encoded.g),color::decode_channel(encoded.b),encoded.a};
        }
        RasterResult result=self.append(&layer.base.run,layer.base.x,layer.base.y,ink,foreground);
        if (result!=RasterResult.OK) return result;
        has_colr=has_colr || colr;
    }
    if (emoji && !has_colr) return RasterResult.UNSUPPORTED;
    if (!pieces) return RasterResult.FAILED;
    self.data.info.kind=has_colr ? text::GlyphRasterKind.COLR : text::GlyphRasterKind.OUTLINE;
    if (!has_colr && self.count>1) return RasterResult.FAILED;
    return RasterResult.OK;
}
fn RasterResult GlyphRasterPlan.read_pixels(&self)
{
    if (!self.data.info.mask_bytes) return RasterResult.OK;
    self.data.masks=mem::new_array(char,self.data.info.mask_bytes);
    foreach (i,layer : self.data.layers[:self.count])
    {
        Rect rect={layer.bounds.x,layer.bounds.y,(int)((long)layer.bounds.x+layer.bounds.width),(int)((long)layer.bounds.y+layer.bounds.height)};
        if (self.texture)
        {
            uint count=layer.length/4;
            char[] rgb=mem::new_array(char,(sz)count*3); defer mem::free(rgb);
            if (glyph_raster_api.alpha(self.analyses[i],1,&rect,rgb.ptr,count*3)<0) return RasterResult.FAILED;
            for (uint pixel=0;pixel<count;pixel++)
            {
                uint at=layer.offset+pixel*4;
                self.data.masks[at]=rgb[pixel*3]; self.data.masks[at+1]=rgb[pixel*3+1];
                self.data.masks[at+2]=rgb[pixel*3+2]; self.data.masks[at+3]=0;
            }
        }
        else if (glyph_raster_api.alpha(self.analyses[i],0,&rect,self.data.masks.ptr+layer.offset,layer.length)<0) return RasterResult.FAILED;
    }
    return RasterResult.OK;
}
fn RasterResult Layout.raster_glyph(&self,uint font,uint glyph,text::GlyphRasterOptions options,bool pixels,text::backend::GlyphRasterData* output)
{
    if (!self.shaped || !self.factory || !output || font>=self.shaped.counts.fonts ||
        glyph>=self.shaped.faces[font].info.glyph_count || !options.valid() || output.masks.len) return RasterResult.FAILED;
    if (!glyph_raster_api.query || !glyph_raster_api.recommend || !glyph_raster_api.analyse ||
        !glyph_raster_api.bounds || !glyph_raster_api.alpha) return RasterResult.UNAVAILABLE;
    Object* factory; Object* colors; defer { release(&colors); release(&factory); }
    RasterResult result=raster_interface(self.factory,&raster_factory3_guid,&factory);
    if (result!=RasterResult.OK) return result;
    GlyphRasterPlan* plan=mem::new(GlyphRasterPlan); defer { plan.close(); mem::free(plan); }
    plan.factory=factory;
    plan.texture=options.mode==text::GlyphRasterMode.SUBPIXEL ? 1 : 0;
    Object* face=self.shaped.faces[font].face;
    float em=(float)((double)options.font_size*(double)options.scale);
    plan.mode=uint::max; plan.fit=uint::max;
    int status=glyph_raster_api.recommend(face,em,96,96,null,0,0,0,null,&plan.mode,&plan.fit);
    if (status<0 || plan.mode<1 || plan.mode>7 || plan.fit<1 || plan.fit>2) return RasterResult.FAILED;
    if (plan.mode==6) plan.mode=5; // Outlines are not bitmap analyses.
    ushort index=(ushort)glyph; float advance=0; GlyphOffset offset;
    GlyphRun run={.face=face,.size=em,.count=1,.indices=&index,.advances=&advance,.offsets=&offset};
    float x=(float)options.phase.x/4;
    bool emoji=options.mode==text::GlyphRasterMode.EMOJI;
    if (options.mode==text::GlyphRasterMode.PREFER_COLR || emoji)
    {
        result=!glyph_raster_api.translate || !glyph_raster_api.next || !glyph_raster_api.current ?
            RasterResult.UNAVAILABLE : raster_interface(self.factory,&factory4_guid,&colors);
        if (result==RasterResult.OK) result=plan.collect_colr(colors,&run,x,0,options.palette,emoji);
    }
    else
    {
        plan.data.info.kind=plan.texture ? text::GlyphRasterKind.SUBPIXEL : text::GlyphRasterKind.OUTLINE;
        result=plan.append(&run,x,0,{1,1,1,1},true);
    }
    if (result==RasterResult.OK && pixels) result=plan.read_pixels();
    if (emoji && result!=RasterResult.OK && result!=RasterResult.FULL)
    {
        // Retire partial color analyses/masks/interfaces before the one original
        // glyph retry. Capacity failures and invalid public inputs never retry.
        plan.close(); release(&colors);
        plan.data.info.kind=text::GlyphRasterKind.OUTLINE;
        result=plan.append(&run,x,0,{1,1,1,1},true);
        if (result==RasterResult.OK && pixels) result=plan.read_pixels();
    }
    if (result!=RasterResult.OK) return result;
    if (!plan.count) { plan.data.info={}; }
    *output=plan.data; plan.data={}; return RasterResult.OK;
}

module text::backend;
import text, platform::windows::dwrite @public;
alias dw=module platform::windows::dwrite;
fn GlyphRasterResult Layout.shaped_glyph_raster(&self,uint font,uint glyph,text::GlyphRasterOptions options,bool pixels,GlyphRasterData* output)
{
    dw::Layout* state=self.state;
    return state ? state.raster_glyph(font,glyph,options,pixels,output) : GlyphRasterResult.FAILED;
}
