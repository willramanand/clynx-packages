module text_wrap_plan_checks;
import text @public, text::linebreak::raw @public, std::io, libc;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("WRAP PLAN V144 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn text::ShapedLine ascii(String value,float advance=10)
{
    text::ShapedCluster[text::MAX_TEXT] clusters;
    foreach (i,byte : value) clusters[i]={(uint)i,(uint)i+1,(float)i*advance,advance,false};
    return text::shaped_line(value,clusters[:value.len],(float)value.len*advance,20)!!;
}
fn void segmentation()
{
    text::LineBreaks empty=text::line_breaks("")!!;
    check(empty.count==1 && !empty.offsets[0],"Empty input has one zero boundary");
    text::LineBreaks words=text::line_breaks("AB AB")!!;
    check(words.count==3 && words.offsets[0]==0 && words.offsets[1]==3 && words.offsets[2]==5,"Pinned ICU word opportunities retain spaces with preceding segment");
    text::LineBreaks cjk=text::line_breaks("\u4e00\u4e8c\u4e09")!!;
    check(cjk.count==4 && cjk.offsets[1]==3 && cjk.offsets[2]==6 && cjk.offsets[3]==9,"CJK opportunities report UTF8 bytes");
    check(text::line_breaks("A\u00a0B")!!.count==2 && text::line_breaks("A\u2060B")!!.count==2,"NBSP and word joiner prohibit interior opportunity");
    check(text::line_breaks("A\u0301B")!!.count==2 && text::line_breaks("\U0001f469\u200d\U0001f4bb")!!.count==2,"Combining and emoji ZWJ do not add internal opportunities");
    check(text::line_breaks("A\nB")!!.offsets[1]==2,"Segmentation supports hard breaks independently of single-line snapshots");
    uint[4] offsets={91,92,93,94}; uint count=99;
    check(raw::abi()==1 && raw::breaks("AB AB".ptr,5,&offsets[0],2,&count)==2 && count==99 && offsets[0]==91 && offsets[3]==94,"Private capacity failure writes neither offsets nor count");
    check(raw::breaks("\xff".ptr,1,&offsets[0],4,&count)==1 && count==99 && offsets[0]==91,"Private invalid UTF8 is failure atomic");
    check(raw::breaks(null,1,&offsets[0],4,&count)==1 && raw::breaks(null,2049,&offsets[0],4,&count)==1 && raw::breaks(null,0,null,0,&count)==2 && count==99,"Private pointer and bounded-size admission precedes writes");
    check(@fault_is(text::line_breaks("\xc0\xaf"),text::INVALID_TEXT),"Public invalid UTF8 rejects");
    char[2049] too_long; foreach (&byte : too_long) *byte='A';
    check(@fault_is(text::line_breaks((String)too_long[..]),text::INVALID_TEXT),"Public byte bound rejects before kernel");
    check(text::line_breaks((String)too_long[:2048])!!.offsets[1]==2048,"Inclusive 2048-byte limit preserves final boundary");
}
fn void plans()
{
    text::ShapedLine line=ascii("AB AB"); text::WrapPlan plan=line.wrap_plan(35)!!;
    check(plan.count==2 && plan.rows[0].last==3 && plan.rows[0].width==30 && plan.rows[1].first==3 && plan.rows[1].origin==30 && plan.rows[1].width==20,"Greedy word wrap chooses last segment boundary");
    plan=line.wrap_plan(50)!!; check(plan.count==1 && plan.rows[0].last==5 && !plan.clamped,"Exact width does not wrap");
    line=ascii("AAAAA"); plan=line.wrap_plan(21)!!;
    check(plan.count==3 && plan.rows[0].last==2 && plan.rows[1].last==4 && plan.rows[2].width==10,"Unbreakable words use emergency shaped-cluster boundaries");
    plan=line.wrap_plan(0)!!; check(plan.count==5 && plan.rows[0].last==1,"Zero width still preserves first complete cluster");
    plan=line.wrap_plan(21,2)!!;
    check(plan.count==2 && plan.clamped && plan.rows[1].width==30 && plan.rows[1].last==5,"Clamp stops adding boundaries and retains final untruncated row");
    plan=line.wrap_plan(21,1)!!; check(plan.count==1 && plan.clamped && plan.rows[0].width==50,"One-line clamp preserves source layout");
    text::ShapedCluster[2] combined={{0,6,0,20,false},{6,9,20,10,false}};
    line=text::shaped_line("\u4e00\u4e8c\u4e09",combined[..],30,20)!!;
    plan=line.wrap_plan(12)!!;
    check(plan.count==2 && plan.rows[0].last==1 && plan.rows[0].width==20,"ICU opportunity inside combined shaped cluster is filtered");
    text::ShapedCluster[3] rtl={{0,2,20,10,true},{2,4,10,10,true},{4,6,0,10,true}};
    line=text::shaped_line("\u05d0\u05d1\u05d2",rtl[..],30,20)!!;
    check(line.visual[0]==2 && line.visual[1]==1 && line.visual[2]==0,"Logical coverage and deterministic visual ordering remain distinct");
    plan=line.wrap_plan(15)!!;
    check(plan.count==3 && plan.rows[0].last==1 && line.clusters[line.visual[plan.rows[1].first]].start==2,"RTL synthetic visual wrapping keeps byte provenance");
    line=ascii(""); check(line.wrap_plan(0)!!.count==1 && line.wrap_plan(0)!!.rows[0].last==0,"Empty layout returns one empty row");
    char[65] many; foreach (&byte : many) *byte='A';
    line=ascii((String)many[..]);
    check(@fault_is(line.wrap_plan(0),text::TEXT_FULL),"65 rows reject honestly instead of silently clamping");
    plan=line.wrap_plan(0,64)!!; check(plan.count==64 && plan.clamped && plan.rows[63].last==65,"Explicit clamp at capacity remains supported");
    line=ascii((String)many[:64]); check(line.wrap_plan(0)!!.count==64,"Inclusive row capacity succeeds");
    check(@fault_is(line.wrap_plan(-1),text::INVALID_TEXT) && @fault_is(line.wrap_plan(bitcast(0x7fc00000U,float)),text::INVALID_TEXT) && @fault_is(line.wrap_plan(20,65),text::INVALID_TEXT),"Invalid width/line limit reject");
    text::ShapedCluster[1] bad={{0,1,0,10,false}};
    check(@fault_is(text::shaped_line("\u00e9",bad[..],10,20),text::INVALID_TEXT),"Clusters cannot split UTF8 or leave input uncovered");
    bad[0]={0,2,0,10,false}; line=text::shaped_line("AB",bad[..],10,20)!!;
    line.count=2049; check(@fault_is(line.wrap_plan(10),text::INVALID_TEXT),"Tampered count rejects before slicing");
    line=ascii("AB"); line.clusters[1].start=0;
    check(@fault_is(line.wrap_plan(10),text::INVALID_TEXT),"Tampered copied source coverage rejects before planning");
    line=ascii("AB"); line.visual[0]=2049;
    check(@fault_is(line.wrap_plan(10),text::INVALID_TEXT),"Tampered visual order cannot produce rows with different caller provenance");
    line=ascii("AB"); line.clusters[0].width=bitcast(0x7fc00000U,float);
    check(@fault_is(line.wrap_plan(10),text::INVALID_TEXT),"Nonfinite copied geometry rejects before planning");
}
fn void run()
{
    segmentation(); plans();
    io::printn("Text wrap V144 values passed: actual pinned ICU UTF8 breaks, cluster-preserving greedy/RTL synthetic plans, explicit clamp/capacity and failure-atomic private ABI");
}
