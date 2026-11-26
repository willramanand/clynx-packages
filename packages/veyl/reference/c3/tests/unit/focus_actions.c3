module focus_action_checks;
import gpui @public,gpui::entity @public,ui,ui::elements @public,ui::windows @public,ui::views @public,ui::view,input,ownership,std::io,libc;
alias el=module ui::elements;alias windows=module ui::windows;alias entity=module gpui::entity;alias views=module ui::views;alias view=module ui::view;
excuse { EXPECTED_ACTION_FAULT }
const ACTION=(ui::Action)41;
fn void check(bool value,String message){if(!value){io::eprintfn("FOCUS ACTION V236 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? build(el::Tree* tree,gpui::FocusHandle a,gpui::FocusHandle b,bool disabled=false,bool omit=false,bool commit=true)
{
 tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0).capture_action(ACTION).on_action(ACTION);el::Frame frame)
 {
  el::Node group=frame.add(frame.root()!,el::box((el::Key)2,40).column(0,0).focus_scope().capture_action(ACTION).on_action(ACTION))!;
  if(!omit)(void)frame.add(group,el::box((el::Key)3,20).track_focus(a).enabled(!disabled).capture_action(ACTION).on_action(ACTION))!;
  (void)frame.add(frame.root()!,el::box((el::Key)4,20).track_focus(b).capture_action(ACTION).on_action(ACTION))!;
  frame.layout()!;frame.prepaint()!;frame.paint()!;if(commit)frame.commit()!;
 }!;
}
fn uint? count_dispatch(gpui::FocusHandle owner,el::Tree* tree,bool propagate=true,bool fail=false,bool reenter=false)
{
 uint count;
 bool bound=owner.@dispatch_action(tree,ACTION;el::ActionEntry entry,el::ActionRoute* route)
 {
  count++;
  if(reenter)
  {
   check(@fault_is(count_dispatch(owner,tree),el::FRAME_BUSY),"Same Tree action reentry rejects");
   check(@fault_is(tree.close(),el::FRAME_BUSY),"Callback cannot free dispatch Tree");
   check(@fault_is(build(tree,owner,{}),el::FRAME_BUSY),"Callback cannot replace the committed frame");
  }
  if(fail)return EXPECTED_ACTION_FAULT~;
  if(propagate)route.propagate();
 }!;
 return bound ? count:0;
}
fn void routes_and_guards()
{
 gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
 gpui::FocusHandle a=app.focus_handle()!!;gpui::FocusHandle b=app.focus_handle()!!;gpui::FocusHandle unbound=app.focus_handle()!!;
 build(&tree,a,b)!!;b.focus(&tree)!!;
 check(count_dispatch(a,&tree)!!==6&&b.is_focused(&tree)!!,"Handle dispatch starts at its own committed node despite another focused leaf and default non-stop status");
 check(@fault_is(a.@dispatch_action(&tree,(ui::Action)0;el::ActionEntry entry,el::ActionRoute* route){},el::INVALID_ACTION),"Zero action rejects before callback");
 uint thread=app.thread;app.thread++;check(@fault_is(count_dispatch(a,&tree),gpui::WRONG_THREAD),"Main-thread checks precede origin access");app.thread=thread;
 check(count_dispatch(a,&tree,false)!!==4,"Capture continues root-to-leaf and bubble defaults stopped at leaf");
 uint calls;bool result=unbound.@dispatch_action(&tree,ACTION;el::ActionEntry entry,el::ActionRoute* route){calls++;}!!;
 check(!result&&!calls,"Unbound handle is a no-op without root fallback");
 check(@fault_is(count_dispatch(a,&tree,true,true),EXPECTED_ACTION_FAULT)&&count_dispatch(a,&tree,true,false,true)!!==6,"Callback fault unwinds pin/guard and subsequent dispatch succeeds");
 calls=0;result=a.@dispatch_action(&tree,ACTION;el::ActionEntry entry,el::ActionRoute* route){calls++;route.stop();route.propagate();}!!;
 check(result&&calls==1,"Explicit capture stop cannot be undone by propagation");
 el::FocusTrap trap=tree.push_focus_trap(tree.find({(el::Key)1,(el::Key)2})!!)!!;
 check(@fault_is(b.focus(&tree),el::FOCUS_TRAPPED)&&count_dispatch(b,&tree)!!==4,"Action origin ignores another active trap while focus mutation remains trapped");tree.pop_focus_trap(trap)!!;
 tree.disable_focus()!!;check(count_dispatch(a,&tree)!!==6,"Disabled keyboard focus does not disable explicit handle action traversal");
 build(&tree,a,b,true)!!;check(count_dispatch(a,&tree)!!==4,"Disabled origin stays a registered identity; existing disabled listener filtering skips only its handlers");
 build(&tree,a,b)!!;build(&tree,a,b,false,true,false)!!;check(count_dispatch(a,&tree)!!==6,"Aborted replacement preserves rendered action binding");
 build(&tree,a,b,false,true)!!;check(!count_dispatch(a,&tree)!!,"Committed omission unbinds action origin");
 build(&tree,a,b)!!;
 gpui::FocusHandle[256] pins;uint pin_count;
 while(pin_count<pins.len){gpui::FocusHandle pin=a.clone() ?? {};if(!pin.app)break;pins[pin_count++]=pin;}
 check(@fault_is(count_dispatch(a,&tree),ownership::CAPACITY),"Temporary clone admission fails before any callback");foreach(&pin:pins[:pin_count])pin.release()!!;
 gpui::App foreign;foreign.init()!!;gpui::FocusHandle wrong=foreign.focus_handle()!!;
 check(@fault_is(count_dispatch(wrong,&tree),gpui::WRONG_APP),"Foreign App authority rejects before callback");wrong.dispose();foreign.close()!!;
 gpui::WeakFocusHandle weak=a.downgrade()!!;calls=0;
 result=a.@dispatch_action(&tree,ACTION;el::ActionEntry entry,el::ActionRoute* route){if(!calls)a.release()!!;calls++;route.propagate();}!!;
 check(calls==6&&result,"Explicit temporary clone protects handle traversal after caller owner release");
 tree.close()!!;check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Dispatch pin retires after callback scope and committed binding teardown");
 b.dispose();unbound.dispose();app.close()!!;
}
struct Model {gpui::FocusHandle focus;}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{Model data=model.read()!;(void)builder.add(el::box((el::Key)10,20).track_focus(data.focus).capture_action(ACTION).on_action(ACTION))!;}
fn bool? window_dispatch_fault(windows::AnyWindowHandle window,gpui::FocusHandle focus)
{
 return window.@dispatch_action_from(focus,ACTION;windows::Context current,el::ActionEntry entry,el::ActionRoute* route)
 {current.remove_window()!;return EXPECTED_ACTION_FAULT~;};
}
fn void window_scope()
{
 gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;views::Registry erased;erased.init(&app)!!;windows::Registry windows;windows.init(&app)!!;
 gpui::FocusHandle focus=app.focus_handle()!!;entity::Entity{Model} model=models.new({focus})!!;
 view::View{Model} typed=view::clone_entity{Model}(&app,model,&render)!!;views::AnyView root=view::erase{Model}(&erased,&typed)!!;
 for(uint mode=0;mode<2;mode++)
 {
  if(mode)
  {typed=view::clone_entity{Model}(&app,model,&render)!!;root=view::erase{Model}(&erased,&typed)!!;}
  windows::AnyWindowHandle window=windows.create(&root,{0,0,100,100})!!;(void)window.render()!!;uint count;
  if(!mode)
  {
   bool bound=window.@dispatch_action_from(focus,ACTION;windows::Context current,el::ActionEntry entry,el::ActionRoute* route)
   {
    count++;check(current.handle.id.equals(window.id),"Scoped visitor supplies original current Window");
    gpui::WindowRoute associated=gpui::active_window_route(&app);check(associated.slot==window.id.slot,"Action visitor publishes current-window association");
    check(@fault_is(window.remove(),windows::WINDOW_BUSY),"Direct deletion stays checked during dispatch");
    check(@fault_is(window_dispatch_fault(window,focus),windows::WINDOW_BUSY),"Window update admission prevents recursive Window action dispatch");
    current.remove_window()!!;route.propagate();
   }!!;
   check(bound&&count==2&&@fault_is(window.info(),windows::STALE_WINDOW),"Requested retirement waits until route guard and Window scope finish");
  }
  else
  {check(@fault_is(window_dispatch_fault(window,focus),EXPECTED_ACTION_FAULT)&&@fault_is(window.info(),windows::STALE_WINDOW),"Callback fault cleans route/current-window scope and performs requested retirement once");}
  check(!gpui::active_window_route(&app).owner,"Window route stack is empty after success or fault");
 }
 windows.close()!!;erased.close()!!;model.release()!!;models.close()!!;focus.dispose();app.close()!!;
}
fn void run(){routes_and_guards();window_scope();io::printn("Focus actions V236 passed: immediate committed origin, checked scoped visitor, propagation, no-op and failure cleanup");}
