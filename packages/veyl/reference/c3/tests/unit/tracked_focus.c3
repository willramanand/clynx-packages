module tracked_focus_checks;
import gpui @public, ui, ui::elements @public, ui::dynamic @public, ownership, input, input::bindings, text, platform, std::io, libc;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("TRACKED FOCUS V178 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn el::Element target(uint key,gpui::FocusHandle handle={})
{
    el::Element value=el::box((el::Key)key,25).bg(ui::rgb(0x112233)).on_click((ui::Action)key);
    if (handle.app) value=value.track_focus(handle);
    return value;
}
fn el::ElementId id(el::Tree* tree,uint key)
{ el::Key[2] keys={(el::Key)1,(el::Key)key}; return tree.find(keys[..])!!; }
fn void? frame(el::Tree* tree,gpui::FocusHandle a={},gpui::FocusHandle b={},uint key=2,bool commit=true)
{
    tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
    {
        if (a.app) (void)build.add(build.root()!,target(key,a))!;
        if (b.app) (void)build.add(build.root()!,target(3,b))!;
        (void)build.add(build.root()!,target(4))!;
        if (commit) build.finish()!;
    }!;
}
fn bool ring(el::Tree* tree)
{
    ui::Color gold=ui::rgb(0xf3ca65);
    foreach (quad : tree.quads()!!) if (quad.r==gold.r && quad.g==gold.g && quad.b==gold.b) return true;
    return false;
}
fn void unbound_and_pins()
{
    gpui::App app; app.init()!!;
    gpui::FocusHandle owner=app.focus_handle()!!; gpui::WeakFocusHandle weak=owner.downgrade()!!;
    el::Tree tree; tree.init(&app)!!;
    owner.focus(&tree)!!;
    check(owner.is_focused(&tree)!! && !tree.focused()!!.slot && @fault_is(owner.element(&tree),el::FOCUS_NOT_TRACKED),"Owned logical focus can be requested before any element/frame binding exists");
    frame(&tree,owner)!!;
    check(owner.is_focused(&tree)!! && tree.focused()!!.equals(id(&tree,2)) && ring(&tree),"First tracked frame binds pending logical identity and paints its ring immediately");
    gpui::FocusHandle observed=tree.focused_handle_clone()!!; check(observed.id()!!.equals(owner.id()!!),"Focused handle query returns an explicitly cloned owner"); observed.release()!!;
    el::ElementFocusHandle prior=owner.element(&tree)!!;
    frame(&tree,owner,{},8,false)!!; check(prior.is_focused()!!,"Aborted remount preserves committed owner binding");
    frame(&tree,owner,{},8)!!;
    check(@fault_is(prior.is_focused(),el::STALE_ELEMENT) && owner.element(&tree)!!.id.equals(id(&tree,8)) && ring(&tree),"Remount under a different key preserves logical identity while retiring old element view and painting new binding immediately");
    frame(&tree)!!;
    check(owner.is_focused(&tree)!! && !tree.focused()!!.slot && @fault_is(owner.element(&tree),el::FOCUS_NOT_TRACKED),"Unmount preserves independently owned unbound logical focus");
    frame(&tree,owner)!!; owner.release()!!;
    gpui::FocusHandle pinned=weak.upgrade()!!; frame(&tree,pinned)!!; pinned.release()!!;
    check(tree.focused()!!.equals(id(&tree,2)),"Commit acquires/publishes the next binding pin before retiring the previous pin");
    frame(&tree)!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && !tree.focused()!!.slot && @fault_is(tree.focused_handle_clone(),el::NOT_FOCUSED),"Omission after caller release retires final binding pin and reconciles weak logical focus");
    tree.close()!!; app.close()!!;
}
fn void multi_tree_and_tabs()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; el::Tree other; other.init(&app)!!;
    gpui::FocusHandle a=app.focus_handle()!!; gpui::FocusHandle b=app.focus_handle()!!;
    frame(&tree,a,b)!!; frame(&other,a)!!;
    a.focus(&tree)!!; a.focus(&other)!!;
    check(a.is_focused(&tree)!! && a.is_focused(&other)!!,"One same-App owned identity can bind and focus independently in multiple Trees");
    (void)tree.key(input::Key.TAB,true)!!;
    check(tree.focused()!!.equals(id(&tree,4)),"Default false tab-stop skips owned targets while legacy traversal stays enabled");
    a.set_tab_stop(true)!!; b.set_tab_stop(true)!!; b.set_tab_index(-3)!!; frame(&tree,a,b)!!;
    tree.focus({})!!; (void)tree.key(input::Key.TAB,true)!!;
    check(b.is_focused(&tree)!!,"Signed negative tab index sorts before zero-index legacy/owned targets");
    (void)tree.key(input::Key.TAB,true)!!; check(a.is_focused(&tree)!!,"Equal zero tab indices retain committed source order");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.focused()!!.equals(id(&tree,4)),"Legacy zero-index target keeps its stable tie order");
    (void)tree.key(input::Key.TAB,true,false,input::SHIFT)!!; check(a.is_focused(&tree)!!,"Reverse Tab follows the same signed stable ordering");
    a.set_tab_stop(false)!!; frame(&tree,a,b)!!; a.focus(&tree)!!;
    check(a.is_focused(&tree)!!,"Programmatic focus remains independent of tab-stop eligibility");
    (void)tree.key(input::Key.TAB,true)!!; check(tree.focused()!!.equals(id(&tree,4)),"Non-stop focused target remains a positional anchor for the next tab stop");
    (void)tree.pointer({1,1,true,false,true,false})!!;
    check(a.is_focused(&tree)!!,"Pointer focus remains independent of tab-stop eligibility");
    check(a.contains(a,&tree)!! && a.contains_focused(&tree)!! && a.within_focused(&tree)!! && !a.contains(b,&tree)!!,"Owned facade containment resolves current committed bindings");
    other.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
    { (void)build.add(build.root()!!,target(2,a))!!; build.finish()!!; }!!;
    (void)other.key(input::Key.TAB,true)!!; (void)other.key(input::Key.TAB,true,false,input::SHIFT)!!;
    check(a.is_focused(&other)!!,"With no reachable tab stop, forward/reverse Tab preserves programmatic non-stop logical focus");
    gpui::WeakFocusHandle weak=a.downgrade()!!; a.release()!!; tree.close()!!;
    gpui::FocusHandle survivor=weak.upgrade()!!; check(survivor.is_focused(&other)!!,"Closing one Tree retires only its binding pins"); survivor.release()!!;
    other.close()!!; check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final multi-Tree binding retirement expires weak identity"); b.release()!!; app.close()!!;
}
fn void admission_and_descriptions()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    gpui::FocusHandle a=app.focus_handle()!!; gpui::FocusHandle b=app.focus_handle()!!;
    frame(&tree,a)!!; a.focus(&tree)!!; el::ElementId original=tree.focused()!!;
    check(@fault_is(frame(&tree,a,a),el::FOCUS_ALREADY_TRACKED) && tree.focused()!!.equals(original),"Duplicate same-Tree tracking rejects without publishing candidate binding/focus");
    gpui::App foreign; foreign.init()!!; gpui::FocusHandle wrong=foreign.focus_handle()!!;
    check(@fault_is(frame(&tree,wrong),gpui::WRONG_APP) && @fault_is(wrong.focus(&tree),gpui::WRONG_APP) && tree.focused()!!.equals(original),"Foreign App admission and focus reject atomically"); wrong.release()!!; foreign.close()!!;
    gpui::FocusHandle[253] leases; foreach (&lease : leases) *lease=a.clone()!!;
    check(@fault_is(frame(&tree,a),ownership::CAPACITY) && tree.focused()!!.equals(original),"Stage-clone lease exhaustion preserves old binding pin and committed focus"); foreach (&lease : leases) lease.release()!!;
    dynamic::Registry descriptions; descriptions.init(&app)!!;
    dynamic::AnyElement description=descriptions.element(target(2,b))!!; gpui::WeakFocusHandle weak=b.downgrade()!!; b.release()!!;
    tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
    {
        (void)build.add(build.root()!!,target(2))!!;
        check(@fault_is(description.attach(build,build.root()!!),el::DUPLICATE_KEY) && description.info()!!.has_value,"Failed erased attach preserves prepared descriptor and its independent focus pin");
    }!!;
    tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
    { (void)description.attach(build,build.root()!!)!!; build.finish()!!; }!!;
    check(!description.registry,"Successful attach consumes the prepared description after caller focus owner release");
    gpui::FocusHandle retained=weak.upgrade()!!; retained.focus(&tree)!!; retained.release()!!;
    frame(&tree)!!; check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Erased admission transfers lifetime to committed Tree binding without a leaked descriptor pin");
    descriptions.close()!!; a.release()!!; tree.close()!!; app.close()!!;
}
fn void? scope_frame(el::Tree* tree,gpui::FocusHandle a,gpui::FocusHandle b,bool omit=false)
{
    tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0).focus_scope();el::Frame build)
    {
        el::Node inner=build.add(build.root()!,el::box((el::Key)5,50).column(0,0).focus_scope())!;
        if (!omit) (void)build.add(inner,target(2,a))!;
        (void)build.add(build.root()!,target(3,b))!;
        build.finish()!;
    }!;
}
fn void traps_and_retirement()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    gpui::FocusHandle a=app.focus_handle()!!; gpui::FocusHandle b=app.focus_handle()!!; gpui::FocusHandle pending=app.focus_handle()!!;
    scope_frame(&tree,a,b)!!; pending.focus(&tree)!!;
    el::Key[2] keys={(el::Key)1,(el::Key)5};
    el::FocusTrap outer=tree.push_focus_trap(tree.find(keys[:1])!!)!!;
    check(a.is_focused(&tree)!! && @fault_is(pending.focus(&tree),el::FOCUS_TRAPPED),"Trap push enters eligible bound target; unbound logical requests cannot escape it");
    el::FocusTrap inner=tree.push_focus_trap(tree.find(keys[..])!!)!!;
    scope_frame(&tree,a,b,true)!!;
    check(!tree.focused()!!.slot && !a.is_focused(&tree)!! && @fault_is(a.focus(&tree),el::FOCUS_TRAPPED),"Omitting a still-owned target cannot leave logical focus unbound inside an active empty trap");
    tree.pop_focus_trap(inner)!!;
    check(b.is_focused(&tree)!!,"Nested pop repairs a now-unbound saved owner to the enclosing trap's eligible target");
    tree.pop_focus_trap(outer)!!;
    check(pending.is_focused(&tree)!! && !tree.focused()!!.slot,"Final pop restores independently owned pending unbound logical focus");
    input::bindings::Keymap map; input::bindings::Stroke[2] strokes={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind_sequence(strokes[..],(ui::Action)99)!!;
    el::ChordResult* batch=mem::new(el::ChordResult); defer mem::free(batch);
    tree.key_chords(&map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},0,batch)!!;
    check(batch.pending,"Unbound logical focus can own a real pending root-context chord");
    gpui::WeakFocusHandle weak=pending.downgrade()!!; pending.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && tree.chord_wait(1)!!==uint::max && @fault_is(tree.focused_handle_clone(),el::NOT_FOCUSED),"Final unbound retirement reconciles before dispatch/query and cancels buffered authority even with ElementId already zero");
    a.release()!!; b.release()!!; tree.close()!!; app.close()!!;
}
fn void bounds_and_phase()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; gpui::FocusHandle owner=app.focus_handle()!!;
    for (uint mode=0;mode<2;mode++)
    {
        tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
        {
            el::Element value=target(2,owner);
            if (mode) { value=value.absolute().left(el::px(300)).width(el::px(50)); }
            else { value=value.enabled(false); }
            (void)build.add(build.root()!!,value)!!; build.finish()!!;
        }!!;
        owner.focus(&tree)!!;
        check(owner.is_focused(&tree)!! && !tree.focused()!!.slot && owner.element(&tree)!!.id.equals(id(&tree,2)) && !ring(&tree),"Disabled or fully clipped binding retains logical owner focus but cannot manufacture eligible element focus or paint");
    }
    frame(&tree,owner)!!; check(ring(&tree) && owner.is_focused(&tree)!!,"Eligible remount paints logical focus immediately after disabled/clipped frames");
    tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
    {
        check(@fault_is(owner.focus(&tree),el::FRAME_BUSY) && @fault_is(owner.is_focused(&tree),el::FRAME_BUSY) && @fault_is(tree.focused_handle_clone(),el::FRAME_BUSY),"Owning facade UI operations reject active staging phase");
    }!!;
    tree.invalidate_layout()!!;
    check(@fault_is(owner.focus(&tree),el::STALE_LAYOUT) && @fault_is(owner.contains_focused(&tree),el::STALE_LAYOUT),"Owned UI queries preserve stale-layout guards"); frame(&tree,owner)!!;
    uint thread=app.thread; app.thread++;
    check(@fault_is(owner.is_focused(&tree),gpui::WRONG_THREAD),"Owned UI facade validates optimized main-thread ownership before binding resolution"); app.thread=thread;
    owner.release()!!; tree.close()!!; app.close()!!;
}
fn void first_frame_edit_paint()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; gpui::FocusHandle owner=app.focus_handle()!!;
    text::Font font=text::font(platform::capabilities().shaped_text ? "Segoe UI" : "GPUI-C3-MetricsProbe")!!;
    owner.focus(&tree)!!;
    for (uint key=2;key<4;key++)
    {
        tree.@frame({0,0,150,100},el::box((el::Key)1,0).column(0,0);el::Frame build)
        {
            (void)build.add(build.root()!!,el::box((el::Key)key,30).text_field((ui::Action)2,"A",20,{0,1},ui::rgb(0xffffff)).font(font).track_focus(owner))!!;
            build.finish()!!;
        }!!;
        ui::Color selected=ui::rgb(0x355a88); ui::Color white=ui::rgb(0xffffff); bool selection=false; bool caret=false;
        foreach (quad : tree.quads()!!)
        {
            if (quad.r==selected.r && quad.g==selected.g && quad.b==selected.b) selection=true;
            if (quad.width==1 && quad.r==white.r && quad.g==white.g && quad.b==white.b) caret=true;
        }
        check(owner.is_focused(&tree)!! && selection && caret,"First mount/remount paints editable selection and caret from the candidate owned binding without a second frame");
    }
    owner.release()!!; tree.close()!!; app.close()!!;
}
fn void saved_identity_replacement()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    gpui::FocusHandle a=app.focus_handle()!!; gpui::FocusHandle b=app.focus_handle()!!; gpui::FocusHandle replacement=app.focus_handle()!!;
    el::FocusTrap token; el::ElementId saved;
    for (uint step=0;step<2;step++)
    {
        tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0);el::Frame build)
        {
            (void)build.add(build.root()!!,target(2,step ? replacement : a))!!;
            el::Node scope=build.add(build.root()!!,el::box((el::Key)5,50).column(0,0).focus_scope())!!;
            (void)build.add(scope,target(3,b))!!; build.finish()!!;
        }!!;
        if (!step)
        {
            a.focus(&tree)!!; saved=tree.focused()!!;
            el::Key[2] keys={(el::Key)1,(el::Key)5}; token=tree.push_focus_trap(tree.find(keys[..])!!)!!;
        }
    }
    check(id(&tree,2).equals(saved),"Replacement fixture preserves the keyed ElementId while changing owned focus identity");
    gpui::WeakFocusHandle weak=a.downgrade()!!; a.release()!!; check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Original saved owner retires independently of replacement binding");
    tree.pop_focus_trap(token)!!;
    check(!tree.focused()!!.slot && !replacement.is_focused(&tree)!!,"Trap restoration never adopts a replacement owned identity through a reused saved ElementId");
    b.release()!!; replacement.release()!!; tree.close()!!; app.close()!!;
}
fn void logical_identity_containment()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    gpui::FocusHandle a=app.focus_handle()!!; gpui::FocusHandle b=app.focus_handle()!!;
    gpui::FocusHandle same=a.clone()!!;
    check(a.contains(a,&tree)!! && a.contains(same,&tree)!! && !a.contains(b,&tree)!!,
        "V239 checked owned identity contains itself and a clone before any binding");
    check(!a.contains_focused(&tree)!! && !a.within_focused(&tree)!!,
        "V239 reflexivity does not invent logical focus for an unfocused owner");
    a.focus(&tree)!!;
    gpui::FocusHandle[253] leases; foreach (&lease : leases) *lease=a.clone()!!;
    check(@fault_is(a.clone(),ownership::CAPACITY) && a.contains(same,&tree)!! &&
        a.contains_focused(&tree)!! && a.within_focused(&tree)!! &&
        !b.contains_focused(&tree)!! && !b.within_focused(&tree)!!,
        "V239 unbound logical containment is nonacquiring even with every lease occupied");
    foreach (&lease : leases) lease.release()!!;
    frame(&tree,a,b)!!; frame(&tree)!!;
    check(a.contains(same,&tree)!! && a.contains_focused(&tree)!! && a.within_focused(&tree)!! && !a.contains(b,&tree)!!,
        "V239 unmount preserves self containment and logical focused identity without bound slots");
    frame(&tree,a,b,8)!!;
    check(a.contains(same,&tree)!! && a.contains_focused(&tree)!! && a.within_focused(&tree)!!,
        "V239 remount preserves the same checked logical identity");
    tree.@frame({0,0,150,150},el::box((el::Key)1,0).column(0,0).track_focus(a);el::Frame build)
    { (void)build.add(build.root()!!,target(2,b))!!; build.finish()!!; }!!;
    b.focus(&tree)!!;
    check(a.contains(b,&tree)!! && !b.contains(a,&tree)!! && a.contains_focused(&tree)!! && b.within_focused(&tree)!!,
        "V239 different identities still use committed parent ancestry");
    gpui::App foreign; foreign.init()!!; gpui::FocusHandle wrong=foreign.focus_handle()!!;
    check(@fault_is(a.contains(wrong,&tree),gpui::WRONG_APP) && @fault_is(wrong.contains(wrong,&tree),gpui::WRONG_APP),
        "V239 identity shortcut follows both owner and Tree App checks");
    wrong.release()!!; foreign.close()!!;
    uint thread=app.thread; app.thread++;
    check(@fault_is(a.contains(a,&tree),gpui::WRONG_THREAD) &&
        @fault_is(a.contains_focused(&tree),gpui::WRONG_THREAD) && @fault_is(a.within_focused(&tree),gpui::WRONG_THREAD),
        "V239 reflexive shortcuts preserve main-thread guards"); app.thread=thread;
    gpui::FocusHandle expired=same; same.release()!!;
    check(@fault_is(expired.contains(expired,&tree),ownership::STALE_HANDLE) &&
        @fault_is(a.contains(expired,&tree),ownership::STALE_HANDLE) &&
        @fault_is(expired.contains_focused(&tree),ownership::STALE_HANDLE) && @fault_is(expired.within_focused(&tree),ownership::STALE_HANDLE),
        "V239 expired lease identity never gains reflexive authority while another owner survives");
    a.release()!!; b.release()!!; tree.close()!!; app.close()!!;
}
fn void run()
{
    unbound_and_pins(); multi_tree_and_tabs(); admission_and_descriptions(); traps_and_retirement(); bounds_and_phase(); first_frame_edit_paint(); saved_identity_replacement(); logical_identity_containment();
    io::printn("Tracked focus V178 passed: unbound/remount logical focus, transactional multi-Tree pins, signed tab stops, pointer/containment and erased descriptor lifetime/capacity rollback");
}
