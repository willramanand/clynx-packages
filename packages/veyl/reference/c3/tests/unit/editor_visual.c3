module editor_visual_checks;
import text, text::editing, text::grapheme, ui, ui::elements, ui::text_input, input, gpui, platform, libc, std::io, std::math;
alias el = module ui::elements;
alias e = module text::editing;
fn void check(bool value, String message)
{ if (!value) { io::eprintfn("EDITOR VISUAL CHECK FAILED: %s", message); libc::exit(1); } }
macro bool @fault_is(#expression, fault expected)
{ if (catch error = #expression) return error == expected; return false; }
fn input::Event key(input::Key code, input::Modifiers modifiers = (input::Modifiers)0)
{ return {.kind = input::Kind.KEY_DOWN, .key = code, .modifiers = modifiers}; }
fn void atlas_checks()
{
    bool native = platform::capabilities().shaped_text;
    text::Font font = text::font(native ? "Segoe UI" : "GPUI-C3-WrapProbe")!!;
    text::Atlas* atlas = mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(atlas.visual_offset("AB",20,0,0,true,false,font)!! == 1 &&
        atlas.visual_offset("AB",20,2,2,false,false,font)!! == 1, "LTR movement uses adjacent primary caret");
    check(atlas.visual_offset("AB",20,0,2,false,false,font)!! == 0 &&
        atlas.visual_offset("AB",20,2,0,true,false,font)!! == 2, "Selection collapse follows physical endpoint regardless of direction");
    check(atlas.visual_offset("AB",20,0,0,false,false,font)!! == 0 &&
        atlas.visual_offset("AB",20,2,2,true,false,font)!! == 2, "Visual edges are no-ops");
    check(atlas.visual_offset("AB",20,0,1,true,true,font)!! == 2, "Extended visual movement advances caret without collapsing selection");
    check(atlas.visual_offset("",20,0,0,true,false,font)!! == 0, "Empty visual movement requires no native layout");
    check(@fault_is(atlas.visual_offset("AB",20,3,0,true,false,font),text::INVALID_TEXT), "Foreign selection offset rejects");
    check(@fault_is(atlas.visual_offset("a\u0301",20,0,1,true,false,font),text::INVALID_TEXT), "Visual movement rejects interior grapheme caret before native shaping");
    check(@fault_is(atlas.visual_offset("AB",20,0,0,true,false,text::font("GPUI-C3-Absent-Visual-Font")!!),text::TEXT_FAILED), "Unavailable native geometry is an explicit failure");
    check(!atlas.count && !atlas.string_count && !atlas.styled_count && !atlas.glyphs.count,
        "Temporary visual geometry does not populate mask caches");
    uint thread = atlas.thread; atlas.thread = 0;
    check(@fault_is(atlas.visual_offset("AB",20,0,0,true,false,font),text::WRONG_THREAD), "Visual geometry keeps runtime thread guard");
    atlas.thread = thread;
    if (!native)
    {
        io::printn("Editor visual synthetic Atlas checks passed: LTR geometry, collapse, grapheme admission and failures; no bidi qualification");
        return;
    }
    String rtl = "\u05d0\u05d1\u05d2";
    check(atlas.caret(rtl,20,0,font)!!.x > atlas.caret(rtl,20,2,font)!!.x, "Actual DirectWrite RTL primary carets reverse logical order");
    check(atlas.visual_offset(rtl,20,0,0,false,false,font)!! == 2 &&
        atlas.visual_offset(rtl,20,2,2,true,false,font)!! == 0, "Pure RTL Left/Right follows physical direction");
    check(atlas.visual_offset(rtl,20,0,6,false,false,font)!! == 6 &&
        atlas.visual_offset(rtl,20,6,0,true,false,font)!! == 0, "RTL selection collapses to physical endpoints");
    String mixed = "A \u05d0\u05d1\u05d2 Z";
    check(atlas.caret(mixed,20,6,font)!!.x < atlas.caret(mixed,20,4,font)!!.x &&
        atlas.visual_offset(mixed,20,6,6,true,false,font)!! == 4, "Actual mixed Latin/RTL movement reverses within RTL run");
    String[4] samples = {mixed,"a\u0301 \u05d0\u05d1\u05d2", "x \u0645\u0631\u062d\u0628\u0627 y", "\U0001f468\u200d\U0001f469\u200d\U0001f467 \u05d0\u05d1"};
    foreach (value : samples)
    {
        text::grapheme::Boundaries stops = text::grapheme::boundaries(value)!!;
        foreach (offset : stops.offsets[:stops.count])
        {
            uint left = atlas.visual_offset(value,20,offset,offset,false,false,font)!!;
            uint right = atlas.visual_offset(value,20,offset,offset,true,false,font)!!;
            float x = atlas.caret(value,20,offset,font)!!.x;
            check(stops.contains(left) && stops.contains(right), "Native visual destinations remain grapheme boundaries");
            check(atlas.caret(value,20,left,font)!!.x <= x && atlas.caret(value,20,right,font)!!.x >= x,
                "Native primary carets move monotonically in physical direction");
            if (left != offset) check(atlas.visual_offset(value,20,left,left,true,false,font)!! == offset, "Left then Right restores primary caret including equal-X order");
            if (right != offset) check(atlas.visual_offset(value,20,right,right,false,false,font)!! == offset, "Right then Left restores primary caret including equal-X order");
        }
    }
    io::printn("Editor visual DirectWrite checks passed: primary-caret Hebrew/Arabic/mixed traversal, grapheme safety and reversibility; bidi affinity remains separate");
}
struct Fixture { gpui::App app; el::Tree tree; e::Buffer buffer; ui::text_input::Controller controller; text::Font font; }
fn void? Fixture.frame(&self)
{
    self.tree.@frame({0,0,220,60},el::box((el::Key)1,60).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,40).width(el::px(200))
            .text_field((ui::Action)1,self.buffer.value()!,20,self.buffer.selection()!,ui::rgb(0xffffff)).font(self.font))!;
        frame.finish()!;
    }!;
}
fn void controller_checks()
{
    bool native = platform::capabilities().shaped_text;
    Fixture* f = mem::new(Fixture); defer mem::free(f);
    f.app.init()!!; f.tree.init(&f.app)!!;
    f.font = native ? (text::Font){} : text::font("GPUI-C3-MetricsProbe")!!;
    f.buffer = e::buffer(native ? "\u05d0\u05d1\u05d2" : "A")!!;
    (void)f.buffer.select(0,0)!!;
    f.frame()!!;
    el::ElementId field = f.tree.find({(el::Key)1,(el::Key)2})!!;
    f.tree.focus(field)!!; f.frame()!!;
    ui::Rect collapsed = f.tree.text_range_bounds(field,0,0)!!;
    ui::Rect caret = f.tree.text_caret(field)!!;
    check(collapsed.x==caret.x && collapsed.y==caret.y && collapsed.width==caret.width && collapsed.height==caret.height,
        "Collapsed range bounds use committed caret origin and clipping");
    ui::Rect range = f.tree.text_range_bounds(field,0,f.buffer.length)!!;
    check(range.valid() && range.width>0 && range.height>0 && range.x>=0 && range.x+range.width<=200,
        "Nonempty range bounds return clipped union of committed selection geometry");
    check(@fault_is(f.tree.text_range_bounds(field,0,f.buffer.length+1),text::INVALID_TEXT) &&
        @fault_is(f.tree.text_range_bounds(field,f.buffer.length,0),text::INVALID_TEXT), "Range geometry rejects out-of-bounds/reversed UTF8 ranges");
    if (native) check(@fault_is(f.tree.text_range_bounds(field,1,2),text::INVALID_TEXT), "Range geometry rejects an interior UTF8 encoding boundary");
    ulong revision = f.buffer.revision;
    input::Key direction = native ? input::Key.LEFT : input::Key.RIGHT;
    e::DispatchOutcome moved = f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(direction,input::SHIFT))!!;
    check(moved.handled && !moved.change.text_changed && moved.change.selection_changed &&
        f.buffer.selection()!!.anchor == 0 && f.buffer.selection()!!.caret == (native ? 2 : 1) && f.buffer.revision == revision && !f.controller.history.count,
        "Controller routes Shift visual movement with unchanged content/history; portable backend uses explicit logical fallback");
    (void)f.buffer.select(0,0)!!;
    (void)f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(input::Key.RIGHT,input::CONTROL))!!;
    check(f.buffer.selection()!!.caret == f.buffer.length, "Ctrl Right retains logical word policy in RTL field");
    (void)f.buffer.select(0,0)!!;
    e::DispatchOutcome edge = f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(native ? input::Key.RIGHT : input::Key.LEFT))!!;
    check(edge.handled && !edge.change.changed(), "Recognized visual edge is handled no-op");
    input::Event preferred = key(direction); preferred.key_text = input::key_text(input::KeyTextMode.PREFER_CHARACTER,"")!!; preferred.key_ticket = {1,1};
    check(!f.controller.dispatch_outcome(&f.tree,field,&f.buffer,preferred)!!.handled && f.buffer.selection()!!.caret == 0,
        "Character preference bypasses visual key handling");
    check(f.controller.dispatch_outcome(&f.tree,field,&f.buffer,{.kind=input::Kind.COMPOSITION_START})!!.handled,
        "Composition begins through existing controller contract");
    check(!f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(direction))!!.handled && f.buffer.selection()!!.caret == 0,
        "Composition retains ownership of navigation without committed movement");
    (void)f.controller.dispatch_outcome(&f.tree,field,&f.buffer,{.kind=input::Kind.COMPOSITION_END})!!;
    input::Event replay = key(direction); replay.key_text = input::key_text(input::KeyTextMode.REPLAY,"x")!!;
    check(f.controller.dispatch_outcome(&f.tree,field,&f.buffer,replay)!!.change.text_changed && f.buffer.value()!![0] == 'x',
        "Replayed printable input remains text insertion rather than visual movement");
    (void)f.controller.history.undo(&f.buffer)!!;
    f.frame()!!;
    // External publication can preserve text while advancing revision; visual
    // selection must not bypass the established History divergence guard.
    f.buffer.revision++;
    e::Selection before = f.buffer.selection()!!;
    check(@fault_is(f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(direction)),e::HISTORY_DIVERGED) &&
        f.buffer.selection()!!.anchor == before.anchor && f.buffer.selection()!!.caret == before.caret,
        "Visual navigation preserves history divergence validation and selection atomically");
    f.controller.history.clear(); f.controller.history.count = e::HISTORY_LIMIT + 1;
    check(@fault_is(f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(direction)),e::INVALID_HISTORY) &&
        f.buffer.selection()!!.caret == before.caret, "Forged history rejects visual movement before selection publication");
    f.controller.history.clear();
    f.tree.invalidate_layout()!!;
    check(@fault_is(f.tree.text_move(field,f.buffer.selection()!!,true),el::STALE_LAYOUT), "Committed-field query rejects stale geometry");
    check(@fault_is(f.tree.text_range_bounds(field,0,0),el::STALE_LAYOUT), "Range geometry rejects stale layout");
    check(!f.controller.dispatch_outcome(&f.tree,field,&f.buffer,key(direction))!!.handled,
        "Stale-layout editor has no active editing authority");
    f.frame()!!;
    el::ElementId root = f.tree.find({(el::Key)1})!!;
    check(@fault_is(f.tree.text_move(root,f.buffer.selection()!!,true),el::NOT_EDITABLE), "Visual navigation rejects noneditable identity");
    check(@fault_is(f.tree.text_range_bounds(root,0,0),el::NOT_EDITABLE), "Range geometry rejects noneditable identity");
    f.tree.close()!!;
    check(@fault_is(f.tree.text_move(field,f.buffer.selection()!!,true),el::TREE_CLOSED), "Expired Tree rejects navigation before geometry access");
    check(@fault_is(f.tree.text_range_bounds(field,0,0),el::TREE_CLOSED), "Expired Tree rejects range geometry");
    f.app.close()!!;
    io::printn("Editor visual Controller checks passed: shaped/fallback direction, Shift/Ctrl, no-op recognition, character/replay/IME gates and stale identity");
}
fn void run() { atlas_checks(); controller_checks(); }
