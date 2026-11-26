// Real retained CPU frames and checked weak callbacks. No native windows.
module focus_observation_checks;
import gpui @public,gpui::entity @public,gpui::focus_observation,gpui::lifecycle_values;
import ui::accessibility @public,accessibility @public;
import ui,ui::view,ui::views @public,ui::windows @public,ui::elements @public,input,ownership,std::io,libc;
alias entity=module gpui::entity;alias windows=module ui::windows;alias el=module ui::elements;alias view=module ui::view;alias views=module ui::views;
struct Model {gpui::FocusHandle parent,a,b;uint mode;bool fail;}
struct Target {uint calls;}
struct Trace {uint[128] log;uint count,drops,owners,clones;bool fail,restore,remove,spawn,expired;gpui::FocusHandle redirect;}
struct Payload {Trace* trace;uint tag;}
struct Owned {Trace* trace;bool live;}
alias Capture=lifecycle_values::View{Payload};
Capture escaped;gpui::Subscription current,late;entity::Entity{Target} callback_target;
excuse { EXPECTED_FAULT }
fn void check(bool value,String message){if(!value){io::eprintfn("FOCUS OBSERVATIONS V229 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.live){self.trace.owners--;self.trace.drops++;*self={};}}
fn Owned? Owned.clone(self){self.trace.owners++;self.trace.clones++;return self;}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
    Model value=model.read()!;
    el::Node parent=builder.add(el::box((el::Key)10,40).width(el::px(80)).column(0,0).track_focus(value.parent).accessible_button("parent").accessibility_id("parent"))!;
    if(value.mode!=2){(void)builder.child(parent,el::box((el::Key)11,18).width(el::px(40)).on_click((ui::Action)1).track_focus(value.a).accessible_button("a").accessibility_id("a"))!;}
    if(value.mode!=3){(void)builder.child(parent,el::box((el::Key)12,18).width(el::px(40)).on_click((ui::Action)2).track_focus(value.b).accessible_button("b").accessibility_id("b"))!;}
    if(value.fail)return EXPECTED_FAULT~;
}
struct Fixture {gpui::App app;entity::Store{Model} models;entity::Store{Target} targets;entity::Entity{Model} model;entity::Entity{Target} target;views::Registry views;windows::Registry windows;windows::AnyWindowHandle window;windows::VisualOrigin origin;gpui::FocusHandle parent,a,b;}
fn void Fixture.init(&self)
{
 self.app.init()!!;self.models.init(&self.app)!!;self.targets.init(&self.app)!!;self.views.init(&self.app)!!;self.windows.init(&self.app)!!;
 self.parent=self.app.focus_handle()!!;self.a=self.app.focus_handle()!!;self.b=self.app.focus_handle()!!;
 self.target=self.targets.new({})!!;self.model=self.models.new({.parent=self.parent,.a=self.a,.b=self.b})!!;
 entity::Entity{Model} copy=self.model.clone()!!;view::View{Model} typed=view::adopt{Model}(&self.app,&copy,&render)!!;
 views::AnyView erased=view::erase{Model}(&self.views,&typed)!!;self.window=self.windows.create(&erased,{0,0,100,60})!!;self.origin=windows::visual_origin(&self.app,self.window)!!;
 self.window.enable_accessibility("Focus")!!;(void)windows::access(self.window)!!.tree.request_accessibility(true)!!;
 (void)self.window.render()!!;callback_target=self.target;
}
fn void Fixture.close(&self)
{self.app.cancel_subscriptions()!!;self.windows.remove_all()!!;self.windows.close()!!;self.views.close()!!;self.model.release()!!;self.target.release()!!;self.models.close()!!;self.targets.close()!!;self.a.dispose();self.b.dispose();self.parent.dispose();self.app.close()!!;}
fn void set_mode(Fixture* f,uint mode,bool fail=false)
{f.model.@update(&f.app;entity::Context{Model} model){Model value=model.read()!!;value.mode=mode;value.fail=fail;model.set(value)!!;}!!;(void)f.app.flush()!!;}
fn void? changed(Capture capture,gpui::FocusChange change,entity::Context{Target} target,windows::Context window)
{
 Payload payload=capture.read()!;Trace* trace=payload.trace;trace.log[trace.count++]=payload.tag;escaped=capture;
 Target state=target.read()!;state.calls++;target.set(state)!;
 check(@fault_is(window.handle.render(),windows::WINDOW_BUSY),"Focus callback cannot recursively render its committed Window");
 check(@fault_is(window.handle.remove(),windows::WINDOW_BUSY),"Focus callback cannot free the record under the delivery batch");
 check(@fault_is(target.app()!.flush(),gpui::REENTRANT_FLUSH),"Focus callback cannot recursively flush activation/effects");
 if(change.kind==gpui::FocusChangeKind.OUT)check(gpui::same_focus_weak(change.blurred,change.previous.leaf),"Focus-out copies weak blurred old leaf");
 if(trace.spawn){trace.spawn=false;late=gpui::focus_observation::on_focus{Target,Payload}(target.app()!,callback_target,window.visual_origin()!,trace.redirect,{trace,99},&changed)!;}
 if(trace.restore){trace.restore=false;gpui::FocusQuery restore=window.focus_lost_restore_target()!;check(restore.found,"Lost-only restore query finds nearest surviving focusable ancestor");gpui::FocusHandle live=restore.handle.upgrade()!;defer live.dispose();window.focus(live)!;}
 else if(change.kind!=gpui::FocusChangeKind.LOST)check(!window.focus_lost_restore_target()!.found,"Restoration target is unavailable outside lost callbacks");
 if(trace.redirect.app && payload.tag==7)window.focus(trace.redirect)!;
 if(trace.expired)check(@fault_is(change.blurred.upgrade(),ownership::STALE_HANDLE),"Focus-out carries expired old leaf without retaining it");
 if(trace.remove)window.remove_window()!;
 if(trace.fail)return EXPECTED_FAULT~;
}
fn gpui::Subscription watch(Fixture* f,Trace* trace,gpui::FocusChangeKind kind,gpui::FocusHandle owner,uint tag)
{return gpui::focus_observation::observe{Target,Payload}(&f.app,f.target,f.origin,kind,owner,{trace,tag},&changed)!!;}
fn void transitions()
{
 Fixture* f=mem::new(Fixture);f.init();Trace trace;
 gpui::Subscription[6] subscriptions;
 subscriptions[0]=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.a,1);subscriptions[1]=watch(f,&trace,gpui::FocusChangeKind.BLUR,f.a,2);
 subscriptions[2]=watch(f,&trace,gpui::FocusChangeKind.IN,f.parent,3);subscriptions[3]=watch(f,&trace,gpui::FocusChangeKind.OUT,f.parent,4);
 subscriptions[4]=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.b,5);subscriptions[5]=watch(f,&trace,gpui::FocusChangeKind.LOST,{},6);
 check(subscriptions[0].status()!!.phase==gpui::SubscriptionPhase.PENDING,"Focus registration is pending");
 f.window.focus(f.a)!!;(void)f.window.render()!!;check(!trace.count,"Pending observers do not receive committed focus changes");
 (void)f.app.flush()!!;f.window.refresh()!!;(void)f.window.render()!!;check(!trace.count,"Activation never retroactively reports an earlier committed path");
 f.window.focus(f.b)!!;(void)f.window.render()!!;check(trace.count==2&&trace.log[0]==2&&trace.log[1]==5,"Sibling transition emits exact leaf blur/focus without ancestor out/in");
 check(@fault_is(escaped.read(),gpui::STALE_CONTEXT),"Copied focus capture view expires after typed callback scope");
 trace.count=0;f.window.dispatch({.kind=input::Kind.FOCUS_OUT})!!;(void)f.window.render()!!;check(trace.count==1&&trace.log[0]==4,"Inactive Window gates subtree path but does not emit raw focus lost");
 trace.count=0;f.window.dispatch({.kind=input::Kind.FOCUS_IN})!!;(void)f.window.render()!!;check(trace.count==2&&trace.log[0]==3&&trace.log[1]==5,"Activation restores subtree and exact-leaf notification");
 trace.count=0;f.window.blur()!!;(void)f.window.render()!!;check(trace.count==2&&trace.log[0]==6&&trace.log[1]==4,"Raw focus lost runs first, then subtree out");
 trace.count=0;f.window.focus(f.a)!!;set_mode(f,0,true);check(@fault_is(f.window.render(),EXPECTED_FAULT)&&!trace.count,"Failed staged frame never publishes focus notifications");
 set_mode(f,0);(void)f.window.render()!!;check(trace.count==2&&trace.log[0]==1&&trace.log[1]==3,"Successful retry publishes focus once");
 f.window.disable_focus()!!;trace.count=0;(void)f.window.render()!!;check(trace.count==3&&trace.log[0]==6,"disable_focus blurs once and requests a frame");
 f.window.focus(f.b)!!;f.window.focus_next()!!;f.window.focus_prev()!!;(void)f.window.render()!!;check(!f.window.focused()!!.found,"Disabled focus ignores programmatic/tab movement");
 el::Tree* tree=&windows::access(f.window)!!.tree;
 el::ElementId first=el::focus_binding(tree.state,f.a.downgrade()!!);el::FocusEntry entry=el::focus_entry(tree.state.focus_entries[:tree.state.focus_count],first);
 float x=entry.bounds.x+1;float y=entry.bounds.y+1;
 (void)f.window.dispatch({.kind=input::Kind.PRESS,.x=x,.y=y})!!;
 check(f.window.dispatch({.kind=input::Kind.RELEASE,.x=x,.y=y})!!==(ui::Action)1&&!f.window.focused()!!.found,"Disabled keyboard focus preserves ordinary pointer actions");
 f.close();mem::free(f);
}
fn void lost_restore_and_fault()
{
 Fixture* f=mem::new(Fixture);f.init();Trace trace;
 gpui::Subscription lost=watch(f,&trace,gpui::FocusChangeKind.LOST,{},6);gpui::Subscription focus=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.parent,8);
 (void)f.app.flush()!!;f.window.focus(f.a)!!;(void)f.window.render()!!;
 trace.restore=true;set_mode(f,2);(void)f.window.render()!!;
 check(trace.count==1&&trace.log[0]==6&&f.window.info()!!.dirty,"Lost restoration schedules next frame rather than changing committed candidate path");
 check(f.window.focused()!!.found,"Lost restoration sets pending logical focus");
 (void)f.window.render()!!;check(trace.count==2&&trace.log[1]==8,"Restored ancestor is reported only on subsequent successful frame");
 gpui::Subscription blur=watch(f,&trace,gpui::FocusChangeKind.BLUR,f.parent,9);(void)f.app.flush()!!;trace.fail=true;trace.count=0;
 accessibility::Snapshot* semantic=mem::new(accessibility::Snapshot);defer mem::free(semantic);(void)semantic_focused(f.window,semantic);ulong revision=semantic.revision;
 ulong epoch=windows::access(f.window)!!.tree.state.committed_epoch;
 f.window.blur()!!;check(@fault_is(f.window.render(),EXPECTED_FAULT),"Focus callback fault propagates through postcommit render boundary");
 check(windows::access(f.window)!!.tree.state.committed_epoch>epoch&&windows::access(f.window)!!.desktop.needs_present&&!f.app.flushing&&!f.app.active_scopes&&!windows::access(f.window)!!.focus_dispatching,"Fault preserves committed Scene and cleans delivery/owner scopes");
 check(semantic_focused(f.window,semantic)==""&&semantic.revision>revision,"Postcommit callback fault preserves newly committed semantic focus bank");
 check(trace.count==2&&lost.status()!!.phase==gpui::SubscriptionPhase.ACTIVE&&blur.status()!!.phase==gpui::SubscriptionPhase.ACTIVE,"Persistent listeners survive callback faults while remaining matching callbacks still finish");
 trace.fail=false;uint calls=trace.count;f.window.refresh()!!;(void)f.window.render()!!;check(trace.count==calls,"Postcommit fault retry cannot redeliver the already committed transition");
 focus.cancel()!!;f.close();mem::free(f);
}
fn void? owned_changed(lifecycle_values::View{Owned} capture,gpui::FocusChange change,entity::Context{Target} target,windows::Context window)
{Owned value=capture.clone_owned()!;defer value.dispose();value.trace.count++;current.cancel()!;Owned extra=capture.clone_owned()!;check(extra.live,"Self-cancel keeps capture until callback returns");extra.dispose();return EXPECTED_FAULT~;}
fn void ownership_and_retirement()
{
 Fixture* f=mem::new(Fixture);f.init();Trace trace;trace.owners=1;Owned value={&trace,true};
 gpui::FocusChangeKind invalid_kind;*((uint*)&invalid_kind)=99;gpui::Subscription invalid;check(@fault_is(gpui::focus_observation::adopt{Target,Owned}(&f.app,f.target,f.origin,invalid_kind,f.a,&value,&owned_changed),gpui::INVALID_CALLBACK)&&value.live&&trace.owners==1,"Invalid admission preserves caller-owned capture");
 current=gpui::focus_observation::adopt{Target,Owned}(&f.app,f.target,f.origin,gpui::FocusChangeKind.FOCUS,f.a,&value,&owned_changed)!!;check(!value.live,"Adoption explicitly transfers capture");
 (void)f.app.flush()!!;f.window.focus(f.a)!!;check(@fault_is(f.window.render(),EXPECTED_FAULT),"Owned callback fault propagates after its committed transition");
 check(trace.count==1&&trace.drops==3&&!trace.owners,"Running self-cancel releases registered capture and explicit callback clone exactly once");

 gpui::Subscription token=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.b,1);gpui::Subscription stale_alias=token;token.cancel()!!;
 token=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.b,2);stale_alias.cancel()!!;check(token.status()!!.phase==gpui::SubscriptionPhase.PENDING,"Cancelled/reused slot cannot be revived or cancelled through stale alias");
 (void)f.app.flush()!!;f.window.remove()!!;check(token.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Window retirement cancels captures before freeing its Tree");
 token.cancel()!!;f.close();mem::free(f);
}
fn String semantic_focused(windows::AnyWindowHandle window,accessibility::Snapshot* snapshot)
{window.copy_accessibility_snapshot(snapshot)!!;accessibility::NodeId id=snapshot.real_focus()!!;if(id==accessibility::ROOT)return "";return snapshot.string(id,accessibility::StringProperty.AUTHOR_ID)!!;}
fn void cutoff_and_weak_lifetimes()
{
 Fixture* f=mem::new(Fixture);f.init();accessibility::Snapshot* semantic=mem::new(accessibility::Snapshot);defer mem::free(semantic);Trace trace;trace.redirect=f.b;trace.spawn=true;
 current=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.a,7);(void)f.app.flush()!!;
 f.window.focus(f.a)!!;(void)f.window.render()!!;
 check(trace.count==1&&late.status()!!.phase==gpui::SubscriptionPhase.PENDING&&f.window.info()!!.dirty,"Reentrant registration waits activation and callback redirect requests another frame");
 check(gpui::same_focus_weak(windows::access(f.window)!!.tree.state.committed_focus_snapshot.path.leaf,f.a.downgrade()!!),"Callback focus change preserves immutable current frame snapshot");
 check(semantic_focused(f.window,semantic)=="a","Semantic and observer snapshots both retain painted focus despite callback redirect");
 (void)f.app.flush()!!;(void)f.window.render()!!;check(trace.count==2&&trace.log[1]==99,"Next activated listener receives next committed redirected leaf exactly once");
 check(semantic_focused(f.window,semantic)=="b","Subsequent frame swaps observer and semantic focus together");
 late.cancel()!!;current.cancel()!!;trace.redirect={};trace.count=0;
 gpui::Subscription out=watch(f,&trace,gpui::FocusChangeKind.OUT,f.parent,4);
 f.window.focus(f.a)!!;(void)f.window.render()!!;(void)f.app.flush()!!;
 gpui::WeakFocusHandle retired=f.a.downgrade()!!;f.a.release()!!;trace.expired=true;set_mode(f,2);(void)f.window.render()!!;
 check(trace.count==1&&trace.log[0]==4&&@fault_is(retired.upgrade(),ownership::STALE_HANDLE),"Observer stores only weak watch/path and reports removed/expired old leaf");
 out.cancel()!!;trace.expired=false;
 gpui::Subscription weak_target=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.b,1);
 f.target.release()!!;f.targets.close()!!;
 check(weak_target.status()!!.phase==gpui::SubscriptionPhase.CANCELLED,"Weak target retirement cancels pending registration before its header closes");
 f.target={};f.app.cancel_subscriptions()!!;f.windows.remove_all()!!;f.windows.close()!!;f.views.close()!!;f.model.release()!!;f.models.close()!!;f.b.dispose();f.parent.dispose();f.app.close()!!;mem::free(f);
}
fn void admission_and_direct_removal()
{
 Fixture* f=mem::new(Fixture);f.init();Trace trace;trace.owners=1;Owned payload={&trace,true};
 gpui::App foreign;foreign.init()!!;gpui::FocusHandle other=foreign.focus_handle()!!;
 check(@fault_is(gpui::focus_observation::adopt{Target,Owned}(&f.app,f.target,f.origin,gpui::FocusChangeKind.FOCUS,other,&payload,&owned_changed),gpui::WRONG_APP)&&payload.live&&trace.owners==1,"Foreign watched focus rejects before capture transfer");other.dispose();foreign.close()!!;
 uint thread=f.app.thread;f.app.thread++;check(@fault_is(f.window.focus(f.a),gpui::WRONG_THREAD),"Main-thread checks remain active on retained focus facade");f.app.thread=thread;
 gpui::Subscription[64] tokens;foreach(&token:tokens)*token=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.b,0);
 uint effects=f.app.effect_count;check(@fault_is(gpui::focus_observation::adopt{Target,Owned}(&f.app,f.target,f.origin,gpui::FocusChangeKind.FOCUS,f.a,&payload,&owned_changed),gpui::CAPACITY)&&payload.live&&f.app.effect_count==effects,"Observer capacity failure preserves capture and activation queue");
 foreach(&token:tokens)token.cancel()!!;payload.dispose();(void)f.app.flush()!!;
 trace.remove=true;trace.fail=true;gpui::Subscription token=watch(f,&trace,gpui::FocusChangeKind.FOCUS,f.a,1);(void)f.app.flush()!!;
 f.window.focus(f.a)!!;check(@fault_is(f.window.render(),EXPECTED_FAULT)&&@fault_is(f.window.info(),windows::STALE_WINDOW)&&!f.app.flushing&&!f.app.active_scopes,"Direct Window removal requested by faulting callback retires only after delivery scopes unwind");
 token.cancel()!!;f.close();mem::free(f);
}
fn void run(){transitions();lost_restore_and_fault();ownership_and_retirement();cutoff_and_weak_lifetimes();admission_and_direct_removal();host_retirement();io::printfn("Focus observations V229 passed");}




// Real Host pending raw/key path with private fake driver, no OS windows.
import gpui::desktop @public,platform::desktop @public,platform::wake @public,gpu;
alias host=module gpui::desktop;alias backend=module platform::desktop;
struct NativeFake {uint polls,closed,draws;bool dirty;input::KeyTicket ticket;input::Event event;}
fn void*? fake_open(void* user,String title,uint width,uint height){return user;}
fn void fake_close(void* user,void* target){NativeFake* fake=target;fake.closed++;fake.ticket={};}
fn bool? fake_poll(void* user,void* target,input::Batch* batch,bool wait,uint timeout,wake::Signal signal)
{NativeFake* fake=target;fake.polls++;batch.size={100,60};batch.dirty=fake.dirty;fake.dirty=false;if(fake.event.key_ticket.present()){batch.storage[batch.count++]=fake.event;fake.ticket=fake.event.key_ticket;fake.event={};}return true;}
fn bool? fake_draw(void* user,void* target,gpu::Quad[] quads,char[] text,char[] images){((NativeFake*)target).draws++;return true;}
fn void? fake_key(void* user,void* target,input::KeyTicket ticket,bool consumed){((NativeFake*)target).ticket={};}
fn bool? fake_text(void* user,void* target,input::TextInput settings){return false;}
fn void host_retirement()
{
 for(uint attempt=0;attempt<2;attempt++)
 {
  Fixture* f=mem::new(Fixture);f.init();host::Host desktop;NativeFake fake={.dirty=true};
  host::init_driver(&desktop,&f.app,{.user=&fake,.open=&fake_open,.close=&fake_close,.poll=&fake_poll,.draw=&fake_draw,.key=&fake_key,.text=&fake_text})!!;
  views::AnyView root=f.window.root_clone()!!;windows::AnyWindowHandle window=desktop.open(&root)!!;
  host::RoutedBatch* output=mem::new(host::RoutedBatch);defer mem::free(output);(void)desktop.next(output,false)!!;
  Trace trace;trace.remove=true;trace.fail=attempt==1;
  gpui::Subscription token=gpui::focus_observation::on_focus{Target,Payload}(&f.app,f.target,windows::visual_origin(&f.app,window)!!,f.a,{&trace,1},&changed)!!;
  (void)f.app.flush()!!;window.focus(f.a)!!;fake.event={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,7}};fake.dirty=true;
  if(attempt){check(@fault_is(desktop.next(output,false),EXPECTED_FAULT)&&desktop.state.pending_poll&&fake.ticket.present()&&!fake.closed,"Postcommit removal fault preserves immutable held raw batch/native ticket until retry");}
  uint polls=fake.polls;
  check(desktop.next(output,false)!!==host::Step.CLOSED&&output.window.id.equals(window.id)&&!output.input.count&&fake.closed==1&&!fake.ticket.present()&&!desktop.state.pending_poll,"Requested Host removal closes before publishing semantic/input/key output and releases native ticket once");
  if(attempt)check(fake.polls==polls,"Retirement retry never polls the consumed native batch again");
  token.cancel()!!;desktop.close()!!;f.close();mem::free(f);
 }
}
