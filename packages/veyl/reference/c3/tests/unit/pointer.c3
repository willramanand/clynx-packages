module pointer_checks;
import platform::clipboard,input, ui, ui::elements, ui::text_input, text, text::editing, gpui, platform::windowing, std::io, std::math, libc;
alias el=module ui::elements;
alias controls=module platform::windowing;
alias edit=module text::editing;
fn void check(bool value,String message) { if (!value) { io::eprintfn("POINTER CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
fn void? build(el::Tree* tree,edit::Buffer* value,text::Font font={},bool editor=false)
{
    tree.@frame({0,0,100,90},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,30).on_click((ui::Action)1))!;
        if (editor) (void)frame.add(frame.root()!,el::box((el::Key)3,40).text_field((ui::Action)2,value.value()!,16,value.selection()!,ui::rgb(0xffffff)).font(font))!;
        frame.finish()!;
    }!;
}
fn void run()
{
    input::Event rich={.kind=input::Kind.PRESS,.button=input::MouseButton.RIGHT,.click_count=3,.x=1,.y=1};
    check(rich.valid() && !rich.primary(),"Copied nonprimary click metadata is admitted without primary authority");
    input::Event invalid=rich; invalid.pressed_button=input::MouseButton.LEFT;
    check(!invalid.valid(),"Move-only pressed-button metadata cannot hide in press payload");
    invalid=rich; invalid.kind=input::Kind.MOVE; check(!invalid.valid(),"Click button/count cannot hide in move");
    invalid={.kind=input::Kind.MOVE,.pressed_button=bitcast((uint)99,input::MouseButton)};
    check(!invalid.valid(),"Unknown pointer enum rejects before UI mutation");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    edit::Buffer buffer=edit::buffer("A")!!; build(&tree,&buffer)!!;
    check(tree.cursor_at(1,1)!!==controls::CursorStyle.POINTING_HAND &&
        tree.cursor_at(150,150)!!==controls::CursorStyle.ARROW,"Cursor inference uses committed action/editor hits and defaults outside");
    (void)tree.dispatch(rich)!!; rich.kind=input::Kind.RELEASE;
    check(tree.dispatch(rich)!!==(ui::Action)0,"Right-button down/up cannot activate primary controls");
    input::Event primary={.kind=input::Kind.PRESS,.x=1,.y=1,.button=input::MouseButton.LEFT,.click_count=1};
    (void)tree.dispatch(primary)!!;
    rich.kind=input::Kind.PRESS; (void)tree.dispatch(rich)!!; rich.kind=input::Kind.RELEASE; (void)tree.dispatch(rich)!!;
    check(tree.pointer_down()!!,"Nonprimary release does not release an armed primary control");
    (void)tree.dispatch({.kind=input::Kind.LEAVE})!!;
    check(tree.pointer_down()!!,"Mouse leave retains captured primary authority");
    primary.kind=input::Kind.RELEASE;
    check(tree.dispatch(primary)!!==(ui::Action)1,"Primary release after reentry activates exactly once");
    (void)tree.dispatch({.kind=input::Kind.PRESS,.x=1,.y=1})!!;
    check(tree.dispatch({.kind=input::Kind.RELEASE,.x=1,.y=1})!!==(ui::Action)1,"Legacy authored zero metadata remains a primary click");
    tree.invalidate_layout()!!;
    check(@fault_is(tree.cursor_at(1,1),el::STALE_LAYOUT),"Cursor inference rejects stale committed geometry");
    tree.close()!!; app.close()!!;
    io::printn("Pointer V203 copied/UI checks passed: metadata admission, primary isolation, leave/reentry and committed cursor inference");
}
// Caller supplies a real or synthetic font; the portable lane never relies on
// an installed native family. Native and synthetic calls exercise the same UI.
fn void editor_checks(text::Font font)
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    edit::Buffer buffer=edit::buffer("A")!!; uint initial_caret=buffer.selection()!!.caret;
    build(&tree,&buffer,font,true)!!;
    check(tree.cursor_at(1,31)!!==controls::CursorStyle.IBEAM,"Committed editor hit selects source IBeam request");
    el::Key[2] path={(el::Key)1,(el::Key)3}; el::ElementId field=tree.find(path[..])!!; tree.focus(field)!!;
    ui::text_input::Controller* controller=mem::new(ui::text_input::Controller); defer mem::free(controller);
    input::Event rich={.kind=input::Kind.PRESS,.button=input::MouseButton.RIGHT,.click_count=3,.x=50,.y=40};
    (void)controller.dispatch(&tree,field,&buffer,rich)!!;
    check(buffer.selection()!!.caret==initial_caret && !controller.drag.slot,"Nonprimary editor press cannot move caret or begin selection drag");
    input::Event primary={.kind=input::Kind.PRESS,.x=5,.y=40,.button=input::MouseButton.LEFT,.click_count=1};
    (void)tree.dispatch(primary)!!; (void)controller.dispatch(&tree,field,&buffer,primary)!!;
    check(controller.drag.equals(field),"Primary editor press still begins selection drag");
    rich.kind=input::Kind.RELEASE; (void)controller.dispatch(&tree,field,&buffer,rich)!!;
    check(controller.drag.equals(field),"Nonprimary editor release cannot terminate a primary drag");
    primary.kind=input::Kind.RELEASE; (void)tree.dispatch(primary)!!; (void)controller.dispatch(&tree,field,&buffer,primary)!!;
    check(!controller.drag.slot,"Primary editor release completes its own selection drag");
    (void)buffer.select(0,0)!!;controller.history.clear();
    input::Event backspace={.kind=input::Kind.KEY_DOWN,.key=input::Key.BACKSPACE};
    edit::DispatchOutcome boundary=controller.dispatch_outcome(&tree,field,&buffer,backspace)!!;
    check(boundary.handled&&!boundary.change.changed()&&buffer.value()!!=="A","Controller reports actual handled no-op at text boundary");
    check(!controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.KEY_DOWN,.key=input::Key.F1})!!.handled,"Unsupported editor key is not falsely handled");
    check(controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.KEY_DOWN,.key=input::Key.C,.modifiers=input::CONTROL})!!.handled,"Empty copy is recognized without requiring clipboard transfer");
    check(@fault_is(controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.KEY_DOWN,.key=input::Key.V,.modifiers=input::CONTROL}),platform::clipboard::UNAVAILABLE),"Clipboard failure propagates before any successful handled outcome");
    check(controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.COMPOSITION_START})!!.handled,"Composition start is recognized");
    edit::DispatchOutcome escape=controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.KEY_DOWN,.key=input::Key.ESCAPE})!!;
    check(escape.handled&&!escape.change.changed()&&!controller.composing,"Escape cancels composition and is handled despite no committed text edit");
    (void)controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.COMPOSITION_START})!!;
    check(!controller.dispatch_outcome(&tree,field,&buffer,{.kind=input::Kind.KEY_DOWN,.key=input::Key.TAB})!!.handled&&!controller.composing,"Tab ends provisional input without swallowing traversal");

    tree.invalidate_layout()!!;
    check(@fault_is(tree.cursor_at(1,1),el::STALE_LAYOUT),"Cursor inference rejects stale committed geometry");
    tree.close()!!; app.close()!!;
    io::printn("Pointer V203 editor checks passed: nonprimary caret/drag isolation, primary selection and committed IBeam inference");
}
