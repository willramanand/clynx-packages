// Authored source split/cursor fixtures. Native and pixel oracles are separate.
module stored_line_probe_checks;
import text @public, text::backend @public, ui @public, fractional_text_checks, ownership, std::io;
alias checks=module fractional_text_checks;
alias backend=module text::backend;
fn text::StyledTextLine fixture(text::WindowTextSystem* service)
{
    text::TextRun[2] styles={{.length=3,.font=text::font("GPUI-C3-ShapedProbe")!!,.color={1,0,0,1},.underline=text::decoration()!!},
        {.length=1,.font=text::font("GPUI-C3-ShapedProbe")!!,.color={0,0,1,1},.background={0,1,0,1},.has_background=true}};
    text::StyledTextLine line=service.shape_line("ABAB",20,styles[..])!!;
    text::TextLine raw=line.layout()!!; defer raw.dispose();
    (void)raw.shaped_counts()!!;
    text::TextLineData* data=text::line_resource(raw)!!; data.layout.metrics.trailing_width=40;
    backend::RichProbe* probe=data.layout.state; probe.shape_counts={1,2,4};
    probe.shape_runs[0]={0,0,2,20,false,false}; probe.shape_runs[1]={0,2,2,20,false,false};
    foreach (i,&glyph : probe.shape_glyphs[:4]) *glyph={{(uint)i+1},{(float)i*10,0},(uint)i,false};
    return line;
}
fn void text_is(text::StyledTextLine line,String expected)
{ char[32] bytes; checks::check((String)bytes[:line.copy_text(bytes[..])!!]==expected,"Fragment owns the exact physical text slice"); }
fn void split_and_lifetime() @noinline
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::StyledTextLine source=fixture(&service); text::WeakStyledTextLine weak=source.downgrade()!!;
    text::TextLine raw=source.layout()!!; uint opens=backend::retained_open_calls;
    uint configures=backend::retained_configure_calls; uint clusters=backend::retained_cluster_calls;
    backend::face_fail_layout=true; backend::face_fail_configure=true; backend::face_fail_clusters=true;
    text::StyledTextLineSplit pair=source.split_at(2)!!;
    text_is(pair.prefix,"AB"); text_is(pair.suffix,"AB");
    text::TextLine left=pair.prefix.layout()!!; text::TextLine right=pair.suffix.layout()!!;
    text::ShapedGlyph[4] glyphs;
    checks::check(left.measurements()!!.width==20 && right.measurements()!!.width==20 && right.copy_shaped_glyphs(0,glyphs[..])!!==2 && glyphs[0].id.value==3 && glyphs[0].index==0 && glyphs[0].position.x==0 && glyphs[1].id.value==4 && glyphs[1].index==1 && glyphs[1].position.x==10,"Split preserves source glyphs and rebases suffix indices/positions without reshaping");
    text::DecorationRun[4] decorations;
    checks::check(pair.prefix.copy_decorations(0,decorations[..])!!==1 && decorations[0].length==2 && decorations[0].color.r==1,"Crossing style run is shortened on prefix");
    checks::check(pair.suffix.copy_decorations(0,decorations[..])!!==2 && decorations[0].length==1 && decorations[0].color.r==1 && decorations[1].length==1 && decorations[1].color.b==1,"Crossing style run is partitioned on suffix before following style");
    text::TextLine adjusted=right.with_len(0)!!;
    checks::check(adjusted.length()!!==0 && adjusted.shaped_counts()!!.glyphs==2 && adjusted.measurements()!!.width==20,"Length override retains selected fragment instead of flattening back to original glyphs");
    text::TextLineSplit nested=right.split_at(1)!!;
    checks::check(nested.suffix.copy_shaped_glyphs(0,glyphs[..])!!==1 && glyphs[0].id.value==4 && glyphs[0].index==0 && glyphs[0].position.x==0 && nested.suffix.measurements()!!.width==10,"Nested split keeps selected glyph and independently reuses native root"); nested.dispose();
    checks::check(checks::@fault_is(left.caret(0),text::STORED_LINE_GEOMETRY_UNAVAILABLE) && checks::@fault_is(left.snapshot(),text::STORED_LINE_GEOMETRY_UNAVAILABLE) && checks::@fault_is(left.wrap(),text::STORED_LINE_GEOMETRY_UNAVAILABLE),"Native paragraph-only APIs reject fragment rather than reinterpret substring against original layout");
    source.release()!!; raw.release()!!; service.close()!!; system.clear()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && right.font_id_for_index(0)!!.found && adjusted.shaped_counts()!!.glyphs==2 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Fragments independently retain physical fonts after original/service release and font reset");
    checks::check(backend::retained_open_calls==opens && backend::retained_configure_calls==configures && backend::retained_cluster_calls==clusters,"Split, nested split and fragment length views never reopen/configure/reshape");
    backend::face_fail_layout=false; backend::face_fail_configure=false; backend::face_fail_clusters=false;
    adjusted.release()!!; left.release()!!; right.release()!!; pair.dispose(); system.close()!!;
}
fn void ordered_and_zero_runs() @noinline
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::StyledTextLine source=fixture(&service); text::StyledTextLineData* data=text::styled_text_line_resource(source)!!;
    text::DecorationRun span=data.decorations.entries[0]; data.decorations.count=5;
    foreach (i,&entry : data.decorations.entries[:5]) { *entry=span; entry.length=i==1 || i==3 ? 2 : 0; }
    text::StyledTextLineSplit pair=source.split_at(2)!!;
    checks::check(pair.prefix.decoration_count()!!==3 && pair.suffix.decoration_count()!!==2,"Direct split assigns zero decoration at boundary to prefix like source"); pair.dispose();
    text::StyledLineCursor cursor=source.cursor()!!; text::WeakStyledLineCursor weak=cursor.downgrade()!!;
    text::StyledTextLine piece=cursor.take_until(0)!!;
    checks::check(piece.length()!!==0 && piece.decoration_count()!!==1 && cursor.x_offset()!!==0,"Cursor emits initial zero decoration at repeated zero-byte boundary"); piece.release()!!;
    piece=cursor.take_until(2)!!; text_is(piece,"AB");
    checks::check(piece.measurements()!!.width==20 && piece.decoration_count()!!==2 && cursor.x_offset()!!==20,"Ordered cursor advances glyph and zero-decoration boundaries"); piece.release()!!;
    piece=cursor.take_until(2)!!;
    checks::check(piece.length()!!==0 && piece.decoration_count()!!==0 && piece.measurements()!!.width==0,"Repeated cursor boundary never replays zero decorations or glyphs"); piece.release()!!;
    checks::check(checks::@fault_is(cursor.take_until(1),text::INVALID_TEXT) && checks::@fault_is(cursor.take_until(5),text::INVALID_TEXT) && cursor.x_offset()!!==20,"Backward/out-of-bounds failures preserve cursor position");
    text::StyledLineCursor shared=cursor.clone()!!; text::StyledLineCursor aliased=cursor;
    cursor.release()!!; source.release()!!; service.close()!!; system.clear()!!;
    checks::check(checks::@fault_is(aliased.x_offset(),ownership::STALE_HANDLE),"Copied cursor aliases one checked lease while explicit clone owns shared progress");
    piece=shared.take_until(4)!!; text_is(piece,"AB");
    checks::check(piece.decoration_count()!!==2 && piece.measurements()!!.width==20 && shared.x_offset()!!==40 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Owned cursor survives original/service release and advances to original width");
    shared.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final cursor owner expires weak references while returned pieces remain owned");
    piece.release()!!; system.close()!!;
}
fn void visual_order_and_signed_width() @noinline
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::StyledTextLine source=fixture(&service); text::TextLine raw=source.layout()!!;
    backend::RichProbe* probe=text::line_resource(raw)!!.layout.state; probe.shape_counts.runs=4;
    uint[4] order={2,0,3,1}; foreach (i,first : order) probe.shape_runs[i]={0,first,1,20,true,false};
    text::StyledLineCursor cursor=source.cursor()!!;
    checks::check(!text::styled_line_cursor_resource(cursor)!!.ordered,"Visual source order selects sequential split fallback");
    text::StyledTextLine piece=cursor.take_until(1)!!; text::TextLine layout=piece.layout()!!;
    text::ShapedGlyph[4] glyphs;
    checks::check(layout.copy_shaped_glyphs(0,glyphs[..])!!==1 && glyphs[0].id.value==1 && piece.measurements()!!.width==20 && cursor.x_offset()!!==20,"First unordered piece follows source run partition and original boundary offset"); layout.release()!!; piece.release()!!;
    piece=cursor.take_until(3)!!; layout=piece.layout()!!;
    checks::check(layout.copy_shaped_glyphs(0,glyphs[..])!!==2 && glyphs[0].id.value==3 && glyphs[0].index==1 && glyphs[0].position.x==0 && glyphs[1].id.value==2 && glyphs[1].index==0 && glyphs[1].position.x==-10 && piece.measurements()!!.width==10 && cursor.x_offset()!!==30,"Fallback splits the remainder, preserving visual run order and negative glyph origin"); layout.release()!!; piece.release()!!;
    piece=cursor.take_until(4)!!; checks::check(piece.measurements()!!.width==10 && cursor.x_offset()!!==40,"Unordered cursor reports original final advance"); piece.release()!!; cursor.release()!!;
    probe.shape_counts.runs=2; probe.shape_runs[0]={0,0,2,20,false,false}; probe.shape_runs[1]={0,2,2,20,false,false};
    probe.shape_glyphs[1].position.x=20; probe.shape_glyphs[2].position.x=10;
    cursor=source.cursor()!!; piece=cursor.take_until(1)!!; piece.release()!!;
    piece=cursor.take_until(2)!!;
    checks::check(piece.measurements()!!.width==-10 && cursor.x_offset()!!==10,"Ordered overlapping glyph origins preserve signed source fragment advance");
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    ui::StyledGlyphInstance[4] instances; ui::StyledGlyphOp[12] operations;
    checks::check(scene.prepare_styled_line_glyphs(piece,instances[..],operations[..],10,10,30)!!.instances==1,"Source glyph paint supports signed fragment width without inventing native paragraph geometry");
    piece.release()!!; cursor.release()!!; raw.release()!!; source.release()!!; service.close()!!; system.close()!!;
}
fn void boundary_and_capacity() @noinline
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::StyledTextLine source=fixture(&service); text::TextLine raw=source.layout()!!;
    text::StyledTextLine adjusted=source.with_len(1)!!;
    checks::check(checks::@fault_is(adjusted.cursor(),text::ADJUSTED_LINE_CURSOR),"Cursor rejects logical length distinct from physical text before ownership publication"); adjusted.release()!!;
    adjusted=source.with_len(4)!!; text::StyledLineCursor cursor=adjusted.cursor()!!; cursor.release()!!; adjusted.release()!!;
    text::TextLine long_line=raw.with_len(8)!!; text::TextLineSplit pair=long_line.split_at(1)!!;
    checks::check(pair.prefix.length()!!==1 && pair.suffix.length()!!==7,"Direct split preserves adjusted logical suffix length independently of physical text"); pair.dispose(); long_line.release()!!;
    text::TextLine[text::LINE_OBJECT_CAPACITY-2] full; foreach (i,&entry : full) *entry=raw.with_len((uint)i)!!;
    checks::check(checks::@fault_is(raw.split_at(2),ownership::CAPACITY),"Second raw fragment failure retires staged first fragment");
    full[0].release()!!; pair=raw.split_at(2)!!; pair.dispose(); foreach (&entry : full) entry.dispose();
    text::StyledTextLine[text::LINE_OBJECT_CAPACITY-2] styled;
    text::TextRun[1] style={{.length=4,.font=text::font("GPUI-C3-ShapedProbe")!!,.color={1,1,1,1}}};
    foreach (&entry : styled) *entry=service.shape_line("ABAB",20,style[..])!!;
    checks::check(checks::@fault_is(source.split_at(2),ownership::CAPACITY),"Second styled publication failure rolls back first styled and both raw fragments");
    styled[0].release()!!; text::StyledTextLineSplit styled_pair=source.split_at(2)!!; styled_pair.dispose(); foreach (&entry : styled) entry.dispose();
    cursor=source.cursor()!!;
    text::StyledTextLine[text::LINE_OBJECT_CAPACITY-1] busy; foreach (&entry : busy) *entry=service.shape_line("ABAB",20,style[..])!!;
    checks::check(checks::@fault_is(cursor.take_until(2),ownership::CAPACITY) && cursor.x_offset()!!==0,"Late styled output publication failure preserves cursor authority and next boundary");
    busy[0].release()!!; text::StyledTextLine piece=cursor.take_until(2)!!; text_is(piece,"AB"); checks::check(cursor.x_offset()!!==20,"Capacity retry emits original prefix, not skipped text"); piece.release()!!; foreach (&entry : busy) entry.dispose(); cursor.release()!!;
    text::StyledLineCursor[64] cursors; foreach (&entry : cursors) *entry=source.cursor()!!;
    checks::check(checks::@fault_is(source.cursor(),ownership::CAPACITY),"Cursor object capacity rejects without leaking staged source clone"); foreach (&entry : cursors) entry.release()!!;
    cursor=source.cursor()!!; text::StyledLineCursor[255] leases; foreach (&entry : leases) *entry=cursor.clone()!!;
    checks::check(checks::@fault_is(cursor.clone(),ownership::CAPACITY) && checks::@fault_is(source.cursor(),ownership::CAPACITY),"Cursor lease capacity rolls back constructor ownership"); foreach (&entry : leases) entry.release()!!; cursor.release()!!;
    raw.release()!!; source.release()!!; service.close()!!; system.close()!!;
}
fn void unicode_boundaries() @noinline
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[1] style={{.length=8,.font=text::font("GPUI-C3-ShapedProbe")!!,.color={1,1,1,1}}};
    text::StyledTextLine line=service.shape_line("Aé😀B",20,style[..])!!;
    text::StyledLineCursor cursor=line.cursor()!!;
    checks::check(checks::@fault_is(line.split_at(2),text::INVALID_TEXT) && checks::@fault_is(cursor.take_until(4),text::INVALID_TEXT) && cursor.x_offset()!!==0,"UTF8 continuation boundaries reject before split/cursor changes");
    text::StyledTextLine piece=cursor.take_until(3)!!; text_is(piece,"Aé"); piece.release()!!;
    piece=cursor.take_until(7)!!; text_is(piece,"😀"); piece.release()!!;
    cursor.release()!!; line.release()!!; service.close()!!; system.close()!!;
}
fn void run()
{
    split_and_lifetime(); ordered_and_zero_runs(); visual_order_and_signed_width(); boundary_and_capacity(); unicode_boundaries();
    io::printn("Stored line V268/V269 synthetic checks passed: glyph-preserving split, ordered/visual cursors, signed geometry, zero decorations, UTF8 and atomic ownership/capacity");
}
