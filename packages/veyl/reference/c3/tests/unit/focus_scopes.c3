// Original bounded focus ownership/transaction regression checks; no OS window.
module focus_scope_checks;
import ui, ui::elements @public, ui::component, gpui, input, input::bindings, platform, std::io, libc;
alias el=module ui::elements;
excuse { EXPECTED_ABORT }
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FOCUS SCOPE CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
struct Options { bool omit_scope,omit_inner,disable_first,empty_inner,reverse,remove_marker,disable_scope,disable_last,disable_outside; float height; }
fn el::Element target(uint key,uint action=0)
{
    el::Element value=el::box((el::Key)key,20).bg(ui::rgb(0x112233));
    if (action) return value.on_click((ui::Action)action);
    return value.focusable();
}
fn void? build(el::Tree* tree,Options options={},bool commit=true)
{
    float height=options.height ? options.height : 300;
    tree.@frame({0,0,200,height},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node root=frame.root()!;
        (void)frame.add(root,target(2,1).enabled(!options.disable_outside))!;
        if (!options.omit_scope)
        {
            el::Node scope=frame.add(root,el::box((el::Key)3,160).column(0,0).focus_scope(!options.remove_marker).enabled(!options.disable_scope))!;
            if (options.reverse) (void)frame.add(scope,target(9,4).enabled(!options.disable_last))!;
            (void)frame.add(scope,target(4).enabled(!options.disable_first))!;
            if (!options.omit_inner)
            {
                el::Node inner=frame.add(scope,el::box((el::Key)5,80).column(0,0).focus_scope())!;
                if (!options.empty_inner)
                {
                    (void)frame.add(inner,target(6,2))!;
                    (void)frame.add(inner,target(7,3))!;
                }
            }
            (void)frame.add(scope,el::box((el::Key)8,20).column(0,0).focus_scope())!;
            if (!options.reverse) (void)frame.add(scope,target(9,4).enabled(!options.disable_last))!;
        }
        (void)frame.add(root,target(10,5))!;
        if (commit) frame.finish()!;
    }!;
}
fn el::ElementId find(el::Tree* tree,uint key)
{
    el::Key[4] path={(el::Key)1,(el::Key)3,(el::Key)5,(el::Key)key};
    if (key==1) return tree.find(path[:1])!!;
    if (key==2 || key==3 || key==10) { path[1]=(el::Key)key; return tree.find(path[:2])!!; }
    if (key==4 || key==5 || key==8 || key==9) { path[2]=(el::Key)key; return tree.find(path[:3])!!; }
    return tree.find(path[..])!!;
}
fn void tab(el::Tree* tree,bool reverse=false)
{ (void)tree.key(input::Key.TAB,true,false,reverse ? input::SHIFT : (input::Modifiers)0)!!; }
fn bool focused(el::Tree* tree,uint key) => tree.focused()!!.equals(find(tree,key));

fn void handles_and_actionless()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; build(&tree)!!;
    el::ElementFocusHandle root=tree.focus_handle(find(&tree,1))!!;
    el::ElementFocusHandle scope=tree.focus_handle(find(&tree,3))!!;
    el::ElementFocusHandle first=tree.focus_handle(find(&tree,4))!!;
    el::ElementFocusHandle other=tree.focus_handle(find(&tree,10))!!;
    check(root.contains(scope)!! && scope.contains(first)!! && scope.contains(scope)!! && !scope.contains(other)!! && !first.contains(scope)!!,"Checked containment includes self and respects actual committed ancestry");
    check(!scope.contains_focused()!! && !first.within_focused()!!,"Unfocused containment queries return false");
    first.focus()!!;
    check(first.is_focused()!! && scope.contains_focused()!! && first.within_focused()!! && !scope.within_focused()!!,"Actionless eligible element can focus independently of activation actions");
    check(!tree.key(input::Key.ENTER,true)!! && !tree.key(input::Key.ENTER,false)!! && !tree.key(input::Key.SPACE,true)!! && !tree.key(input::Key.SPACE,false)!!,"Actionless focus never arms a synthetic Enter/Space action");
    check(@fault_is(scope.focus(),el::NOT_FOCUSABLE),"A scope marker alone does not make its container a focus target");
    tree.focus({})!!; (void)tree.pointer({10,21,true,false,true,false})!!;
    check(first.is_focused()!! && !tree.pointer({10,21,false,true,false,false})!!,"Pointer can focus an actionless element without creating a hit action");
    build(&tree)!!;
    bool ring=false;
    foreach (quad : tree.quads()!!)
    {
        ui::Color gold=ui::rgb(0xf3ca65);
        if (quad.r==gold.r && quad.g==gold.g && quad.b==gold.b) ring=true;
    }
    check(ring,"Actionless focus paints through the ordinary committed focus ring");
    build(&tree,{.reverse=true})!!; check(first.is_focused()!!,"Keyed reorder preserves non-owning focus views");
    tree.close()!!; check(@fault_is(first.is_focused(),el::TREE_CLOSED),"Closed tree expires a non-owning view"); app.close()!!;
}
fn void pointer_order()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    for (uint order=0;order<2;order++)
    {
        tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            el::Element actionless=target(4).width(el::px(50)).absolute().left(el::px(0)).top(el::px(0));
            el::Element button=target(5,2).focusable(false).width(el::px(50)).absolute().left(el::px(0)).top(el::px(0));
            (void)frame.add(frame.root()!!,order ? button : actionless)!!;
            (void)frame.add(frame.root()!!,order ? actionless : button)!!;
            frame.finish()!!;
        }!!;
        el::Key[2] path={(el::Key)1,(el::Key)4}; el::ElementId id=tree.find(path[..])!!;
        tree.focus(id)!!;
        (void)tree.pointer({1,1,true,false,true,false})!!;
        if (!order)
        {
            check(!tree.focused()!!.slot && tree.pointer({1,1,false,true,false,false})!!==(ui::Action)2,"Topmost nonfocusable action clears focus rather than focusing an underlying actionless control");
        }
        else
        {
            check(tree.focused()!!.equals(id) && tree.hit(1,1)!!.id.equals(id) && !tree.pointer({1,1,false,true,false,false})!!,"Topmost actionless target focuses and blocks activation of an underlying button");
        }
    }
    tree.close()!!; app.close()!!;
}

fn void nesting_and_restoration()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; build(&tree)!!;
    tree.focus(find(&tree,2))!!;
    (void)tree.key(input::Key.ENTER,true)!!;
    el::FocusTrap outer=tree.push_focus_trap(find(&tree,3))!!;
    check(focused(&tree,4) && !tree.key(input::Key.ENTER,false)!!,"Entering a trap selects its first eligible target and cancels held activation");
    tab(&tree); check(focused(&tree,6),"Outer Tab enters nested subtree in committed order");
    tab(&tree,true); check(focused(&tree,4),"Outer reverse Tab traverses committed subtree order");
    tab(&tree,true); check(focused(&tree,9),"Outer reverse Tab wraps without escaping the scope");
    el::FocusTrap inner=tree.push_focus_trap(find(&tree,5))!!;
    check(focused(&tree,6),"Nested descendant trap remembers outer focus and enters its own first target");
    tab(&tree); check(focused(&tree,7),"Nested forward traversal reaches its second target");
    tab(&tree); check(focused(&tree,6),"Nested forward traversal wraps locally");
    tab(&tree,true); check(focused(&tree,7),"Nested reverse traversal wraps locally");
    check(@fault_is(tree.focus(find(&tree,2)),el::FOCUS_TRAPPED) && @fault_is(tree.focus({}),el::FOCUS_TRAPPED) && focused(&tree,7),"Outside and explicit-clear programmatic focus reject atomically while trapped");
    check(@fault_is(tree.push_focus_trap(find(&tree,5)),el::NOT_FOCUS_DESCENDANT) && @fault_is(tree.push_focus_trap(find(&tree,8)),el::NOT_FOCUS_DESCENDANT) && @fault_is(tree.push_focus_trap(find(&tree,2)),el::NOT_FOCUS_SCOPE),"Same/sibling nesting and non-scope roots reject without changing the active trap");
    check(@fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP) && focused(&tree,7),"Out-of-order trap pop preserves focus and stack");
    (void)tree.pointer({10,1,true,false,true,false})!!;
    check(focused(&tree,7) && tree.pointer({10,1,false,true,false,false})!!==(ui::Action)1,"Outside pointer actions remain separate while trapped logical focus is preserved");
    tree.pop_focus_trap(inner)!!; check(focused(&tree,9),"Popping nested trap restores its eligible saved outer focus");
    el::FocusTrap empty=tree.push_focus_trap(find(&tree,8))!!;
    check(!tree.focused()!!.slot,"Empty trap holds zero focus"); tab(&tree); tab(&tree,true);
    check(!tree.focused()!!.slot && @fault_is(tree.focus(find(&tree,4)),el::FOCUS_TRAPPED),"Empty trap consumes forward/reverse Tab without escaping");
    tree.pop_focus_trap(empty)!!; check(focused(&tree,9),"Empty trap pop restores prior outer target");
    tree.pop_focus_trap(outer)!!; check(focused(&tree,2),"Final trap pop restores the original outside target");
    outer=tree.push_focus_trap(find(&tree,3))!!; tree.pop_focus_trap(outer)!!;
    el::FocusTrap newer=tree.push_focus_trap(find(&tree,3))!!;
    check(newer.generation>outer.generation && @fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP),"A popped token cannot pop a newly entered trap at the same depth"); tree.pop_focus_trap(newer)!!;
    tree.close()!!; app.close()!!;
}

fn void commit_and_abort()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; build(&tree)!!;
    tree.focus(find(&tree,2))!!; el::FocusTrap outer=tree.push_focus_trap(find(&tree,3))!!;
    tree.focus(find(&tree,9))!!; el::FocusTrap inner=tree.push_focus_trap(find(&tree,5))!!;
    el::ElementFocusHandle expired=tree.focus_handle(find(&tree,6))!!;
    build(&tree,{.omit_inner=true},false)!!;
    check(expired.is_focused()!! && @fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP),"Aborted omission leaves committed focus, views and nested trap stack intact");
    build(&tree,{.empty_inner=true})!!;
    check(!tree.focused()!!.slot && @fault_is(expired.is_focused(),el::STALE_ELEMENT),"Committed focused-child removal repairs an empty retained trap and expires old element view");
    tab(&tree); check(!tree.focused()!!.slot,"Retained empty inner scope keeps Tab trapped after commit");
    build(&tree,{.omit_inner=true})!!;
    check(focused(&tree,9) && @fault_is(tree.pop_focus_trap(inner),el::STALE_FOCUS_TRAP),"Committed inner-scope removal prunes only inner trap and restores eligible saved outer focus");
    build(&tree,{.remove_marker=true})!!;
    check(focused(&tree,2) && @fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP),"Removing outer scope marker prunes its trap and restores original outside focus");
    build(&tree)!!; outer=tree.push_focus_trap(find(&tree,3))!!;
    build(&tree,{.disable_first=true})!!; check(focused(&tree,6),"Disabling active target repairs focus to first remaining eligible trapped descendant");
    build(&tree,{.reverse=true,.disable_first=true})!!; check(focused(&tree,6),"Reorder keeps still-eligible focus inside the active trap");
    build(&tree,{.height=20})!!;
    check(focused(&tree,2) && @fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP),"Fully clipped trap scope prunes and restores eligible outside focus at commit");
    build(&tree)!!; outer=tree.push_focus_trap(find(&tree,3))!!;
    build(&tree,{.disable_scope=true})!!;
    check(focused(&tree,2) && @fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP),"Disabled scope prunes its trap independently of non-cascading child enabled state");
    build(&tree)!!; outer=tree.push_focus_trap(find(&tree,3))!!;
    tree.focus(find(&tree,9))!!; inner=tree.push_focus_trap(find(&tree,5))!!;
    build(&tree,{.reverse=true,.disable_first=true})!!;
    tree.pop_focus_trap(inner)!!; check(focused(&tree,9),"Nested pop uses current committed saved-target eligibility after a reorder"); tree.pop_focus_trap(outer)!!;
    build(&tree)!!; outer=tree.push_focus_trap(find(&tree,3))!!;
    tree.focus(find(&tree,9))!!; inner=tree.push_focus_trap(find(&tree,5))!!;
    build(&tree,{.disable_last=true,.disable_outside=true})!!;
    tree.pop_focus_trap(inner)!!; check(focused(&tree,4),"Nested pop repairs a now-disabled saved target to the enclosing trap's first eligible target");
    tree.pop_focus_trap(outer)!!; check(!tree.focused()!!.slot,"Final pop with an ineligible saved outside target repairs to zero focus");
    tree.close()!!; app.close()!!;
}
struct PaneA { uint marker; }
struct PaneB { uint marker; }
fn void? pane_a(PaneA* value,el::ComposeContext context) { (void)context.add(target(4))!; }
fn void? pane_b(PaneB* value,el::ComposeContext context) { (void)context.add(target(4))!; }
fn void? namespaced_frame(el::Tree* tree,bool alternate)
{
    tree.@frame({0,0,200,200},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Element description=el::box((el::Key)3,100).column(0,0).focus_scope();
        if (alternate) { PaneB value; (void)ui::component::adopt{PaneB}(frame,frame.root()!,description,&value,&pane_b)!; }
        else { PaneA value; (void)ui::component::adopt{PaneA}(frame,frame.root()!,description,&value,&pane_a)!; }
        frame.finish()!;
    }!;
}
fn void pending_chord(el::Tree* tree,ulong now)
{
    input::bindings::Keymap map;
    input::bindings::Stroke[2] keys={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};
    (void)map.bind_sequence(keys[..],(ui::Action)100)!!;
    el::ChordResult* result=mem::new(el::ChordResult); defer mem::free(result);
    tree.key_chords(&map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},now,result)!!;
    check(result.pending && tree.chord_wait(now)!!!=uint::max,"Actual two-stroke prefix is pending before focus boundary");
}
fn void namespaces_and_boundaries()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    namespaced_frame(&tree,false)!!;
    el::ElementFocusHandle scope=tree.focus_handle(find(&tree,3))!!;
    el::ElementFocusHandle child=tree.focus_handle(find(&tree,4))!!;
    check(scope.contains(child)!!,"Real component namespace participates in committed focus ancestry");
    child.focus()!!; el::FocusTrap old=tree.push_focus_trap(scope.id)!!;
    namespaced_frame(&tree,true)!!;
    check(@fault_is(scope.contains_focused(),el::STALE_ELEMENT) && @fault_is(child.focus(),el::STALE_ELEMENT) && @fault_is(tree.pop_focus_trap(old),el::STALE_FOCUS_TRAP),"Same key path with replacement component namespace cannot revive old focus views or traps");
    check(!tree.focused()!!.slot,"Replaced namespace retires old focus rather than adopting an unrelated new component");
    build(&tree)!!; tree.focus(find(&tree,4))!!; pending_chord(&tree,0);
    el::FocusTrap outer=tree.push_focus_trap(find(&tree,3))!!;
    check(focused(&tree,4) && tree.chord_wait(1)!!==uint::max,"Trap push retires pending chord authority even when focus identity is unchanged");
    pending_chord(&tree,2); tree.pop_focus_trap(outer)!!;
    check(focused(&tree,4) && tree.chord_wait(3)!!==uint::max,"Trap pop retires pending chord authority even when restoring the same target");
    outer=tree.push_focus_trap(find(&tree,3))!!; pending_chord(&tree,4);
    build(&tree,{.remove_marker=true})!!;
    check(tree.chord_wait(5)!!==uint::max && @fault_is(tree.pop_focus_trap(outer),el::STALE_FOCUS_TRAP),"Committed trap pruning cancels pending input authority");
    tree.close()!!; app.close()!!;
}

fn void guards()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; build(&tree)!!;
    el::Tree foreign; foreign.init(&app)!!; build(&foreign)!!;
    el::ElementFocusHandle view=tree.focus_handle(find(&tree,4))!!;
    el::ElementFocusHandle other=foreign.focus_handle(find(&foreign,4))!!;
    check(@fault_is(view.contains(other),el::STALE_ELEMENT) && @fault_is(tree.focus_handle(find(&foreign,4)),el::STALE_ELEMENT),"Foreign tree element views reject before ancestry or mutation");
    el::FocusTrap token=tree.push_focus_trap(find(&tree,3))!!;
    check(@fault_is(foreign.pop_focus_trap(token),el::STALE_FOCUS_TRAP),"Trap tokens cannot cross live tree identities");
    tree.@frame({0,0,200,300},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        check(@fault_is(view.is_focused(),el::FRAME_BUSY) && @fault_is(view.focus(),el::FRAME_BUSY) && @fault_is(tree.focus_handle(view.id),el::FRAME_BUSY) && @fault_is(tree.push_focus_trap(find(&tree,3)),el::FRAME_BUSY) && @fault_is(tree.pop_focus_trap(token),el::FRAME_BUSY),"View queries and trap mutations cannot access an active staging frame");
    }!!;
    tree.invalidate_layout()!!;
    check(@fault_is(view.contains_focused(),el::STALE_LAYOUT) && @fault_is(tree.pop_focus_trap(token),el::STALE_LAYOUT),"Dirty layout rejects new facade queries and trap mutations"); build(&tree)!!;
    ulong serial=tree.state.focus_trap_serial; tree.state.focus_trap_serial=ulong::max;
    check(@fault_is(tree.push_focus_trap(find(&tree,5)),el::GENERATION_EXHAUSTED) && focused(&tree,4),"Trap generation exhaustion rejects without focus mutation"); tree.state.focus_trap_serial=serial;
    uint thread=app.thread; app.thread++;
    check(@fault_is(view.is_focused(),gpui::WRONG_THREAD) && @fault_is(tree.pop_focus_trap(token),gpui::WRONG_THREAD),"Main-thread ownership checks remain explicit for views and trap tokens"); app.thread=thread;
    el::Tree copy=tree; el::ElementFocusHandle moved={&copy,view.id};
    check(@fault_is(moved.is_focused(),el::TREE_MOVED) && @fault_is(copy.pop_focus_trap(token),el::TREE_MOVED),"Copied tree wrappers reject through the checked facade");
    tree.pop_focus_trap(token)!!; foreign.close()!!; tree.close()!!;
    check(@fault_is(view.focus(),el::TREE_CLOSED) && @fault_is(tree.pop_focus_trap(token),el::TREE_CLOSED),"Closing parent tree expires both non-owning view and trap access"); app.close()!!;
}
fn void run()
{
    handles_and_actionless(); pointer_order(); nesting_and_restoration(); commit_and_abort(); namespaces_and_boundaries(); guards();
    io::printn("Focus scopes V173 passed: actionless focus, checked non-owning views, nested/empty traps, LIFO restoration, committed prune/repair, abort rollback and optimized lifetime/thread guards");
}
