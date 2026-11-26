module accessibility_host_checks;
import accessibility @public, accessibility_checks, gpui @public, gpui::desktop @public, gpui::entity;
import ui::windows @public, ui::views, ui::view, desktop_checks @public, platform::desktop @public, std::io;
alias ax=module accessibility;
alias checks=module accessibility_checks;
alias host=module gpui::desktop;
alias windows=module ui::windows;
alias views=module ui::views;
alias view=module ui::view;
struct Probe {desktop_checks::Trace trace;ax::ProviderStatus status;ax::NodeStamp target;uint installations,publications,clears,drains;bool reentrant,malformed,late_bad,fail_publish;}
fn ax::ProviderStatus? query(void* user,void* target)
{
    Probe* probe=user;probe.reentrant=checks::@fault_is(probe.trace.host.accessibility_status(probe.trace.current),host::HOST_BUSY);
    ax::ProviderStatus result=probe.status;if(probe.malformed)result.pending_actions=129;return result;
}
fn ax::ProviderStatus? publish(void* user,void* target,ax::Snapshot* snapshot)
{
    Probe* probe=user;probe.publications++;if(probe.fail_publish)return ax::PROVIDER_FAILED~;
    if(!probe.status.installed)(void)install(user,target)!;
    probe.target=snapshot.stamp((ax::NodeId)1)!;probe.status.installed=true;probe.status.published_tree=snapshot.tree;probe.status.published_revision=snapshot.revision;return query(user,target);
}
fn ax::ProviderStatus? install(void* user,void* target)
{
    Probe* probe=user;if(!probe.status.installed){probe.installations++;probe.status={.installed=true,.generation=probe.status.generation+1,.demand_serial=probe.status.demand_serial};}
    return query(user,target);
}
fn void? clear(void* user,void* target){Probe* probe=user;probe.clears++;probe.status={.generation=probe.status.generation,.demand_serial=probe.status.demand_serial+1};}
fn uint? drain(void* user,void* target,ax::ActionRequest[] output)
{
    Probe* probe=user;probe.drains++;if(!probe.status.published_tree)return 0;if(!output.len)return ax::CAPACITY~;
    output[0]={.target=probe.target,.action=ax::Action.CLICK};
    if(probe.late_bad){if(output.len<2)return ax::CAPACITY~;output[1]=output[0];output[1].data.kind=ax::DataKind.VALUE;output[1].data.length=2049;return 2;}return 1;
}
fn void run() @noinline
{
    gpui::App app;app.init()!!;entity::Store{desktop_checks::Model} models;models.init(&app)!!;
    views::Registry erased;erased.init(&app)!!;entity::Entity{desktop_checks::Model} model=models.new({12})!!;
    view::View{desktop_checks::Model} root_view=view::adopt{desktop_checks::Model}(&app,&model,&desktop_checks::render)!!;
    views::AnyView root=view::erase{desktop_checks::Model}(&erased,&root_view)!!;
    host::Host desktop;Probe* probe=mem::new(Probe);defer mem::free(probe);probe.trace.host=&desktop;
    host::init_driver(&desktop,&app,desktop_checks::ops(&probe.trace))!!;
    windows::AnyWindowHandle handle=desktop.open(&root,"Semantics",640,480)!!;probe.trace.current=handle;
    checks::check(checks::@fault_is(desktop.install_accessibility(handle),ax::PROVIDER_UNAVAILABLE),"Legacy Driver missing optional install hook reports typed unavailable before any Snapshot");
    desktop.state.services.a11y_publish=&publish;desktop.state.services.a11y_status=&query;desktop.state.services.a11y_clear=&clear;desktop.state.services.a11y_drain=&drain;desktop.state.services.a11y_install=&install;
    ax::ProviderStatus status=desktop.install_accessibility(handle)!!;
    checks::check(status.installed && !status.active && !status.published_tree && !status.published_revision && status.valid() && probe.reentrant,"Host installs an unpublished provider and guards callback reentry");
    status=desktop.install_accessibility(handle)!!;checks::check(probe.installations==1 && status.generation==1,"Repeated Host install preserves provider generation");
    ax::ActionRequest[2] empty;checks::check(desktop.drain_accessibility_actions(handle,empty[..])!!==0,"Unpublished provider returns an empty action prefix");
    status.published_tree=1;checks::check(!status.valid(),"Unpaired publication identity/revision is rejected");status.published_tree=0;status.pending_actions=1;
    checks::check(!status.valid(),"Unpublished provider cannot report portable queued requests");
    ax::Snapshot* snapshot=mem::new(ax::Snapshot);defer mem::free(snapshot);
    ax::Store store;store.init(&app)!!;checks::check(!store.status()!!.requested,"Semantic Store stays idle before AT demand");
    probe.status.active=true;probe.status.demand_serial=1;status=desktop.accessibility_status(handle)!!;store.request_active(status.active)!!;
    ax::Frame frame=store.begin_frame("Window")!!;(void)frame.leaf((ax::NodeId)1,ax::Role.BUTTON)!!;frame.support((ax::NodeId)1,ax::Action.CLICK)!!;frame.bounds((ax::NodeId)1,{10,20,30,40})!!;frame.commit()!!;store.copy_snapshot(snapshot)!!;
    probe.fail_publish=true;checks::check(checks::@fault_is(desktop.publish_accessibility(handle,snapshot),ax::PROVIDER_FAILED) && !probe.status.published_tree,"Failed first full publication preserves placeholder status");probe.fail_publish=false;
    status=desktop.publish_accessibility(handle,snapshot)!!;
    checks::check(status.installed && status.active && probe.publications==2 && probe.reentrant,"Host publishes first complete tree after demand without replacing provider");
    uint count=snapshot.data.count;snapshot.data.count=257;
    checks::check(checks::@fault_is(desktop.publish_accessibility(handle,snapshot),ax::INVALID_SNAPSHOT) && probe.publications==2,"Invalid copied snapshot rejects before private Host provider hook");snapshot.data.count=count;
    ax::ActionRequest[2] output;output[0].target.tree=900;output[1].target.tree=901;probe.late_bad=true;
    checks::check(checks::@fault_is(desktop.drain_accessibility_actions(handle,output[..]),ax::INVALID_REQUEST) && output[0].target.tree==900 && output[1].target.tree==901,"Host stages whole drain before changing caller output");
    probe.late_bad=false;checks::check(desktop.drain_accessibility_actions(handle,output[..])!!==1 && store.dispatch(output[0])!!.fallback==ax::Builtin.CLICK,"Copied native request uses ordinary checked Store action dispatch");
    store.close()!!;checks::check(checks::@fault_is(store.dispatch(output[0]),ax::CLOSED) && desktop.accessibility_status(handle)!!.installed,"Late request rejects closed Store while provider status requires no Store pointer");
    probe.malformed=true;checks::check(checks::@fault_is(desktop.accessibility_status(handle),ax::PROVIDER_FAILED),"Malformed backend status is rejected by Host facade");probe.malformed=false;
    host::Host moved=desktop;checks::check(checks::@fault_is(moved.clear_accessibility(handle),host::HOST_MOVED),"Copied Host cannot address provider ownership");
    uint thread=app.thread;app.thread++;checks::check(checks::@fault_is(desktop.accessibility_status(handle),gpui::WRONG_THREAD),"Host provider checks retain owning-thread guard in optimized modes");app.thread=thread;
    desktop.clear_accessibility(handle)!!;status=desktop.accessibility_status(handle)!!;checks::check(!status.installed && status.demand_serial==2 && probe.clears==1,"Host clear exposes explicit demand retirement without AT-detach claims");
    status=desktop.install_accessibility(handle)!!;checks::check(status.installed && status.generation==2 && !status.published_tree && status.demand_serial==2,"Replacement after clear resets publication binding and preserves demand history");desktop.clear_accessibility(handle)!!;
    status=desktop.publish_accessibility(handle,snapshot)!!;checks::check(status.installed && status.published_tree==snapshot.tree && status.generation==3,"Legacy Host direct publish remains usable without a preceding install call");desktop.clear_accessibility(handle)!!;
    handle.remove()!!;checks::check(checks::@fault_is(desktop.accessibility_status(handle),windows::STALE_WINDOW),"Removed Host window cannot reach recycled native provider");
    desktop.close()!!;erased.close()!!;models.close()!!;app.close()!!;checks::check(probe.trace.opened==probe.trace.closed,"Provider fixture balances explicit native window lifecycle");
    io::printn("Accessibility lazy-bootstrap Host checks passed: install before snapshot, placeholder demand/first publication, reset and checked action/ownership cleanup; fake services only");
}
