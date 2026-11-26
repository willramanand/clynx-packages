module paragraph_navigation_checks;
import text, text::grapheme, platform, libc, std::io, std::math;
alias Af = text::CaretAffinity;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("PARAGRAPH NAVIGATION CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch error=#expression) return error==expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.01f;
fn void run()
{
    bool native=platform::capabilities().shaped_text;
    text::Font font=text::font(native ? "Segoe UI" : "GPUI-C3-WrapProbe")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::ParagraphNavigation* nav=mem::new(text::ParagraphNavigation); defer mem::free(nav);
    text::LineOptions options=text::line_options(30)!!;
    float width=atlas.shape("AB",20,font,options)!!.width;
    atlas.paragraph_navigation_into("AB\nABAB",20,width,nav,font,options)!!;
    text::ParagraphPlan expected=atlas.measure_paragraph("AB\nABAB",20,width,font,options)!!.plan;
    check(nav.plan.count==expected.count && nav.plan.count==3 && nav.plan.height==expected.height,
        "Snapshot uses actual paragraph hard/soft row counts and typography height");
    foreach (i,row : expected.rows[:expected.count])
        check(nav.plan.rows[i].start==row.start && nav.plan.rows[i].first==row.first && nav.plan.rows[i].last==row.last &&
            near(nav.plan.rows[i].y,row.y) && near(nav.plan.rows[i].offset,row.offset),"Snapshot rows agree with paragraph measurement");
    check(nav.row_index({5,Af.UPSTREAM})!!==1 && nav.row_index({5,Af.DOWNSTREAM})!!==2,
        "Soft boundary preserves both explicit affinity rows for one UTF8 byte offset");
    check(near(nav.caret({5,Af.UPSTREAM})!!.x,width) && near(nav.caret({5,Af.DOWNSTREAM})!!.x,0),
        "Shared offset has shaped row-end and next-row-start geometry");
    check(nav.row_edge({6,Af.UPSTREAM},false)!!.offset==5 && nav.row_edge({4,Af.UPSTREAM},true)!!.offset==5,
        "Visual Home/End use current wrapped row rather than physical LF line");
    text::ParagraphPosition side=nav.horizontal({5,Af.UPSTREAM},true)!!;
    check(side.offset==5 && side.affinity==Af.DOWNSTREAM && nav.row_index(side)!!==2,
        "Horizontal traversal can change soft-wrap affinity without changing UTF8 offset");
    side=nav.horizontal(side,false)!!;
    check(side.offset==5 && nav.row_index(side)!!==1,"Reverse traversal restores preceding soft-wrap side");
    check(nav.hit_text(-100,nav.plan.rows[2].y+1)!!.offset==5 &&
        nav.hit_text(10000,nav.plan.rows[2].y+1)!!.offset==7,"Hit testing clamps to shaped edges of selected visual row");
    text::Regions regions=nav.selection_regions(0,7)!!;
    bool[3] painted;
    foreach (region : regions.storage[:regions.count])
        for (uint i=0;i<3;i++) if (near(region.y,nav.plan.rows[i].y)) painted[i]=true;
    check(painted[0] && painted[1] && painted[2],"Copied native selection regions project onto every hard/soft row");
    check(!atlas.count && !atlas.paragraph_count && !atlas.string_count,"Navigation/measurement publish no pixels or atlas text caches");

    atlas.paragraph_navigation_into("ABAB\nAB\nABAB",20,200,nav,font,options,false)!!;
    text::ParagraphPosition origin={4,Af.UPSTREAM};
    text::ParagraphMove short_row=nav.vertical(origin,true)!!;
    check(short_row.position.offset==7 && near(short_row.preferred_x,nav.caret(origin)!!.x),
        "Down to shorter row clamps caret while preserving original shaped preferred X");
    text::ParagraphMove long_row=nav.vertical(short_row.position,true,short_row.preferred_x,true)!!;
    check(long_row.position.offset==12 && near(nav.caret(long_row.position)!!.x,nav.caret(origin)!!.x),
        "Repeated Down restores preferred X after traversing a shorter row");
    text::ParagraphMove restored=nav.vertical(long_row.position,false,long_row.preferred_x,true)!!;
    restored=nav.vertical(restored.position,false,restored.preferred_x,true)!!;
    check(restored.position.offset==origin.offset,"Up restores original shaped column across shorter line");
    check(nav.vertical({0,Af.UPSTREAM},false)!!.position.offset==0 &&
        nav.vertical({12,Af.UPSTREAM},true)!!.position.offset==12,"Vertical document edges are stable no-ops");
    text::ParagraphPosition bad_position={0,Af.UPSTREAM}; *((uint*)&bad_position.affinity)=9;
    check(@fault_is(nav.caret({13,Af.UPSTREAM}),text::INVALID_TEXT) &&
        @fault_is(nav.caret(bad_position),text::INVALID_TEXT),"Copied geometry rejects foreign offsets and affinities");
    check(@fault_is(nav.selection_regions(4,1),text::INVALID_TEXT),"Copied selection rejects reversed range");
    check(@fault_is(atlas.paragraph_navigation_into("AB",20,-1,nav,font,options),text::INVALID_TEXT),"Invalid width rejects before native work");
    uint saved_count=nav.count;
    nav.count=text::PARAGRAPH_CARET_LIMIT+1;
    check(@fault_is(nav.caret({0,Af.UPSTREAM}),text::INVALID_TEXT),"Copied count corruption rejects before indexing in optimized builds");
    nav.count=saved_count;
    char[64] excessive_lines; foreach (&byte : excessive_lines) *byte='\n';
    check(@fault_is(atlas.paragraph_navigation_into((String)excessive_lines[..],20,100,nav,font,options),text::TEXT_FULL) &&
        nav.count==saved_count && nav.length==12,"Row-cap failure preserves previously published copied geometry");
    uint thread=atlas.thread; atlas.thread=0;
    check(@fault_is(atlas.paragraph_navigation_into("AB",20,100,nav,font,options),text::WRONG_THREAD),"Snapshot creation retains optimized runtime thread guard");
    atlas.thread=thread;
    atlas.paragraph_navigation_into("\nAB\n\n",20,100,nav,font,options)!!;
    check(nav.plan.count==4 && nav.caret({0,Af.UPSTREAM})!!.height==30 &&
        nav.vertical({0,Af.UPSTREAM},true)!!.position.offset==1 && nav.vertical({3,Af.UPSTREAM},true)!!.position.offset==4 &&
        nav.vertical({4,Af.UPSTREAM},true)!!.position.offset==5,"Leading, consecutive and trailing empty LF lines preserve navigable geometry");
    atlas.reset()!!;
    check(nav.plan.count==4 && nav.caret({5,Af.UPSTREAM})!!.y==90,"Copied navigation survives atlas reset without native resources");

    if (!native)
    { io::printn("Paragraph navigation synthetic checks passed: wrapped affinity, native-probe projection, preferred X, empty lines and admission; no native bidi evidence"); return; }
    String sample="Wi\ni\nWi";
    atlas.paragraph_navigation_into(sample,20,180,nav,font,options,false)!!;
    float first=atlas.caret("Wi",20,1,font,options)!!.x;
    float narrow=atlas.caret("i",20,1,font,options)!!.x;
    check(first>narrow*2,"Actual DirectWrite proportional W advance differs from scalar-column assumptions");
    short_row=nav.vertical({1,Af.UPSTREAM},true)!!;
    long_row=nav.vertical(short_row.position,true,short_row.preferred_x,true)!!;
    check(short_row.position.offset==4 && long_row.position.offset==6 && near(short_row.preferred_x,first),
        "Actual proportional shaping preserves pixel X through narrow line rather than scalar column");
    String[4] samples={"A \u05d0\u05d1\u05d2 Z\n\u05d0\u05d1", "a\u0301 fi\n\U0001f468\u200d\U0001f469\u200d\U0001f467 x", "x \u0645\u0631\u062d\u0628\u0627 y\nWi", "\U0001f642\nA"};
    foreach (value : samples)
    {
        atlas.paragraph_navigation_into(value,20,65,nav,font,options)!!;
        text::grapheme::Boundaries stops=text::grapheme::boundaries(value)!!;
        foreach (entry : nav.carets[:nav.count])
        {
            text::ParagraphMove up=nav.vertical(entry.position,false)!!;
            text::ParagraphMove down=nav.vertical(entry.position,true)!!;
            check(stops.contains(up.position.offset) && stops.contains(down.position.offset) &&
                stops.contains(nav.row_edge(entry.position,false)!!.offset) && stops.contains(nav.row_edge(entry.position,true)!!.offset),
                "Native bidi, ligature, combining and supplementary navigation stays on whole graphemes");
            text::ParagraphPosition hit=nav.hit_text(entry.bounds.x,entry.bounds.y+entry.bounds.height/2)!!;
            check(nav.row_index(hit)!!==entry.row && near(nav.caret(hit)!!.x,entry.bounds.x),"Native caret hit round trip preserves exact visual row and pixel X");
        }
        (void)nav.selection_regions(0,(uint)value.len)!!;
    }
    atlas.paragraph_navigation_into("\u05d0\u05d1\u05d2\nAB",20,180,nav,font,options,false)!!;
    check(nav.row_edge({2,Af.UPSTREAM},false)!!.offset==6 && nav.row_edge({2,Af.UPSTREAM},true)!!.offset==0,
        "Actual Hebrew visual Home/End follows shaped left/right edges rather than logical bytes");
    io::printn("Paragraph navigation DirectWrite checks passed: proportional preferred X, hard/soft affinity, native selection fragments, bidi/combining/emoji grapheme destinations");
}
