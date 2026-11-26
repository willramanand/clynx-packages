// Actual checked C3 codec/renderer facade, fake private provider/window only.
module native_accessibility_checks;
import accessibility @public, platform::a11y_native @public, gpu @public, gpui @public, platform, ownership;
import platform::windows::raw @public, accessibility_checks, std::io, libc;
alias ax=module accessibility;
alias native=module platform::a11y_native;
alias checks=module accessibility_checks;
struct Harness
{
    char marker,provider; uint creates,empty_creates,publishes,releases,drains,stale_queries; ulong generation,serial;
    native::Snapshot* packet; native::Status status; bool attached,fail_attach,fail_publish,malformed,late_bad,retire_on_publish,window_closed;
}
Harness* current;
fn int get(raw::NativeWindow* window,void** provider,native::Target* target,ulong* serial,int prepare)
{
    if((void*)window!=&current.marker || current.window_closed)return 0;
    if(prepare && !current.attached)current.generation++;
    *provider=current.attached ? &current.provider:null;
    *target={.hwnd=1,.identity=22,.generation=current.generation,.demand=current.serial,.thread=platform::thread_id()};*serial=current.serial;return 1;
}
fn int create(native::Target* target,native::Snapshot* packet,void** output)
{
    current.creates++;*output=&current.provider;
    current.status={.flags=1,.generation=target.generation,.demand=target.demand};
    if(packet){*current.packet=*packet;current.status.tree=packet.tree;current.status.revision=packet.revision;}
    else{current.empty_creates++;*current.packet={};}return 0;
}
fn int publish(void* provider,native::Snapshot* packet)
{
    current.publishes++;if(current.fail_publish)return 7;
    if(current.retire_on_publish){(void)clear((raw::NativeWindow*)&current.marker);current.window_closed=true;return 0;}
    if(current.status.tree && (packet.tree!=current.status.tree || packet.revision<current.status.revision))return 3;
    *current.packet=*packet;current.status.tree=packet.tree;current.status.revision=packet.revision;return 0;
}
fn void activate()
{if(current.attached && !(current.status.flags&2)){current.status.flags|=2;current.status.demand++;}}
fn int query(void* provider,native::Status* output)
{if(!current.attached){current.stale_queries++;return 5;}*output=current.status;if(current.malformed)output.flags=8;return 0;}
fn int message(void* provider,uint message,usz wp,iptr lp,iptr* result) => 0;
fn ulong release(void* provider) {current.releases++;current.serial=current.status.demand+1;return current.serial;}
fn int attach(raw::NativeWindow* window,ulong generation,void* provider,native::Message message,native::Release release)
{if(current.fail_attach)return 0;current.attached=true;return 1;}
fn int clear(raw::NativeWindow* window)
{if(current.attached){current.attached=false;(void)release(&current.provider);}return 1;}
fn int drain(void* provider,native::Request* output,uint capacity,uint* count)
{
    current.drains++;if(!current.status.tree){*count=0;return 0;}if(!capacity)return 2;
    uint amount=current.late_bad ? 2:1;if(capacity<amount)return 2;
    output[0]={.target={current.status.tree,current.status.revision,1,current.packet.nodes[1].incarnation},.action=0};
    if(amount==2)output[1]={.target={current.status.tree,current.status.revision,1,1},.action=20,.kind=2,.length=2049};
    *count=amount;return 0;
}
fn void run() @noinline
{
    checks::check(platform::capabilities().accessibility,"Windows reports implemented provider service independently of installation/qualification");
    checks::check(native::verify_abi(),"Independent Rust and C3 private packet sizes/offsets agree");
    native::Api previous=native::api;defer native::api=previous;
    current=mem::new(Harness);defer mem::free(current);current.packet=mem::new(native::Snapshot);defer mem::free(current.packet);
    native::api={&native::fact,&create,&publish,&query,&drain,&message,&release,&get,&attach,&clear};
    gpu::RendererRegistry registry;gpu::State* state=mem::new(gpu::State);state.thread=platform::thread_id();state.window={&current.marker,state.thread};
    gpu::RendererOwner owner=registry.new({state})!!;gpu::RendererOwner copied=owner;
    current.fail_attach=true;
    checks::check(checks::@fault_is(gpu::install_accessibility(owner),ax::PROVIDER_FAILED) && current.creates==1 && current.empty_creates==1 && current.releases==1 && !current.attached,"Failed empty install releases temporary provider before any App/Store/snapshot exists");
    current.fail_attach=false;ax::ProviderStatus status=gpu::install_accessibility(owner)!!;
    checks::check(status.installed && !status.active && !status.published_tree && !status.published_revision && status.generation==2,"Explicit installation admits a coherent unpublished provider without a Snapshot");
    checks::check(gpu::install_accessibility(owner)!!.generation==2 && current.creates==2,"Repeated install preserves existing generation and pending publication");
    ax::ActionRequest[2] placeholder;checks::check(gpu::drain_accessibility_actions(owner,placeholder[..])!!==0,"Unpublished placeholder drains no portable actions");
    activate();ulong demand=current.status.demand;activate();
    checks::check(gpu::accessibility_status(owner)!!.active && current.status.demand==demand && !current.status.tree,"Source placeholder activation requests one full frame; duplicate demand is stable");
    ax::Snapshot* snapshot=mem::new(ax::Snapshot);defer mem::free(snapshot);
    gpui::App app;app.init()!!;ax::Store store;store.init(&app)!!;
    checks::check(!store.status()!!.requested,"Store does not need collection before native installation");
    store.request_active(gpu::accessibility_status(owner)!!.active)!!;
    ax::Frame frame=store.begin_frame("Window")!!;
    (void)frame.push((ax::NodeId)1,ax::Role.TEXT_INPUT)!!;
    for(uint i=0;i<20;i++)frame.text((ax::NodeId)1,(ax::StringProperty)i,"é\0")!!;
    for(uint i=0;i<11;i++)frame.number((ax::NodeId)1,(ax::NumberProperty)i,(double)i+0.5)!!;
    for(uint i=0;i<9;i++)frame.index((ax::NodeId)1,(ax::IndexProperty)i,(ulong)i)!!;
    for(uint i=0;i<18;i++)frame.flag((ax::NodeId)1,(ax::Flag)i)!!;
    frame.selected((ax::NodeId)1,false)!!;frame.expanded((ax::NodeId)1,true)!!;frame.toggled((ax::NodeId)1,ax::Toggled.MIXED)!!;
    frame.orientation((ax::NodeId)1,ax::Orientation.VERTICAL)!!;frame.live((ax::NodeId)1,ax::Live.ASSERTIVE)!!;frame.direction((ax::NodeId)1,ax::TextDirection.BOTTOM_TO_TOP)!!;
    frame.bounds((ax::NodeId)1,{10,20,30,40},2)!!;frame.support((ax::NodeId)1,ax::Action.SET_TEXT_SELECTION)!!;frame.support((ax::NodeId)1,ax::Action.CLICK)!!;
    (void)frame.leaf((ax::NodeId)2,ax::Role.TEXT_RUN)!!;frame.text((ax::NodeId)2,ax::StringProperty.VALUE,"é\r\n")!!;
    char[2] lengths={2,2};frame.character_lengths((ax::NodeId)2,lengths[..])!!;frame.selection((ax::NodeId)1,{{(ax::NodeId)2,0},{(ax::NodeId)2,2}})!!;
    frame.pop()!!;for(uint i=0;i<5;i++)frame.relate((ax::NodeId)1,(ax::RelationKind)i,(ax::NodeId)2)!!;
    frame.support((ax::NodeId)1,ax::Action.FOCUS)!!;frame.focus((ax::NodeId)1)!!;frame.commit()!!;store.copy_snapshot(snapshot)!!;
    current.fail_publish=true;
    checks::check(checks::@fault_is(gpu::publish_accessibility(owner,snapshot),ax::PROVIDER_FAILED) && !gpu::accessibility_status(owner)!!.published_tree && current.creates==2,"Failed first publication preserves installed placeholder and does not allocate a second provider");
    current.fail_publish=false;status=gpu::publish_accessibility(owner,snapshot)!!;
    checks::check(status.installed && status.active && status.generation==2 && current.packet.node_count==3 && current.packet.focus==1,"First full snapshot binds the tree on the existing active placeholder provider");
    native::Node* node=&current.packet.nodes[1];
    checks::check(node.role==17 && node.states[0]==0 && node.states[1]==1 && node.states[2]==2 && node.states[5]==3 && node.flags==0x3ffff &&
        node.number_mask==0x7ff && node.index_mask==0x1ff && node.numbers[10]==10.5 && node.bounds[0]==20 && node.bounds[2]==60 && current.packet.relation_count==5 &&
        node.selection==1 && node.focus==2 && node.focus_character==2 && current.packet.nodes[2].character_count==2,"Codec preserves all optional state/property categories, device bounds, relations and UTF8 character selection");
    uint creates=current.creates;uint publishes=current.publishes;uint count=snapshot.data.count;snapshot.data.count=257;
    checks::check(checks::@fault_is(gpu::publish_accessibility(owner,snapshot),ax::INVALID_SNAPSHOT) && current.creates==creates && current.publishes==publishes,"Late malformed snapshot rejects before private setup/update");snapshot.data.count=count;
    current.fail_publish=true;checks::check(checks::@fault_is(gpu::publish_accessibility(owner,snapshot),ax::PROVIDER_FAILED) && current.packet.revision==snapshot.revision,"Failed staged native publication preserves prior tree");current.fail_publish=false;
    ulong tree=snapshot.tree;snapshot.tree++;checks::check(checks::@fault_is(gpu::publish_accessibility(owner,snapshot),ax::STALE_PUBLICATION),"Different tree requires explicit provider clear");snapshot.tree=tree;
    current.status.flags=3;current.status.demand=2;ax::ActionRequest[2] output;output[0].target.tree=999;output[1].target.tree=998;current.late_bad=true;
    checks::check(checks::@fault_is(gpu::drain_accessibility_actions(owner,output[..]),ax::INVALID_REQUEST) && output[0].target.tree==999 && output[1].target.tree==998,"Late malformed private request leaves all caller output unchanged");
    current.late_bad=false;checks::check(gpu::drain_accessibility_actions(owner,output[..])!!==1 && output[0].target.tree==tree,"Drain copies bounded requests without retaining App/Store pointers");
    store.close()!!;checks::check(checks::@fault_is(store.dispatch(output[0]),ax::CLOSED),"Late copied native action fails against closed Store");
    app.close()!!;checks::check(snapshot.valid()!! && gpu::accessibility_status(owner)!!.active,"Copied native source remains readable after Store/App close");
    current.malformed=true;checks::check(checks::@fault_is(gpu::accessibility_status(owner),ax::PROVIDER_FAILED),"Unknown private status bits cannot escape facade");current.malformed=false;
    uint thread=state.thread;state.thread++;checks::check(checks::@fault_is(gpu::accessibility_status(owner),gpu::WRONG_THREAD),"Renderer main-thread guard remains enabled in optimized modes");state.thread=thread;
    gpu::clear_accessibility(owner)!!;status=gpu::accessibility_status(owner)!!;
    checks::check(!status.installed && status.demand_serial==3 && current.releases==2,"Explicit clear retires provider exactly once and exposes deactivation demand serial");
    status=gpu::install_accessibility(owner)!!;checks::check(status.generation==3 && !status.published_tree && status.demand_serial==3,"Clear resets tree binding; replacement is again unpublished with continuing demand serial");
    gpu::clear_accessibility(owner)!!;
    status=gpu::publish_accessibility(owner,snapshot)!!;checks::check(status.generation==4 && status.published_tree==snapshot.tree && !status.active && current.empty_creates==3,"Legacy direct publish still creates and binds a provider without prior install");
    current.retire_on_publish=true;
    checks::check(checks::@fault_is(gpu::publish_accessibility(owner,snapshot),ax::CLOSED) && !current.attached && !current.stale_queries,"Publication reentry can retire provider/window; status reacquires authority without querying the released pointer");
    state.window={};owner.release()!!;checks::check(checks::@fault_is(gpu::install_accessibility(copied),ownership::STALE_HANDLE),"Released renderer aliases cannot install a replacement provider");registry.close()!!;
    io::printn("Accessibility lazy-bootstrap C3 native fake checks passed: empty install, one placeholder demand, first full publication/binding, cleanup and optimized guards; no UIA calls");
}
