module gpui;
fn bool has_window_notice_listener(App* app,WindowRoute route,WindowNoticeKind kind) @private
{foreach(slot : app.observers)if(slot.state && slot.active && slot.kind==EffectKind.WINDOW_LIFECYCLE && slot.lifecycle_kind==kind && same_window_route(slot.lifecycle_route,route))return true;return false;}
fn WindowNoticePlan? prepare_window_notices(App* app,WindowRoute route,bool activation,float x,float y,float width,float height,float scale,bool active) @private
{
    validate_app(app)!;WindowNoticePlan plan;
    if(activation && has_window_notice_listener(app,route,WindowNoticeKind.ACTIVATION))plan.notices[plan.count++]={.route=route,.kind=WindowNoticeKind.ACTIVATION,.x=x,.y=y,.width=width,.height=height,.scale=scale,.active=active};
    if(has_window_notice_listener(app,route,WindowNoticeKind.BOUNDS))plan.notices[plan.count++]={.route=route,.kind=WindowNoticeKind.BOUNDS,.x=x,.y=y,.width=width,.height=height,.scale=scale,.active=active};
    if(!plan.count)return plan;
    effect_room(app,plan.count)!;WindowLifecycleState* state=lifecycle_state(app);
    if(plan.count>LIFECYCLE_LIMIT-state.notice_count-state.pending_reserved)return CAPACITY~;
    if((ulong)state.pending_reserved>ulong::max-state.serial || (ulong)plan.count>ulong::max-state.serial-state.pending_reserved)return GENERATION_EXHAUSTED~;
    uint free=0;foreach(i,ready : state.ready_notices)if(!ready && !state.promised_notices[i]){plan.indices[free++]=(uint)i;if(free==plan.count)break;}
    if(free!=plan.count)return CAPACITY~;
    return plan;
}
fn void publish_window_notices(App* app,WindowNoticePlan plan) @private
{
    if(!plan.count)return;WindowLifecycleState* state=app.window_lifecycle;
    for(uint i=0;i<plan.count;i++)
    {
        uint index=plan.indices[i];WindowNotice notice=plan.notices[i];notice.serial=++state.serial;notice.observer_cutoff=app.observer_order;
        state.notices[index]=notice;state.ready_notices[index]=true;state.notice_count++;
        app.effects[app.effect_count++]={EffectKind.WINDOW_LIFECYCLE,index};app.dirty=true;
    }
}
fn void take_window_notice_batch(App* app,WindowNotice* batch) @private
{
    if(!app.window_lifecycle)return;
    foreach(i,ready : app.window_lifecycle.ready_notices)if(ready){batch[i]=app.window_lifecycle.notices[i];app.window_lifecycle.notices[i]={};}
    app.window_lifecycle.ready_notices={};app.window_lifecycle.notice_count=0;
}
fn uint? deliver_window_notice(App* app,WindowNotice notice) @private
{
    uint[LIMIT] order;ulong[LIMIT] generations;uint count=0;
    foreach(i,slot : app.observers)
    {
        if(!slot.state || !slot.active || slot.kind!=EffectKind.WINDOW_LIFECYCLE || slot.order>notice.observer_cutoff || slot.lifecycle_kind!=notice.kind || !same_window_route(slot.lifecycle_route,notice.route))continue;
        uint at=count;while(at && app.observers[order[at-1]].order>slot.order){order[at]=order[at-1];at--;}
        order[at]=(uint)i;generations[i]=slot.generation;count++;
    }
    fault first;uint delivered=0;
    foreach(index : order[:count])
    {
        ObserverSlot* slot=&app.observers[index];if(!slot.state || !slot.active || slot.generation!=generations[index])continue;
        slot.running=true;if(catch error=slot.window_deliver(slot.state,app,notice))if(!first)first=error;
        slot.running=false;if(!slot.active)cancel_slot(app,index);delivered++;
    }
    if(first)return first~;return delivered;
}
fn void retire_window_lifecycle(App* app,WindowRoute route) @private
{for(uint i=0;i<LIMIT;i++)if(app.observers[i].state && app.observers[i].kind==EffectKind.WINDOW_LIFECYCLE && same_window_route(app.observers[i].lifecycle_route,route))cancel_slot(app,i);retire_window_tasks(app,route);retire_window_property_packets(app,route);retire_pending_packets(app,route);retire_key_reports(app,route);}
fn void? App.discard_window_notices(&self)
{
    validate_app(self)!;if(self.global_mutating)return GLOBAL_BUSY~;
    if(self.flushing)return REENTRANT_FLUSH~;if(self.active_scopes)return BORROW_CONFLICT~;
    validate_effects(self)!;
    if(self.window_lifecycle){drop_window_notice_batch(self,&self.window_lifecycle.notices[0]);self.window_lifecycle.ready_notices={};self.window_lifecycle.notice_count=0;}
    uint remaining=0;foreach(effect : self.effects[:self.effect_count])if(effect.kind!=EffectKind.WINDOW_LIFECYCLE)self.effects[remaining++]=effect;
    self.effect_count=remaining;
}
fn void? validate_lifecycle(App* app) @private
{
    if(!app.window_lifecycle)return;
    WindowLifecycleState* state=app.window_lifecycle;uint reserved=0;uint released=0;uint notices=0;
    foreach(slot : state.subjects)
    {
        if(slot.phase==ReleasePhase.HELD){reserved++;continue;}
        if(slot.phase==ReleasePhase.EMPTY)continue;
        if(!slot.box || !slot.value || !slot.present || !slot.drop || !slot.adopt || !slot.generation || !slot.entity.store)return INVALID_EFFECT~;
        if(slot.phase==ReleasePhase.LIVE){reserved++;if(!slot.listeners)return INVALID_EFFECT~;}
        else if(slot.phase==ReleasePhase.QUEUED){released++;if(!*slot.present)return INVALID_EFFECT~;}
        else {return INVALID_EFFECT~;}
    }
    uint property_count=0;uint pending_count=0;uint promises=0;
    foreach(i,ready : state.ready_notices)if(ready)
    {
        WindowNotice* notice=&state.notices[i];if(!notice.serial || (uint)notice.kind>6 || state.promised_notices[i])return INVALID_EFFECT~;
        if(property_notice(notice.kind)){if(!notice.property || !notice.property.value.valid())return INVALID_EFFECT~;property_count++;}
        else if(notice.property)return INVALID_EFFECT~;
        if(notice.kind==WindowNoticeKind.PENDING_INPUT){if(!notice.pending || !notice.pending.value.valid())return INVALID_EFFECT~;pending_count++;}
        else if(notice.pending)return INVALID_EFFECT~;
        notices++;
    }
    if(property_count>state.property_packets || (!app.flushing && property_count!=state.property_packets))return INVALID_EFFECT~;
    bool[LIFECYCLE_LIMIT] used;
    foreach(source:state.pending_sources)if(source)
    {
        if(source.app!=app || !source.tree || !source.tree.state || source.tree.state.pending_input_source!=source)return INVALID_EFFECT~;
        if(!source.promise){if(source.cancellation)return INVALID_EFFECT~;continue;}
        if(source.promise>LIFECYCLE_LIMIT || !source.cancellation || source.cancellation.value.count || used[source.promise-1] || !state.promised_notices[source.promise-1])return INVALID_EFFECT~;
        used[source.promise-1]=true;promises++;
    }
    foreach(i,promised:state.promised_notices)if(promised!=used[i])return INVALID_EFFECT~;
    if(promises!=state.pending_reserved || pending_count>state.pending_packets || (!app.flushing && pending_count!=state.pending_packets))return INVALID_EFFECT~;
    if(state.reserved!=reserved || state.release_count!=released || state.notice_count!=notices)return INVALID_EFFECT~;
}
fn void close_lifecycle(App* app) @private
{if(app.window_lifecycle){drop_window_notice_batch(app,&app.window_lifecycle.notices[0]);close_key_reports(app);mem::free(app.window_lifecycle);app.window_lifecycle=null;}}
