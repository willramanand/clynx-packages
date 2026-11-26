// Typed payload bridge over the existing native Window key consumer. Selected
// current-map rematch / accepted-action observation contracts: pinned Zed
// f0d896f2c18a543335eb155f729d36b624695591 window.rs, Apache-2.0.
module ui::windows;
import gpui,gpui::action_transport,input::typed_bindings,input::bindings,ui::elements @public;
alias typed=module input::typed_bindings;
fn void retire_typed_keys(Record* record) @private
{if(record.typed_keymap){record.typed_keymap.release()!!;mem::free(record.typed_keymap);record.typed_keymap=null;}record.typed_named_source=null;record.typed_named_identity=0;}
fn void retire_typed_key_context(void* context) @private {retire_typed_keys((Record*)context);}
fn void close_typed_keys(KeyDispatchState* work) @private
{
    finalize_rematch_packets(work);
    if(!work.typed_map)return;
    Record* record=work.record;
    // Before a non-due expiry the resolver still owns the old routing capture.
    // Preserve its corresponding payload pins until actual rematch/cancellation.
    if(record.tree.state.chords.resolver.buffered.count && record.tree.state.chords.resolver.captured.same(&work.map))
    {retire_typed_keys(record);record.typed_keymap=work.typed_map;record.typed_named_source=work.typed_named;record.typed_named_identity=work.named_identity;work.typed_map=null;}
    if(!record.tree.state.chords.resolver.buffered.count)retire_typed_keys(record);
    if(work.typed_map){work.typed_map.release()!!;mem::free(work.typed_map);work.typed_map=null;}
}
fn void? typed_command(KeyDispatchState* work,elements::KeyMatch match) @private
{
    uint slot=(uint)match.action;
    if(!slot || slot>input::bindings::LIMIT)return input::bindings::INVALID_MAP~;
    if(work.command_action.app)work.command_action.release()!!;
    typed::Value value=work.typed_map.values[slot-1];value.validate()!;
    if(value.kind==typed::ValueKind.TYPED)
    {
        work.command_action=action_transport::pin(value.typed)!;
        work.route=work.record.tree.typed_action_route(value.typed.concrete_type()!,match.origin)!;
        if(work.route.count && !work.record.typed_action_consumer)return MISSING_ACTION_CONSUMER~;
    }
    else {work.route=work.record.tree.action_route(value.legacy,match.origin)!;}
}

fn void finalize_rematch_packets(KeyDispatchState* work) @private
{
    elements::ChordState* pending=&work.record.tree.state.chords;uint count;
    foreach(packet:pending.packets[:pending.count])
    {
        if(packet.retired_group)
        {
            if(work.accepted_groups&(1u<<packet.retired_group))continue;
            packet.retired_group=0;packet.replay=true;packet.stroke_index=uint::max;
        }
        pending.packets[count++]=packet;
    }
    pending.count=count;
}

// Opt-in current-map rematch. Native input, releases, repeats, default tokens and
// pending notices remain in the original tree engine. This adapter only rebuilds
// old lookup state, then returns its already-buffered packets before fresh input.
module ui::elements;
import input,input::bindings,gpui;
struct RematchGroup @private {bindings::Delivery delivery;uint first,count;}
struct RematchGroups @private {RematchGroup[bindings::SEQUENCE_LIMIT+2] storage;uint count,consumed;}
fn void append_rematch_delivery(RematchGroups* groups,bindings::Resolution* deliveries) @private
{
    foreach(delivery:deliveries.storage[:deliveries.count])
    {
        uint count=delivery.kind==bindings::DeliveryKind.COMMAND ? delivery.command.keys.count : 1;
        groups.storage[groups.count++]={delivery,groups.consumed,count};groups.consumed+=count;
    }
}
fn void rematch_packets(ChordResult* result,Tree* tree,State* state,bindings::Keymap* map,ChordState* prior,RematchGroups* groups,uint stop=uint::max) @private
{
    bool[bindings::SEQUENCE_LIMIT+2] emitted;
    foreach(index,packet:prior.packets[:prior.count])
    {
        if(index>=stop)break;
        if(packet.replay){result.storage[result.count++]={.kind=ChordKind.INPUT,.key=packet.key};continue;}
        if(packet.stroke_index>=groups.consumed)continue;
        foreach(i,group:groups.storage[:groups.count])
        {
            if(packet.stroke_index<group.first || packet.stroke_index>=group.first+group.count)continue;
            bool command=group.delivery.kind==bindings::DeliveryKind.COMMAND;
            if(command && !emitted[i])
            {
                result.storage[result.count++]={.kind=ChordKind.COMMAND,
                    .command=chord_match(tree,state,map,prior.origin,group.delivery.command,prior.paired_mask>>group.first),
                    .has_fallback=true,.command_group=(uint)i+1};emitted[i]=true;
            }
            // Every packet keeps its original ordinal; acceptance determines
            // replay even for releases after a different command's first key.
            result.storage[result.count++]={.kind=ChordKind.INPUT,.key=packet.key,
                .command_group=command?(uint)i+1:0,.conditional_replay=command};
            break;
        }
    }
}
fn bool has_replay_packets(ChordState* state) @private
{foreach(packet:state.packets[:state.count])if(packet.replay)return true;return false;}
fn uint retain_rematch_packets(ChordState* candidate,ChordState* prior,RematchGroups* groups) @private
{
    uint stop=prior.count;
    if(candidate.resolver.buffered.count)
    {
        foreach(i,packet:prior.packets[:prior.count])if(!packet.replay && packet.stroke_index>=groups.consumed){stop=(uint)i;break;}
    }
    uint count;
    foreach(i,packet:prior.packets[:prior.count])
    {
        if(i<stop)continue;
        if(!packet.replay && packet.stroke_index<groups.consumed)
        {
            foreach(g,group:groups.storage[:groups.count])if(packet.stroke_index>=group.first && packet.stroke_index<group.first+group.count)
            {
                if(group.delivery.kind==bindings::DeliveryKind.COMMAND){packet.retired_group=(uint)g+1;}
                else {packet.replay=true;packet.stroke_index=uint::max;}
                break;
            }
        }
        else if(!packet.replay)packet.stroke_index-=groups.consumed;
        candidate.packets[count++]=packet;
    }
    candidate.count=count;return stop;
}
fn bool? rematch_chords(Tree* tree,bindings::Keymap* map,input::Event event,ulong now,bool expiry,ChordResult* output,bindings::ContextPath* contexts=null,bindings::ScopePath* scopes=null,bindings::NamedKeymap* source=null) @private
{
    State* state=chord_tree(tree,now)!;
    ChordState* staged=mem::new(ChordState);defer mem::free(staged);*staged=state.chords;
    (void)refresh_paused_resolver(state,&staged.resolver,now)!;ChordState* prior=staged;
    if(!prior.resolver.buffered.count || prior.resolver.captured.same(map))return false;
    ElementId origin=state.focused.slot?state.focused:state.action_root;
    bindings::ContextPath path=contexts?*contexts:tree.key_contexts(origin)!;
    // Existing focus/context retirement has priority over a map edit.
    if(scopes && (!prior.named || !prior.named_scopes.same(scopes)))return false;
    if(!origin.equals(prior.origin) || prior.resolver.contexts.count!=path.count)return false;
    foreach(i,context:path.storage[:path.count])if(prior.resolver.contexts.storage[i]!=context)return false;
    ChordResult* result=mem::new(ChordResult);defer mem::free(result);
    bool due=prior.resolver.deadline_active && !prior.resolver.paused && now>=prior.resolver.deadline;
    if(!due && (expiry || event.repeat))
    {
        if(expiry){prior.resolver.last_time=now;result.pending=true;publish_chord(state,prior,result,output,map,now)!;return true;}
        return false;
    }
    ChordState* candidate=mem::new(ChordState);defer mem::free(candidate);*candidate=*prior;
    candidate.resolver=bindings::resolver(prior.resolver.timeout_ms)!;
    RematchGroups groups;
    foreach(i,stroke:prior.resolver.buffered.storage[:prior.resolver.buffered.count])
    {
        input::Event saved={.kind=input::Kind.KEY_DOWN,.key=stroke.key,.modifiers=stroke.modifiers,
            .key_text=prior.resolver.evidence.text[i],.key_ticket=prior.resolver.evidence.tickets[i]};
        bindings::Resolution delivery=candidate.resolver.step_event(map,saved,path.storage[:path.count],0)!;
        append_rematch_delivery(&groups,&delivery);
    }
    if(source){candidate.named=true;candidate.named_map=*source;candidate.named_scopes=*scopes;}
    candidate.resolver.last_time=prior.resolver.last_time;candidate.resolver.clock_started=true;
    if(candidate.resolver.buffered.count)
    {
        if(prior.resolver.deadline_active)
        {candidate.resolver.deadline_active=true;candidate.resolver.deadline=prior.resolver.deadline;candidate.resolver.paused=prior.resolver.paused;candidate.resolver.paused_remaining_ms=prior.resolver.paused_remaining_ms;}
        else if(candidate.resolver.deadline_active)
        {if(now>ulong::max-candidate.resolver.timeout_ms)return bindings::DEADLINE_EXHAUSTED~;candidate.resolver.last_time=now;candidate.resolver.deadline=now+candidate.resolver.timeout_ms;}
        if(due)
        {
            bindings::Resolution delivery=candidate.resolver.expire(map,path.storage[:path.count],now)!;
            append_rematch_delivery(&groups,&delivery);
        }
    }
    uint stop=retain_rematch_packets(candidate,prior,&groups);
    rematch_packets(result,tree,state,map,prior,&groups,stop);
    uint consumed=groups.consumed;candidate.paired_mask=prior.paired_mask>>consumed;
    for(uint i=0;i<bindings::SEQUENCE_LIMIT;i++)candidate.released[i]=i+consumed<bindings::SEQUENCE_LIMIT ? prior.released[i+consumed] : false;
    if(!candidate.resolver.buffered.count)clear_chord_packets(candidate);
    result.pending=candidate.resolver.buffered.count!=0;
    result.retry=!expiry && result.count!=0;result.consumed=result.count!=0 || result.pending;
    publish_chord(state,candidate,result,output,map,now)!;
    return expiry || result.count!=0;
}
