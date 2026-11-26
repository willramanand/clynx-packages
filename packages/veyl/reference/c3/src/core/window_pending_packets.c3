// Selected GPUI pending_input_changed behavior at Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Deferred copied C3 notices; one future cancellation is reserved before mutation.
module gpui;
import input::bindings, input::keystroke, ui::elements @public, ui::windows @public;
struct PendingInputPacket @private {input::bindings::PendingInputSnapshot value;}
struct PendingInputSource @private
{App* app;WindowRoute route;ui::elements::Tree* tree;PendingInputPacket* cancellation;uint promise;bool closing;}
struct PendingInputPlan @private
{PendingInputSource* source;PendingInputPacket* packet;PendingInputPacket* cancellation;uint index,promise;bool clear,published;}
fn uint pending_input_reservations(App* app) @private
{return app.window_lifecycle ? app.window_lifecycle.pending_reserved:0;}
fn void release_pending_promise(PendingInputSource* source) @private
{
    if(!source || !source.promise)return;
    WindowLifecycleState* state=source.app.window_lifecycle;
    state.promised_notices[source.promise-1]=false;state.pending_reserved--;
    mem::free(source.cancellation);source.cancellation=null;source.promise=0;
}
fn void pending_listener_cancelled(App* app,WindowRoute route) @private
{
    if(!app.window_lifecycle || has_window_notice_listener(app,route,WindowNoticeKind.PENDING_INPUT))return;
    foreach(source:app.window_lifecycle.pending_sources)
        if(source && same_window_route(source.route,route))
        {
            release_pending_promise(source);
            if(!source.closing)
            {
                foreach(&entry:app.window_lifecycle.pending_sources)if(*entry==source){*entry=null;break;}
                source.tree.state.pending_input_source=null;mem::free(source);
            }
            return;
        }
}
fn void? pending_notice_room(App* app,uint count) @private
{
    WindowLifecycleState* state=lifecycle_state(app);
    effect_room(app,count)!;
    if(count>LIFECYCLE_LIMIT-state.notice_count-state.pending_reserved)return CAPACITY~;
    if((ulong)state.pending_reserved>ulong::max-state.serial || (ulong)count>ulong::max-state.serial-state.pending_reserved)return GENERATION_EXHAUSTED~;
}
fn uint pending_free_notice(WindowLifecycleState* state,uint excluded=LIFECYCLE_LIMIT) @private
{
    foreach(i,ready:state.ready_notices)if(!ready && !state.promised_notices[i] && i!=excluded)return (uint)i;
    return LIFECYCLE_LIMIT;
}
fn PendingInputSource*? bind_pending_input(App* app,ui::windows::AnyWindowHandle window) @private
{
    ui::windows::Record* record=ui::windows::access(window,app)!;
    if(record.tree.state.pending_input_source)return record.tree.state.pending_input_source;
    WindowLifecycleState* state=lifecycle_state(app);uint free=LIFECYCLE_LIMIT;
    foreach(i,source:state.pending_sources)if(!source){free=(uint)i;break;}
    if(free==LIFECYCLE_LIMIT)return CAPACITY~;
    PendingInputSource* source=mem::new(PendingInputSource);
    source.app=app;source.tree=&record.tree;source.route=ui::windows::window_route(window);
    state.pending_sources[free]=source;record.tree.state.pending_input_source=source;return source;
}
// Registration during an existing prefix reserves its future cancellation,
// without fabricating an initial change notification.
fn void? prepare_pending_subscription(PendingInputSource* source,ulong now) @private
{
    if(source.promise || !source.tree.state.chords.resolver.buffered.count)return;
    input::bindings::PendingInputSnapshot* value=mem::new(input::bindings::PendingInputSnapshot);defer mem::free(value);
    source.tree.state.chords.resolver.pending_input(now,value)!;
    pending_notice_room(source.app,1)!;WindowLifecycleState* state=source.app.window_lifecycle;
    uint index=pending_free_notice(state);if(index==LIFECYCLE_LIMIT)return CAPACITY~;
    source.cancellation=mem::new(PendingInputPacket);source.promise=index+1;
    state.promised_notices[index]=true;state.pending_reserved++;
}
fn bool same_pending_value(input::bindings::PendingInputSnapshot* a,input::bindings::PendingInputSnapshot* b) @private
{
    if(a.count!=b.count || a.duration_ms!=b.duration_ms || a.has_timeout!=b.has_timeout || a.paused!=b.paused)return false;
    for(uint i=0;i<a.count;i++)
    {
        input::keystroke::Keystroke* x=&a.keystrokes[i];input::keystroke::Keystroke* y=&b.keystrokes[i];
        if(x.modifiers!=y.modifiers || x.key.value()!!!=y.key.value()!! || x.input.value()!!!=y.input.value()!!)return false;
    }
    return true;
}
fn void cancel_pending_plan(PendingInputPlan* plan) @private
{if(!plan.published){mem::free(plan.packet);mem::free(plan.cancellation);}*plan={};}
fn PendingInputPlan? prepare_pending_change(PendingInputSource* source,input::bindings::Resolver* before,input::bindings::Resolver* after,ulong now) @private
{
    PendingInputPlan plan;
    if(!source || !has_window_notice_listener(source.app,source.route,WindowNoticeKind.PENDING_INPUT))return plan;
    if(!after.buffered.count){if(source.promise){plan.source=source;plan.clear=true;}return plan;}
    input::bindings::PendingInputSnapshot* previous=mem::new(input::bindings::PendingInputSnapshot);defer mem::free(previous);
    PendingInputPacket* packet=mem::new(PendingInputPacket);defer catch mem::free(packet);
    before.pending_input(now,previous)!;after.pending_input(now,&packet.value)!;
    if(same_pending_value(previous,&packet.value)){mem::free(packet);return plan;}
    uint needed=source.promise?1u:2u;pending_notice_room(source.app,needed)!;
    WindowLifecycleState* state=source.app.window_lifecycle;
    plan.source=source;plan.packet=packet;plan.index=pending_free_notice(state);
    if(!source.promise)
    {plan.promise=pending_free_notice(state,plan.index)+1;plan.cancellation=mem::new(PendingInputPacket);}
    return plan;
}
fn void queue_pending_packet(PendingInputSource* source,uint index,PendingInputPacket* packet) @private
{
    App* app=source.app;WindowLifecycleState* state=app.window_lifecycle;
    state.notices[index]={.route=source.route,.kind=WindowNoticeKind.PENDING_INPUT,.serial=++state.serial,.observer_cutoff=app.observer_order,.pending=packet};
    state.ready_notices[index]=true;state.notice_count++;state.pending_packets++;
    app.effects[app.effect_count++]={EffectKind.WINDOW_LIFECYCLE,index};app.dirty=true;
}
fn void cancel_pending_input(PendingInputSource* source) @private
{
    if(!source || !source.promise)return;
    WindowLifecycleState* state=source.app.window_lifecycle;uint index=source.promise-1;PendingInputPacket* packet=source.cancellation;
    state.promised_notices[index]=false;state.pending_reserved--;source.promise=0;source.cancellation=null;
    queue_pending_packet(source,index,packet);
}
fn void publish_pending_change(PendingInputPlan* plan) @private
{
    if(!plan.source){plan.published=true;return;}
    if(plan.clear){cancel_pending_input(plan.source);plan.published=true;return;}
    WindowLifecycleState* state=plan.source.app.window_lifecycle;
    if(plan.promise)
    {
        plan.source.promise=plan.promise;plan.source.cancellation=plan.cancellation;
        state.promised_notices[plan.promise-1]=true;state.pending_reserved++;
    }
    queue_pending_packet(plan.source,plan.index,plan.packet);plan.published=true;
}
fn void retire_pending_packets(App* app,WindowRoute route) @private
{
    if(!app.window_lifecycle)return;WindowLifecycleState* state=app.window_lifecycle;bool[LIFECYCLE_LIMIT] removed;
    foreach(i,ready:state.ready_notices)
    {
        if(!ready || state.notices[i].kind!=WindowNoticeKind.PENDING_INPUT || !same_window_route(state.notices[i].route,route))continue;
        drop_window_notice(app,&state.notices[i]);state.ready_notices[i]=false;state.notice_count--;removed[i]=true;
    }
    uint count;foreach(effect:app.effects[:app.effect_count])if(effect.kind!=EffectKind.WINDOW_LIFECYCLE || !removed[effect.index])app.effects[count++]=effect;app.effect_count=count;
}
fn void close_pending_source(PendingInputSource* source) @private
{
    if(!source)return;App* app=source.app;source.closing=true;
    for(uint i=0;i<LIMIT;i++)if(app.observers[i].state && app.observers[i].kind==EffectKind.WINDOW_LIFECYCLE && app.observers[i].lifecycle_kind==WindowNoticeKind.PENDING_INPUT && same_window_route(app.observers[i].lifecycle_route,source.route))cancel_slot(app,i);
    release_pending_promise(source);retire_pending_packets(app,source.route);
    foreach(&entry:app.window_lifecycle.pending_sources)if(*entry==source){*entry=null;break;}
    source.tree.state.pending_input_source=null;mem::free(source);
}
