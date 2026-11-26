module gpui;
fn uint release_subject_index(App* app,EntityId entity) @private
{
    if(!app.window_lifecycle)return LIFECYCLE_LIMIT;
    foreach(i,slot : app.window_lifecycle.subjects)if(slot.phase!=ReleasePhase.EMPTY && slot.entity.equals(entity))return (uint)i;
    return LIFECYCLE_LIMIT;
}
fn ReleaseAdmission? reserve_release_subject(App* app,EntityId entity,typeid value_type) @private
{
    validate_app(app)!;if(app.global_mutating)return GLOBAL_BUSY~;
    WindowLifecycleState* state=lifecycle_state(app);uint found=release_subject_index(app,entity);
    if(found!=LIFECYCLE_LIMIT)
    {
        ReleaseSubject* slot=&state.subjects[found];
        if(slot.phase!=ReleasePhase.LIVE || slot.value_type!=value_type)return STALE_CONTEXT~;
        return {app,app.identity,slot.generation,found+1,false};
    }
    effect_room(app)!;bool exhausted=false;
    foreach(i,&slot : state.subjects)
    {
        if(slot.phase!=ReleasePhase.EMPTY)continue;
        if(slot.generation==ulong::max){exhausted=true;continue;}
        slot.generation++;slot.entity=entity;slot.value_type=value_type;slot.phase=ReleasePhase.HELD;state.reserved++;
        return {app,app.identity,slot.generation,(uint)i+1,true};
    }
    return exhausted ? GENERATION_EXHAUSTED~ : CAPACITY~;
}
fn void cancel_release_admission(ReleaseAdmission* admission) @private
{
    if(!admission.slot)return;
    if(admission.fresh)
    {
        ReleaseSubject* slot=&admission.app.window_lifecycle.subjects[admission.slot-1];
        if(slot.phase==ReleasePhase.HELD && slot.generation==admission.generation)
        {slot.phase=ReleasePhase.EMPTY;admission.app.window_lifecycle.reserved--;}
    }
    *admission={};
}
fn void commit_release_admission(ReleaseAdmission* admission,void* box,void* value,bool* present,AdoptDying adopt,DropFn drop) @private
{
    ReleaseSubject* slot=&admission.app.window_lifecycle.subjects[admission.slot-1];
    if(admission.fresh){slot.box=box;slot.value=value;slot.present=present;slot.adopt=adopt;slot.drop=drop;slot.phase=ReleasePhase.LIVE;}
    slot.listeners++;*admission={};
}
fn void release_listener_cancelled(App* app,EntityId entity) @private
{
    uint index=release_subject_index(app,entity);if(index==LIFECYCLE_LIMIT)return;
    ReleaseSubject* slot=&app.window_lifecycle.subjects[index];
    if(slot.listeners)slot.listeners--;
    if(slot.listeners || slot.phase!=ReleasePhase.LIVE)return;
    ReleaseSubject owned=*slot;ulong generation=slot.generation;*slot={.generation=generation};app.window_lifecycle.reserved--;
    owned.drop(owned.box);
}
fn bool publish_dying_entity(App* app,EntityId entity,typeid value_type,void* source,bool ready) @private
{
    uint index=release_subject_index(app,entity);if(index==LIFECYCLE_LIMIT)return false;
    if(!ready)
    {
        for(uint i=0;i<LIMIT;i++)if(app.observers[i].state && app.observers[i].kind==EffectKind.RELEASED && app.observers[i].subject.equals(entity))cancel_slot(app,i);
        return false;
    }
    ReleaseSubject* slot=&app.window_lifecycle.subjects[index];
    if(slot.phase!=ReleasePhase.LIVE || slot.value_type!=value_type)return false;
    // Publication consumes the previously reserved effect. No allocation,
    // clone, callback or fallible admission occurs after identity retirement.
    slot.adopt(slot.box,source);slot.phase=ReleasePhase.QUEUED;
    app.window_lifecycle.reserved--;app.window_lifecycle.release_count++;
    app.effects[app.effect_count++]={EffectKind.RELEASED,index};app.dirty=true;return true;
}
fn void take_release_batch(App* app,ReleaseSubject* batch) @private
{
    if(!app.window_lifecycle)return;
    foreach(i,&slot : app.window_lifecycle.subjects)
    {
        if(slot.phase!=ReleasePhase.QUEUED)continue;
        batch[i]=*slot;ulong generation=slot.generation;*slot={.generation=generation};
    }
    app.window_lifecycle.release_count=0;
}
fn void drop_release_subject(App* app,ReleaseSubject* subject) @private
{
    if(!subject.box)return;ReleaseSubject owned=*subject;*subject={};
    bool mutating=app.global_mutating;app.global_mutating=true;defer app.global_mutating=mutating;owned.drop(owned.box);
}
fn void drop_release_batch(App* app,ReleaseSubject* batch) @private
{for(uint i=0;i<LIFECYCLE_LIMIT;i++)drop_release_subject(app,&batch[i]);}
fn uint? deliver_released(App* app,ReleaseSubject* subject) @private
{
    defer drop_release_subject(app,subject);
    uint[LIMIT] order;ulong[LIMIT] generations;uint count=0;
    foreach(i,slot : app.observers)
    {
        if(!slot.state || !slot.active || slot.kind!=EffectKind.RELEASED || !slot.subject.equals(subject.entity))continue;
        uint at=count;while(at && app.observers[order[at-1]].order>slot.order){order[at]=order[at-1];at--;}
        order[at]=(uint)i;generations[i]=slot.generation;count++;
    }
    uint delivered=0;fault first;
    foreach(index : order[:count])
    {
        ObserverSlot* slot=&app.observers[index];
        if(!slot.state || !slot.active || slot.generation!=generations[index])continue;
        ScopeToken? token=begin_scope(app,subject.entity,true);
        if(catch error=token){if(!first)first=error;cancel_slot(app,index);continue;}
        DyingScope dying={app.window_lifecycle.dying,token,subject.entity,subject.value_type,subject.value,subject.present};
        app.window_lifecycle.dying=&dying;slot.running=true;
        if(catch error=slot.release_deliver(slot.state,app,token))if(!first)first=error;
        slot.running=false;app.window_lifecycle.dying=dying.previous;end_scope(token);cancel_slot(app,index);delivered++;
    }
    if(first)return first~;return delivered;
}
fn void? App.discard_releases(&self)
{
    validate_app(self)!;if(self.global_mutating)return GLOBAL_BUSY~;
    if(self.flushing)return REENTRANT_FLUSH~;
    if(self.active_scopes)return BORROW_CONFLICT~;
    validate_effects(self)!;
    ReleaseSubject[LIFECYCLE_LIMIT] batch;take_release_batch(self,&batch[0]);
    uint remaining=0;foreach(effect : self.effects[:self.effect_count])if(effect.kind!=EffectKind.RELEASED)self.effects[remaining++]=effect;
    self.effect_count=remaining;
    for(uint i=0;i<LIMIT;i++)if(self.observers[i].state && self.observers[i].kind==EffectKind.RELEASED)
    {
        foreach(subject : batch)if(subject.box && self.observers[i].subject.equals(subject.entity)){cancel_slot(self,i);break;}
    }
    drop_release_batch(self,&batch[0]);
}
