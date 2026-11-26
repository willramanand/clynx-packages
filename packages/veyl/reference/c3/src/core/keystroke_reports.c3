// Selected GPUI App.observe_keystrokes/window completion, Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Bounded deferred C3 packets; report reservations precede observable work.
module gpui;
import input,input::bindings,ui::windows @public;
const KEY_REPORT_LIMIT=input::CAPACITY+1;
alias KeyReportPreflight @private=fn void?(void* state);
struct KeyReportPacket @private
{WindowRoute route;ui::windows::KeystrokeSnapshot value;ActionOwner action;ulong serial,cutoff;bool retired;}
struct KeyReportSlot @private {KeyReportPacket* packet;bool ready,reserved;}
struct KeyReportBatch @private
{App* app;void* context;KeyReportPreflight preflight;uint[KEY_REPORT_LIMIT] indices;uint budget,count,used;bool allocated;}
struct KeyReportState @private
{
    KeyReportSlot[KEY_REPORT_LIMIT] slots;KeyReportBatch*[LIMIT] batches;
    uint queued,reserved,live;ulong serial;KeyReportPacket** inflight;KeyReportPacket* current;
    ulong intercept_serial;KeyInterceptFrame* intercept;
}
struct KeyReportToken @private {App* app;ulong identity,serial;}
alias KeyReportDeliver @private=fn void?(void* capture,App* app,KeyReportToken token);
fn KeyReportState* key_reports(App* app) @private
{WindowLifecycleState* state=lifecycle_state(app);if(!state.keys)state.keys=mem::new(KeyReportState);return state.keys;}
fn uint key_report_reservations(App* app) @private
{return app.window_lifecycle && app.window_lifecycle.keys ? app.window_lifecycle.keys.reserved:0;}
fn bool has_key_report_listeners(App* app) @private
{foreach(slot:app.observers)if(slot.state && slot.active && slot.kind==EffectKind.KEYSTROKE)return true;return false;}
fn void? key_report_room(App* app,uint count) @private
{
    KeyReportState* state=key_reports(app);effect_room(app,count)!;
    if(state.live>KEY_REPORT_LIMIT || count>KEY_REPORT_LIMIT-state.live)return CAPACITY~;
    if((ulong)state.reserved>ulong::max-state.serial || (ulong)count>ulong::max-state.serial-state.reserved)return GENERATION_EXHAUSTED~;
}
fn void allocate_key_report_batch(KeyReportBatch* batch) @private
{
    if(batch.allocated)return;KeyReportState* state=key_reports(batch.app);
    for(uint i=0;i<KEY_REPORT_LIMIT && batch.count<batch.budget;i++)
    {
        KeyReportSlot* slot=&state.slots[i];if(slot.packet || slot.ready || slot.reserved)continue;
        slot.packet=mem::new(KeyReportPacket);slot.reserved=true;
        batch.indices[batch.count++]=i;state.reserved++;state.live++;
    }
    batch.allocated=true;
}
fn void release_key_report_reservations(KeyReportBatch* batch) @private
{
    if(!batch.app || !batch.allocated)return;KeyReportState* state=key_reports(batch.app);
    for(uint i=batch.used;i<batch.count;i++)
    {
        KeyReportSlot* slot=&state.slots[batch.indices[i]];mem::free(slot.packet);*slot={};state.reserved--;state.live--;
    }
    batch.count=0;batch.used=0;batch.allocated=false;
}
fn void? prepare_key_report_registration(App* app) @private
{
    KeyReportState* state=key_reports(app);uint count;
    foreach(batch:state.batches)if(batch && !batch.allocated && batch.budget)
    {batch.preflight(batch.context)!;if(batch.budget>KEY_REPORT_LIMIT-count)return CAPACITY~;count+=batch.budget;}
    key_report_room(app,count)!;
    foreach(batch:state.batches)if(batch && !batch.allocated)allocate_key_report_batch(batch);
}
fn void cancel_key_report_registration(App* app) @private
{
    if(has_key_report_listeners(app) || !app.window_lifecycle || !app.window_lifecycle.keys)return;
    foreach(batch:app.window_lifecycle.keys.batches)if(batch)release_key_report_reservations(batch);
}
fn void? begin_key_report_batch(App* app,KeyReportBatch* batch,uint bound,void* context,KeyReportPreflight preflight) @private
{
    if(!batch || bound>KEY_REPORT_LIMIT || !preflight)return INVALID_EFFECT~;
    KeyReportState* state=key_reports(app);uint free=LIMIT;
    foreach(i,value:state.batches)if(!value){free=(uint)i;break;}
    if(free==LIMIT)return CAPACITY~;
    *batch={.app=app,.context=context,.preflight=preflight,.budget=bound};
    if(has_key_report_listeners(app) && bound)
    {preflight(context)!;key_report_room(app,bound)!;allocate_key_report_batch(batch);}
    state.batches[free]=batch;
}
fn void end_key_report_batch(KeyReportBatch* batch) @private
{
    if(!batch.app)return;KeyReportState* state=key_reports(batch.app);
    release_key_report_reservations(batch);
    foreach(&value:state.batches)if(*value==batch){*value=null;break;}
    *batch={};
}
fn void publish_key_report(KeyReportBatch* batch,WindowRoute route,ui::windows::KeystrokeInfo info,input::bindings::ScopePath* contexts,ActionOwner* owned_action=null) @private
{
    if(!batch.budget)return;batch.budget--;
    if(!has_key_report_listeners(batch.app))return;
    KeyReportState* state=key_reports(batch.app);uint index=batch.indices[batch.used++];KeyReportSlot* slot=&state.slots[index];
    slot.packet.route=route;slot.packet.value.info=info;slot.packet.value.contexts=*contexts;slot.packet.serial=++state.serial;slot.packet.cutoff=batch.app.observer_order;
    if(owned_action)slot.packet.action=owned_action.take();
    slot.reserved=false;slot.ready=true;state.reserved--;state.queued++;
    batch.app.effects[batch.app.effect_count++]={EffectKind.KEYSTROKE,index};batch.app.dirty=true;
}
fn void drop_key_report_packet(App* app,KeyReportPacket* packet) @private
{if(packet){if(packet.action.app)packet.action.release()!!;mem::free(packet);app.window_lifecycle.keys.live--;}}
fn void take_key_report_batch(App* app,KeyReportPacket** output) @private
{
    if(!app.window_lifecycle || !app.window_lifecycle.keys)return;KeyReportState* state=app.window_lifecycle.keys;
    foreach(i,&slot:state.slots)if(slot.ready){output[i]=slot.packet;*slot={};}
    state.queued=0;state.inflight=output;
}
fn void drop_key_report_batch(App* app,KeyReportPacket** batch) @private
{
    if(!app.window_lifecycle || !app.window_lifecycle.keys)return;
    for(uint i=0;i<KEY_REPORT_LIMIT;i++){drop_key_report_packet(app,batch[i]);batch[i]=null;}
    app.window_lifecycle.keys.inflight=null;app.window_lifecycle.keys.current=null;
}
fn uint? deliver_key_report(App* app,KeyReportPacket* packet) @private
{
    if(!packet || packet.retired)return 0;KeyReportState* state=app.window_lifecycle.keys;
    state.current=packet;defer state.current=null;
    uint[LIMIT] order;ulong[LIMIT] generations;uint count;
    foreach(i,slot:app.observers)
    {
        if(!slot.state || !slot.active || slot.kind!=EffectKind.KEYSTROKE || slot.order>packet.cutoff)continue;
        uint at=count;while(at && app.observers[order[at-1]].order>slot.order){order[at]=order[at-1];at--;}
        order[at]=(uint)i;generations[i]=slot.generation;count++;
    }
    fault first;uint delivered;
    foreach(index:order[:count])
    {
        if(packet.retired)break;ObserverSlot* slot=&app.observers[index];if(!slot.state || !slot.active || slot.generation!=generations[index])continue;
        slot.running=true;if(catch error=slot.key_deliver(slot.state,app,{app,app.identity,packet.serial}))if(!first)first=error;
        slot.running=false;if(!slot.active)cancel_slot(app,index);delivered++;
    }
    if(first)return first~;return delivered;
}
fn KeyReportPacket*? key_report_packet(KeyReportToken token) @private
{
    validate_app(token.app)!;
    if(token.app.identity!=token.identity || !token.app.window_lifecycle || !token.app.window_lifecycle.keys)return STALE_EVENT~;
    KeyReportPacket* packet=token.app.window_lifecycle.keys.current;
    if(!token.app.flushing || !packet || packet.retired || packet.serial!=token.serial)return STALE_EVENT~;
    return packet;
}
fn void retire_key_reports(App* app,WindowRoute route) @private
{
    if(!app.window_lifecycle || !app.window_lifecycle.keys)return;KeyReportState* state=app.window_lifecycle.keys;bool[KEY_REPORT_LIMIT] removed;
    foreach(i,&slot:state.slots)if(slot.ready && same_window_route(slot.packet.route,route))
    {drop_key_report_packet(app,slot.packet);*slot={};state.queued--;removed[i]=true;}
    uint count;foreach(effect:app.effects[:app.effect_count])if(effect.kind!=EffectKind.KEYSTROKE || !removed[effect.index])app.effects[count++]=effect;app.effect_count=count;
    if(state.inflight)for(uint i=0;i<KEY_REPORT_LIMIT;i++)if(state.inflight[i] && same_window_route(state.inflight[i].route,route))state.inflight[i].retired=true;
}
fn void? validate_key_reports(App* app) @private
{
    if(!app.window_lifecycle || !app.window_lifecycle.keys)return;KeyReportState* state=app.window_lifecycle.keys;
    uint queued,reserved,live;bool[KEY_REPORT_LIMIT] held;
    foreach(batch:state.batches)if(batch)
    {
        if(batch.app!=app || !batch.preflight || batch.used>batch.count || batch.count>KEY_REPORT_LIMIT)return INVALID_EFFECT~;
        if(batch.allocated)for(uint i=batch.used;i<batch.count;i++){uint index=batch.indices[i];if(index>=KEY_REPORT_LIMIT || held[index])return INVALID_EFFECT~;held[index]=true;}
    }
    foreach(i,slot:state.slots)
    {
        if(slot.ready){if(!slot.packet || slot.reserved || !slot.packet.serial || !slot.packet.value.info.keystroke.valid() || !slot.packet.value.contexts.valid())return INVALID_EFFECT~;queued++;live++;}
        else if(slot.reserved){if(!slot.packet || !held[i])return INVALID_EFFECT~;reserved++;live++;}
        else if(slot.packet || held[i])return INVALID_EFFECT~;
    }
    if(state.inflight)for(uint i=0;i<KEY_REPORT_LIMIT;i++)if(state.inflight[i])live++;
    if(queued!=state.queued || reserved!=state.reserved || live!=state.live || live>KEY_REPORT_LIMIT)return INVALID_EFFECT~;
}
fn void? App.discard_keystrokes(&self)
{
    validate_app(self)!;if(self.global_mutating)return GLOBAL_BUSY~;if(self.flushing)return REENTRANT_FLUSH~;if(self.active_scopes)return BORROW_CONFLICT~;
    validate_effects(self)!;
    if(self.window_lifecycle && self.window_lifecycle.keys)
    {
        KeyReportState* state=self.window_lifecycle.keys;
        foreach(batch:state.batches)if(batch)return BORROW_CONFLICT~;
        foreach(&slot:state.slots)if(slot.ready){drop_key_report_packet(self,slot.packet);*slot={};}
        state.queued=0;
    }
    uint count;foreach(effect:self.effects[:self.effect_count])if(effect.kind!=EffectKind.KEYSTROKE)self.effects[count++]=effect;self.effect_count=count;
}
fn void close_key_reports(App* app) @private
{
    if(!app.window_lifecycle || !app.window_lifecycle.keys)return;
    foreach(slot:app.window_lifecycle.keys.slots)if(slot.packet)drop_key_report_packet(app,slot.packet);
    mem::free(app.window_lifecycle.keys);app.window_lifecycle.keys=null;
}
