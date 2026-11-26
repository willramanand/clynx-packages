module native_wrap_plan_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
import font_fixture, std::io, std::math, libc, ownership;
alias dw=module platform::windows::dwrite;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE WRAP PLAN V144 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    failures();
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    atlas.pixels[17]=123;
    text::ShapedLine ligature=atlas.shape("ABAB",20,font)!!;
    io::printfn("Actual ligature clusters: %d, width %.3f, first UTF8 end %d",ligature.count,ligature.width,ligature.clusters[0].end);
    check(ligature.count==2 && ligature.width==36 && ligature.clusters[0].start==0 && ligature.clusters[0].end==2 && ligature.clusters[0].width==18 && ligature.clusters[1].x==18,"Actual GSUB AB ligature reports complete two-byte clusters and advances");
    text::WrapPlan plan=ligature.wrap_plan(10)!!;
    check(plan.count==2 && plan.rows[0].width==18 && plan.rows[0].last==1,"Narrow plan preserves complete actual ligature");
    text::FontFeature[1] off={text::feature("liga",0)!!};
    text::Font plain=font.with_features(text::font_features(off[..])!!)!!;
    text::ShapedLine separate=atlas.shape("ABAB",20,plain)!!;
    check(separate.count==4 && separate.width==48 && separate.clusters[0].end==1 && separate.clusters[1].x==12 && separate.wrap_plan(13)!!.count==4,"Explicit liga off changes copied geometry and emergency wrap boundaries");
    text::ShapedLine tracked=atlas.shape("AB",20,plain,text::line_options(40,3)!!)!!;
    check(tracked.count==2 && tracked.height==40 && tracked.width==30 && tracked.clusters[0].width==15 && tracked.clusters[1].x==15,"Native cluster geometry includes requested tracking and line box");
    text::ShapedLine supplementary=atlas.shape("A\U0001f600B",20,plain)!!;
    check(supplementary.count==3 && supplementary.clusters[1].start==1 && supplementary.clusters[1].end==5 && supplementary.clusters[2].start==5,"Native UTF16 surrogate cluster maps to exact copied UTF8 coverage");
    text::FontRun[2] runs={{2,font},{2,plain}};
    text::ShapedLine mixed=atlas.shape_runs("ABAB",20,runs[..])!!;
    check(mixed.count==3 && mixed.width==42 && mixed.clusters[0].end==2 && mixed.clusters[1].start==2 && mixed.clusters[1].width==12,"Font ranges and features share whole-line copied clusters");
    text::TextRun[2] rich={{.length=1,.font=font,.color={1,0,0,1}},{.length=1,.font=font,.color={0,1,0,1}}};
    text::ShapedLine styled=atlas.shape_styled("AB",20,rich[..])!!;
    check(styled.count==2 && math::abs(styled.width-24)<0.01 && styled.clusters[0].end==1,"Paint boundary prevents cross-color ligature just like rich raster layout");
    text::ShapedLine empty=atlas.shape("",20,plain)!!;
    check(!empty.count && !empty.length && empty.height==20 && empty.wrap_plan(10)!!.count==1,"Actual empty native layout copies no clusters");
    check(!atlas.count && !atlas.styled_count && atlas.x==1 && atlas.y==1 && atlas.pixels[17]==123,"Geometry snapshots publish no atlas pixels or cache metadata");
    uint thread=atlas.thread; atlas.thread=0;
    check(@fault_is(atlas.shape("AB",20,font),text::WRONG_THREAD),"Snapshot thread guard remains a runtime check");
    atlas.thread=thread;
    check(@fault_is(atlas.shape("AB",20,text::font("GPUI-C3-Missing-Wrap-Font")!!),text::TEXT_FAILED) && atlas.pixels[17]==123,"Native acquisition failure preserves atlas storage");
    file.release()!!;
    plan=ligature.wrap_plan(19)!!;
    check(plan.count==2 && ligature.clusters[0].width==18 && (String)ligature.storage[:4]=="ABAB","Copied snapshots remain usable after source-font owner release");
    check(@fault_is(atlas.shape("AB",20,font),ownership::STALE_HANDLE),"Stale source selectors reject fresh native shape admission");
    fonts.close()!!; check(dw::live_objects==baseline,"Every actual snapshot closes native layout and range/feature pins");
    io::printn("Actual DirectWrite V144 clusters passed: original GSUB ligatures, UTF16 conversion, feature/rich ranges, tracking/height, copied lifetime and native reference balance");
}
uint failure_mode;
fn int fake_clusters(dw::Object* object,dw::NativeCluster* output,uint capacity,uint* count)
{
    check(capacity==2048,"Private query uses bounded cluster scratch");
    output[0]={12,1,0}; output[1]={12,1,0}; *count=2;
    if (failure_mode==1) return -2147467259;
    if (failure_mode==2) *count=2049;
    if (failure_mode==3) output[0].length=0;
    if (failure_mode==4) output[1].length=2;
    return 0;
}
fn int fake_position(dw::Object* object,uint position,int trailing,float* x,float* y,dw::HitMetrics* hit)
{
    if (failure_mode==5 || (failure_mode==6 && position==1)) return -2147467259;
    *x=(float)position*12; *y=0; *hit={.position=position,.length=1,.x=*x,.width=12,.height=20}; return 0;
}
fn void failures()
{
    void*[100] table;
    table[slots::IDWRITETEXTLAYOUT_GETCLUSTERMETRICS]=(void*)&fake_clusters;
    table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION]=(void*)&fake_position;
    dw::Object object={&table[0]}; dw::Layout state={.layout=&object};
    text::backend::Layout layout={.state=&state};
    text::ShapedCluster[2048] output;
    for (failure_mode=0;failure_mode<=6;failure_mode++)
    {
        output[0]={9,10,11,12,false}; uint count=777;
        bool ok=layout.clusters("AB",output[..],&count);
        if (!failure_mode) { check(ok && count==2 && output[1].start==1 && output[1].end==2 && output[1].x==12,"Private staged success maps two UTF16 clusters"); }
        else { check(!ok && count==777 && output[0].start==9 && output[0].x==11,"Failed count/UTF16/position query publishes neither cluster output nor count"); }
    }
}
