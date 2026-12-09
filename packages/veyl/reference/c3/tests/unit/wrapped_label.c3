module wrapped_label_checks;
import ui, ui::elements @public, ui::dynamic @public, gpui, text, std::io, libc;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("WRAPPED LABEL V146 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    el::Element descriptor=el::box((el::Key)2,0).height(el::content()).shaped_label("AB",20,ui::rgb(0xffffff)).text_wrap();
    check(el::valid_element(descriptor) && descriptor.wrap_text && !descriptor.text_wrap(false).wrap_text,"Copied opt-in wrapping flag has explicit disable");
    check(!el::valid_element(el::box((el::Key)2,0).label("AB",1,ui::rgb(0xffffff)).text_wrap()),"Unsupported bitmap wrapping rejects");
    check(!el::valid_element(el::box((el::Key)2,0).text_field((ui::Action)1,"AB",20,{0,0},ui::rgb(0xffffff)).text_wrap()),"Unsupported wrapped editing rejects");
    el::Element rich=descriptor; rich.rich=true; rich.editable=true;
    check(!el::valid_element(rich),"Unsupported wrapped rich editing rejects");
    el::Element aligned=descriptor; aligned.text_alignment=el::TextAlign.CENTER;
    check(el::valid_element(aligned),"Static per-row alignment now admits");
    check(!descriptor.label("AB",1,ui::rgb(0xffffff)).wrap_text,"Selecting bitmap text resets wrap mode");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    dynamic::Registry registry; registry.init(&app)!!;
    dynamic::AnyElement erased=registry.element(descriptor)!!;
    descriptor.wrap_text=false;
    tree.@frame({0,0,40,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node root=frame.root()!!;
        el::Node copied=erased.attach(frame,root)!!;
        check(frame.tree.state.nodes[copied.index].style.wrap_text,"Erased description retains wrap flag after caller mutation");
        descriptor.key=(el::Key)3;
        el::Node node=frame.add(root,descriptor.text_wrap())!!;
        check(frame.tree.state.nodes[node.index].style.wrap_text,"Frame owns copied flag");
        check(@fault_is(frame.add(root,rich),el::INVALID_ELEMENT),"Frame rejects unsupported wrapped rich editing before publication");
    }!!;
    registry.close()!!; tree.close()!!; app.close()!!;
    io::printn("Wrapped label V146 values passed: explicit static-only admission and copied Frame/erased opt-in flag");
}
