module accessibility_action_checks;
import accessibility @public, accessibility::action_handlers, accessibility::action_values,
    accessibility_checks, gpui @public, ownership, std::io;
alias ax=module accessibility;
alias checks=module accessibility_checks;
const ax::NodeId BUTTON=(ax::NodeId)30;
const ax::NodeId EDITOR=(ax::NodeId)20;
const ax::NodeId RUN=(ax::NodeId)21;
const ax::NodeId OTHER_RUN=(ax::NodeId)42;
excuse { ACTION_FAILURE }
struct Trace
{
    uint[16] order; uint count;
    uint[16] drops,clone_drops; uint fail_id;
    bool reentered,previous_scope_expired;
    char[2048] value; uint length; double number; int custom_id;
    ax::TextSelection selection; ax::ScrollUnit unit;
    action_values::View{Owned} saved;
}
struct Owned { Trace* trace; uint id; bool is_clone; }
struct Plain { Trace* trace; }
fn Owned? Owned.clone(&self) => {self.trace,self.id,true};
fn void Owned.dispose(&self)
{
    if (self.trace)
    {
        if (self.is_clone) { self.trace.clone_drops[self.id]++; }
        else { self.trace.drops[self.id]++; }
    }
    *self={};
}
fn void? observe(action_values::View{Owned} capture,ax::Store* store,ax::ActionRequest request)
{
    Owned value=capture.clone_owned()!; defer value.dispose(); Trace* trace=value.trace;
    if (value.id==2) trace.previous_scope_expired=checks::@fault_is(trace.saved.clone_owned(),ax::STALE_SCOPE);
    trace.saved=capture;
    if (trace.count<16) trace.order[trace.count++]=value.id;
    trace.reentered=checks::@fault_is(store.dispatch(request),ax::BUSY) &&
        checks::@fault_is(store.begin_frame("reentry"),ax::BUSY) && checks::@fault_is(store.close(),ax::BUSY) &&
        checks::@fault_is(store.app.close(),ownership::OWNERS_REMAIN);
    if (value.id==trace.fail_id) return ACTION_FAILURE~;
    trace.length=request.data.length; trace.value=request.data.value; trace.number=request.data.number;
    trace.custom_id=request.data.custom_id; trace.selection=request.data.selection; trace.unit=request.data.unit;
}
fn void? plain_observe(action_values::View{Plain} capture,ax::Store* store,ax::ActionRequest request)
{ Plain value=capture.read()!; value.trace.count++; }
fn void? add_owned(ax::Frame frame,ax::NodeId node,ax::Action action,Trace* trace,uint id)
{
    Owned source={trace,id,false}; action_handlers::adopt{Owned}(frame,node,action,&source,&observe)!;
    checks::check(!source.trace,"Successful action adoption explicitly clears source ownership");
}
fn void? initial(ax::Frame frame,Trace* trace)
{
    (void)frame.leaf(BUTTON,ax::Role.BUTTON)!; frame.bounds(BUTTON,{10,20,30,40})!;
    add_owned(frame,BUTTON,ax::Action.CLICK,trace,1)!; add_owned(frame,BUTTON,ax::Action.CLICK,trace,2)!;
}
fn void? replacement(ax::Frame frame,Trace* trace)
{
    (void)frame.leaf(BUTTON,ax::Role.BUTTON)!; frame.bounds(BUTTON,{10,20,30,40})!;
    add_owned(frame,BUTTON,ax::Action.CUSTOM_ACTION,trace,6)!;
    add_owned(frame,BUTTON,ax::Action.SCROLL_DOWN,trace,7)!;
    (void)frame.push(EDITOR,ax::Role.TEXT_INPUT)!;
    frame.text(EDITOR,ax::StringProperty.VALUE,"A😀")!;
    add_owned(frame,EDITOR,ax::Action.SET_VALUE,trace,4)!;
    add_owned(frame,EDITOR,ax::Action.SET_TEXT_SELECTION,trace,5)!;
    (void)frame.leaf(RUN,ax::Role.TEXT_RUN,true)!; frame.text(RUN,ax::StringProperty.VALUE,"A😀")!;
    char[2] lengths={1,4}; frame.character_lengths(RUN,lengths[..])!; frame.pop()!;
    (void)frame.leaf(OTHER_RUN,ax::Role.TEXT_RUN,true)!; frame.text(OTHER_RUN,ax::StringProperty.VALUE,"A")!;
    char[1] other={1}; frame.character_lengths(OTHER_RUN,other[..])!;
}
fn void run() @noinline
{
    gpui::App app; app.init()!!; ax::Store store; store.init(&app)!!; (void)store.request_active(true)!!;
    Trace* trace=mem::new(Trace); defer mem::free(trace);
    ax::Snapshot* old=mem::new(ax::Snapshot); defer mem::free(old);
    ax::Snapshot* snapshot=mem::new(ax::Snapshot); defer mem::free(snapshot);
    ax::Frame frame=store.begin_frame("Actions")!!; initial(frame,trace)!!; checks::check(frame.commit()!!,"Action frame commits before any delivery");
    store.copy_snapshot(old)!!; ax::ActionRequest click={old.stamp(BUTTON)!!,ax::Action.CLICK,{}};
    ax::Dispatch result=store.dispatch(click)!!;
    checks::check(result.delivered && result.fallback==ax::Builtin.NONE && trace.count==2 && trace.order[0]==1 && trace.order[1]==2 && trace.reentered && trace.previous_scope_expired,
        "All matching listeners run in declaration order with scoped payloads and checked reentry");
    checks::check(checks::@fault_is(trace.saved.clone_owned(),ax::STALE_SCOPE),"Returned action views cannot clone retired callback borrows");
    trace.fail_id=1; trace.count=0;
    checks::check(checks::@fault_is(store.dispatch(click),ACTION_FAILURE) && trace.count==1 && !trace.drops[1] && !trace.drops[2],
        "Handler fault stops remaining listeners while preserving retained committed ownership"); trace.fail_id=0;
    store.copy_snapshot(snapshot)!!; checks::check(snapshot.revision==old.revision,"Handler fault leaves committed reader state intact");
    frame=store.begin_frame("Late failure")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!; add_owned(frame,BUTTON,ax::Action.CLICK,trace,3)!!;
    frame.relate(BUTTON,ax::RelationKind.DETAILS,(ax::NodeId)999)!!;
    checks::check(checks::@fault_is(frame.commit(),ax::INVALID_SNAPSHOT) && !trace.drops[1] && !trace.drops[2] && !trace.drops[3],"Late validation cannot retire old handlers or prematurely destroy adopted staging captures");
    checks::check(checks::@fault_is(store.dispatch(click),ax::BUSY),"Action delivery does not enter while staging is active"); frame.abort()!!;
    checks::check(trace.drops[3]==1 && !trace.drops[1] && !trace.drops[2] && store.dispatch(click)!!.delivered,"Abort drops only new captures once and old action map remains usable");
    frame=store.begin_frame("Values and selections")!!; replacement(frame,trace)!!; checks::check(frame.commit()!!,"New full frame transactionally replaces action map");
    checks::check(trace.drops[1]==1 && trace.drops[2]==1,"Previous committed captures retire exactly once after successful publication");
    store.copy_snapshot(snapshot)!!;
    checks::check(checks::@fault_is(store.dispatch(click),ax::STALE_NODE),"Queued request from a retired semantic revision cannot hit replacement listeners");
    ax::ActionRequest request={snapshot.stamp(EDITOR)!!,ax::Action.SET_VALUE,ax::value_data("hello\0😀\r\n")!!};
    checks::check(store.dispatch(request)!!.delivered && trace.length==12 && (String)trace.value[:trace.length]=="hello\0😀\r\n","String action payload is copied with exact UTF8/NUL/newline bytes");
    request.data={.kind=ax::DataKind.NUMERIC_VALUE,.number=-7.25};
    checks::check(store.dispatch(request)!!.delivered && trace.number==-7.25 && snapshot.string(EDITOR,ax::StringProperty.VALUE)!!=="A😀","Numeric payload is delivered without silently changing published value metadata");
    request.action=ax::Action.SET_TEXT_SELECTION; request.data={.kind=ax::DataKind.TEXT_SELECTION,.selection={{RUN,1},{RUN,2}}};
    checks::check(store.dispatch(request)!!.delivered && trace.selection.anchor.character==1 && trace.selection.focus.character==2,"Selection payload indices refer to authored character units, not UTF8 bytes");
    uint calls=trace.count; request.data.selection.focus.character=5;
    checks::check(checks::@fault_is(store.dispatch(request),ax::INVALID_REQUEST) && trace.count==calls,"A UTF8 byte offset cannot masquerade as a character-unit selection index");
    request.data.selection.focus={OTHER_RUN,1};
    checks::check(checks::@fault_is(store.dispatch(request),ax::INVALID_REQUEST),"Selection endpoints cannot escape the target text subtree");
    request={snapshot.stamp(BUTTON)!!,ax::Action.CUSTOM_ACTION,{.kind=ax::DataKind.CUSTOM_ACTION,.custom_id=-17}};
    checks::check(store.dispatch(request)!!.delivered && trace.custom_id==-17,"Signed custom action IDs reach typed callbacks");
    request.action=ax::Action.SCROLL_DOWN; request.data={.kind=ax::DataKind.SCROLL_UNIT,.unit=ax::ScrollUnit.PAGE};
    checks::check(store.dispatch(request)!!.delivered && trace.unit==ax::ScrollUnit.PAGE,"Directional scroll payload retains source item/page units");
    request.action=ax::Action.COLLAPSE; request.data={};
    checks::check(!store.dispatch(request)!!.delivered && store.dispatch(request)!!.fallback==ax::Builtin.NONE,"Unsupported actions do nothing without inventing a handler");
    request.action=bitcast((uint)99,ax::Action);
    checks::check(checks::@fault_is(store.dispatch(request),ax::INVALID_REQUEST),"Unknown action rejects before any unchecked shift or callback");
    request={snapshot.stamp(BUTTON)!!,ax::Action.CUSTOM_ACTION,{.kind=ax::DataKind.CUSTOM_ACTION,.custom_id=1}}; request.target.tree++;
    checks::check(checks::@fault_is(store.dispatch(request),ax::STALE_NODE),"Foreign tree action authority rejects");
    frame=store.begin_frame("Rejected callback")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!;
    Owned preserved={trace,8,false};
    checks::check(checks::@fault_is(action_handlers::adopt{Owned}(frame,BUTTON,ax::Action.CLICK,&preserved,null),gpui::INVALID_CALLBACK) && preserved.trace==trace &&
        checks::@fault_is(frame.commit(),gpui::INVALID_CALLBACK),"Invalid callback preserves caller ownership and poisons the staging transaction"); frame.abort()!!; preserved.dispose();
    frame=store.begin_frame("Listener capacity")!!; (void)frame.leaf(BUTTON,ax::Role.BUTTON)!!;
    for (uint i=0;i<ax::LISTENER_LIMIT;i++) action_handlers::listen{Plain}(frame,BUTTON,ax::Action.CLICK,{trace},&plain_observe)!!;
    preserved={trace,9,false};
    checks::check(checks::@fault_is(action_handlers::adopt{Owned}(frame,BUTTON,ax::Action.CLICK,&preserved,&observe),ax::CAPACITY) && preserved.trace==trace,"Listener capacity rejects before taking another resource"); frame.abort()!!; preserved.dispose();
    request={snapshot.stamp(BUTTON)!!,ax::Action.CUSTOM_ACTION,{.kind=ax::DataKind.CUSTOM_ACTION,.custom_id=2}};
    (void)store.request_active(false)!!; calls=trace.count;
    checks::check(!store.dispatch(request)!!.delivered && trace.count==calls,"Inactive accessibility cannot deliver queued requests");
    (void)store.request_active(true)!!; checks::check(!store.dispatch(request)!!.delivered,"Reactivation waits for a new full semantic publication");
    store.dispose(); app.close()!!;
    for (uint i=1;i<=9;i++) checks::check(trace.drops[i]==1,"Each adopted or caller-retained owned capture retires exactly once");
    checks::check(old.string(ax::ROOT,ax::StringProperty.LABEL)!!=="Actions" && old.valid()!!,"Frozen reader snapshots retain values across action-map retirement and parent close");
    io::printn("Accessibility V210 portable action checks passed: ordered scoped handlers, exact value/selection/scroll/custom payloads, stale/capability/reentry guards, transactional ownership/fault cleanup; no native delivery");
}
