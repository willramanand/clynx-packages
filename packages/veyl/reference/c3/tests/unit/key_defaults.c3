module key_default_checks;
import gpui,input,input::listeners,ui,ui::elements @public,element_listeners_checks @public;
import text::editing,ui::text_input,std::io,libc;
alias el=module ui::elements;alias ls=module input::listeners;alias fixtures=module element_listeners_checks;
fn void check(bool value,String message){if(!value){io::eprintfn("KEY DEFAULT FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn el::ElementId target(fixtures::Fixture* f)=>f.tree.find({(el::Key)1,(el::Key)2})!!;
fn void recognition()
{
    fixtures::Fixture* f=mem::new(fixtures::Fixture);f.init();fixtures::frame(f,fixtures::root(),fixtures::child());
    check(!f.tree.key_outcome(input::Key.SPACE,true)!!.handled,"Unfocused Space has no default target");
    f.tree.focus(target(f))!!;
    el::KeyOutcome outcome=f.tree.key_outcome(input::Key.SPACE,true)!!;
    check(outcome.handled && !outcome.action,"Button arm is handled before it emits an activation");
    check(f.tree.key_outcome(input::Key.SPACE,true,true)!!.handled,"Accepted held-button repeat remains recognized without duplicate activation");
    check(!f.tree.key_outcome(input::Key.F5,true)!!.handled,"Unsupported default is unhandled");
    outcome=f.tree.key_outcome(input::Key.SPACE,false)!!;
    check(outcome.handled && outcome.action==(ui::Action)7,"Matching release emits exactly one handled action");
    check(!f.tree.key_outcome(input::Key.SPACE,false)!!.handled,"Unarmed release is unhandled");
    check(!f.tree.key_outcome(input::Key.ENTER,true,false,input::CONTROL)!!.handled,"Modified button default is rejected");
    check(f.tree.key_outcome(input::Key.TAB,true)!!.handled && !f.tree.key_outcome(input::Key.TAB,true,true)!!.handled && !f.tree.key_outcome(input::Key.TAB,false)!!.handled,"Tab recognizes actual traversal branch, excluding ignored repeats/releases");
    check(f.tree.key_outcome(input::Key.ESCAPE,true)!!.handled && !f.tree.key_outcome(input::Key.ESCAPE,false)!!.handled,"Escape recognizes default cancellation only on down");
    f.tree.window_focus(false)!!;check(!f.tree.key_outcome(input::Key.ENTER,true)!!.handled,"Inactive Window does not handle keyboard defaults");f.tree.window_focus(true)!!;
    check(@fault_is(f.tree.key_outcome(input::Key.NONE,true),input::INVALID_EVENT),"Invalid input has no successful outcome");
    input::Event preferred={.kind=input::Kind.KEY_DOWN,.key=input::Key.SPACE,.key_text=input::key_text(input::KeyTextMode.PREFER_CHARACTER," ")!!,.key_ticket={1,1}};
    el::EventResult raw=el::dispatch_tree_event(&f.tree,preferred,false,true)!!;
    check(!raw.token.present() && !el::complete_key_default(&f.tree,preferred,raw.token)!!.handled && !f.tree.key_outcome(input::Key.SPACE,false)!!.handled,"Listener-free deferred completion preserves native character preference");
    f.tree.close()!!;check(@fault_is(f.tree.key_outcome(input::Key.ENTER,true),el::TREE_CLOSED),"Expired Tree rejects outcome access");
    f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
fn void deferred_defaults()
{
    fixtures::Fixture* f=mem::new(fixtures::Fixture);f.init();
    ls::Listener listener=fixtures::make(f,ls::key_down(),1);
    fixtures::frame(f,fixtures::root(),fixtures::child().listen(listener)!!);listener.dispose();f.tree.focus(target(f))!!;
    input::Event down={.kind=input::Kind.KEY_DOWN,.key=input::Key.SPACE};
    el::EventResult raw=el::dispatch_tree_event(&f.tree,down,false,true)!!;
    check(fixtures::read(f).count==1 && !raw.action && raw.propagate && raw.token.present(),"Deferred route executes actual raw listeners and issues one-use default authority");
    check(!f.tree.key_outcome(input::Key.SPACE,false)!!.handled,"Raw-only stage does not arm a button");
    el::KeyOutcome outcome=el::complete_key_default(&f.tree,down,raw.token)!!;
    check(outcome.handled && !outcome.action && f.tree.key(input::Key.SPACE,false)!!==(ui::Action)7,"Authorized completion applies real default once");
    check(@fault_is(el::complete_key_default(&f.tree,down,raw.token),ls::STALE_DEFAULT_TOKEN),"Default authority cannot be replayed");
    listener=fixtures::make(f,ls::key_down(),2,fixtures::Mode.PREVENT);
    fixtures::frame(f,fixtures::root(),fixtures::child().listen(listener)!!);listener.dispose();
    raw=el::dispatch_tree_event(&f.tree,down,false,true)!!;
    check(raw.default_prevented && !el::complete_key_default(&f.tree,down,raw.token)!!.handled && !f.tree.key_outcome(input::Key.SPACE,false)!!.handled,"Raw prevention blocks actual default arming");
    listener=fixtures::make(f,ls::key_down(),3,fixtures::Mode.STOP);
    fixtures::frame(f,fixtures::root(),fixtures::child().listen(listener)!!);listener.dispose();
    raw=el::dispatch_tree_event(&f.tree,down,false,true)!!;
    check(!raw.propagate && !el::complete_key_default(&f.tree,down,raw.token)!!.handled,"Raw propagation stop blocks actual default");
    listener=fixtures::make(f,ls::key_down(),4,fixtures::Mode.FAIL);
    fixtures::frame(f,fixtures::root(),fixtures::child().listen(listener)!!);listener.dispose();
    check(@fault_is(el::dispatch_tree_event(&f.tree,down,false,true),fixtures::CALLBACK_FAILURE) &&
        @fault_is(f.tree.default_token(),ls::STALE_DEFAULT_TOKEN) && !f.tree.key_outcome(input::Key.SPACE,false)!!.handled,"Raw callback fault invalidates default authority and leaves button unarmed");
    check(@fault_is(el::dispatch_tree_event(&f.tree,{.kind=input::Kind.FOCUS_OUT},false,true),input::INVALID_EVENT),"Deferred keyboard route rejects unrelated events");
    f.close();mem::free(f);
}
fn void editable_defaults()
{
    fixtures::Fixture* f=mem::new(fixtures::Fixture);f.init();
    text::editing::Buffer buffer=text::editing::buffer("A")!!;
    ls::Listener listener=fixtures::make(f,ls::key_down(),1);
    fixtures::editor_frame(f,listener,&buffer);listener.dispose();f.tree.focus(target(f))!!;
    check(!f.tree.key_outcome(input::Key.SPACE,true)!!.handled && !f.tree.key_outcome(input::Key.ENTER,true)!!.handled,"Editable focus keeps text keys available for the real editor");
    ui::text_input::Controller* editor=mem::new(ui::text_input::Controller);defer mem::free(editor);
    input::Event left={.kind=input::Kind.KEY_DOWN,.key=input::Key.LEFT};
    el::EventResult raw=el::dispatch_tree_event(&f.tree,left,false,true)!!;
    text::editing::DispatchOutcome outcome=editor.dispatch_outcome(&f.tree,target(f),&buffer,left,{},raw.token)!!;
    check(outcome.handled && buffer.selection()!!.caret==0,"Deferred route permits actual editor handling with the original token");
    check(@fault_is(el::complete_key_default(&f.tree,left,raw.token),ls::STALE_DEFAULT_TOKEN),"Editor completion spends the same authority as Tree defaults");
    f.close();mem::free(f);
}
fn void run(){recognition();deferred_defaults();editable_defaults();io::printn("Tree key-default outcome and deferred raw checks passed");}
