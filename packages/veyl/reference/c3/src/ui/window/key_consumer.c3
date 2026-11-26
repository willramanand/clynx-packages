// Selected GPUI window.rs dispatch/replay/action behavior, Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Explicit checked C3 scopes and heap staging; no caller-authored handled report.
module ui::windows;
import gpui @public,input,input::bindings @public,input::keystroke,input::listeners,ui,ui::elements @public;
import ui::text_input,text::editing,platform::clipboard,input::typed_bindings,input::typed_bindings_transport,input::typed_named_bindings,input::typed_named_bindings_transport;
alias kb=module input::bindings;alias elements=module ui::elements;
excuse {INVALID_KEY_CONSUMER,STALE_KEY_CONTROL,KEY_CONSUMER_BUSY}
enum InputPreference : uint {CHARACTER_INPUT,KEY_BINDINGS}
enum KeyPhase : uint {INTERCEPT,ACTION,RAW}
struct KeyStep {KeyPhase phase;input::Event event;elements::ActionEntry action;bool binding,default_prevented;InputPreference preference;}
struct KeyDispatchResult {bool consumed,pending,retired;uint commands,raw_steps;}
struct KeyControl {Context window;gpui::ScopeToken model;ulong step;gpui::Subscription observer;}
enum KeyStage @private {INTERCEPT,RESOLVE,ITEM,ACTION,FALLBACK,RAW,RAW_DONE,FINISHED}
struct KeyDispatchState @private
{
    Context window;gpui::ScopeToken model;gpui::EntityId owner;Record* record;
    kb::Keymap map;kb::NamedKeymap named;bool conditional,expiry,composing;
    input::typed_bindings::Keymap* typed_map;input::typed_named_bindings::NamedKeymap* typed_named;
    ulong named_identity,named_revision;kb::ContextPath typed_contexts;gpui::ActionOwner command_action;uint fallback_start,fallback_limit,command_group,accepted_groups;
    input::Event original,raw,action_event;ulong now,step_serial;
    elements::ChordResult batch;uint item,fallback,retries;
    elements::KeyMatch match;elements::ActionRoute route;kb::Candidates candidates;uint candidate;
    kb::ScopePath scopes;elements::ElementId captured_origin,replay_origin;
    KeyStage stage,raw_resume,action_resume;KeyStep step;KeyDispatchResult result;
    bool yielding,propagate,prevented,editor_called,editor_handled,token_spent,raw_current,action_binding,raw_open;
    input::listeners::DefaultToken token;
    gpui::KeyReportBatch reports;
    kb::Keymap report_old,report_current;
    elements::ChordKey[input::CAPACITY] report_saved;uint report_saved_count;
    input::Event report_fresh;bool report_names_ready,raw_report_ready;
    InputPreference action_preference,raw_preference;
    gpui::KeyInterceptFrame interception;bool native_evidence_committed,raw_stopped;
}
fn void? preflight_key_reports(void* state) @private
{
    KeyDispatchState* work=state;if(work.report_names_ready)return;
    foreach(packet:work.report_saved[:work.report_saved_count])
    {(void)kb::received_keystroke(&work.report_old,packet.event())!;}
    if(work.report_fresh.kind==input::Kind.KEY_DOWN)(void)kb::received_keystroke(&work.report_current,work.report_fresh)!;
    work.report_names_ready=true;
}
fn void? queue_completed_key(KeyDispatchState* work,input::Event event,ui::Action action,bool current,InputPreference preference,gpui::ActionOwner typed_action={}) @private
{
    if(!gpui::has_key_report_listeners(work.window.handle.registry.app))
    {if(work.reports.budget)work.reports.budget--;return;}
    input::keystroke::Keystroke stroke=kb::received_keystroke(current?&work.report_current:&work.report_old,event)!!;
    gpui::ActionOwner clone;defer if(clone.app)clone.release()!!;
    if(typed_action.app)clone=typed_action.clone()!;
    gpui::publish_key_report(&work.reports,window_route(work.window.handle),{stroke,preference,action,clone.app!=null,clone.app?clone.concrete_type()!:void},&work.scopes,clone.app?&clone:null);
}
fn void? complete_raw_key_report(KeyDispatchState* work) @private
{
    if(!work.raw_report_ready)return;work.raw_report_ready=false;
    input::Event event=work.raw;
    if(event.kind!=input::Kind.KEY_DOWN)event={.kind=input::Kind.KEY_DOWN,.key=work.batch.recognized_modifier};
    queue_completed_key(work,event,(ui::Action)0,work.raw_current,work.raw_preference)!;
}
fn bool consumer_event(input::Kind kind) @private
{
    return kind==input::Kind.KEY_DOWN || kind==input::Kind.KEY_UP || kind==input::Kind.MODIFIERS_CHANGED || kind==input::Kind.MODIFIERS_SYNC ||
        kind==input::Kind.TEXT || kind==input::Kind.TEXT_BOUNDARY || kind==input::Kind.COMPOSITION_START || kind==input::Kind.COMPOSITION_UPDATE ||
        kind==input::Kind.COMPOSITION_COMMIT || kind==input::Kind.COMPOSITION_END;
}
fn InputPreference key_preference(KeyDispatchState* work,input::Event event) @private
{
    elements::State* state=work.record.tree.state;
    bool editable=elements::focus_entry(state.focus_entries[:state.focus_count],state.focused).editable;
    return event.key_text.mode==input::KeyTextMode.PREFER_CHARACTER && editable ? InputPreference.CHARACTER_INPUT:InputPreference.KEY_BINDINGS;
}
fn KeyDispatchState*? key_control(KeyControl control) @private
{
    if(control.observer.app)
    {
        gpui::ObserverSlot* slot=gpui::subscription_slot(control.observer)!;
        if(slot.kind==gpui::EffectKind.APP_ACTION){gpui::validate_app_action_control(control)!;}
        else {gpui::validate_intercept_control(control)!;}
        Record* record=context_data(control.window)!;
        if(!record.key_dispatch || !record.key_dispatch.yielding || record.key_dispatch.step_serial!=control.step)return STALE_KEY_CONTROL~;
        return record.key_dispatch;
    }
    gpui::ScopeRecord* scope=gpui::validate_scope(control.model,true)!;Record* record=context_data(control.window)!;
    KeyDispatchState* work=record.key_dispatch;
    if(!work || !work.yielding || work.model.app!=control.model.app || work.model.generation!=control.model.generation ||
        work.model.slot!=control.model.slot || !scope.entity.equals(work.owner) || work.step_serial!=control.step)return STALE_KEY_CONTROL~;
    return work;
}
fn void? KeyControl.propagate(self){key_control(self)!.propagate=true;}
fn void? KeyControl.stop_propagation(self){key_control(self)!.propagate=false;}
fn void? KeyControl.prevent_default(self)
{KeyDispatchState* work=key_control(self)!;if(work.step.phase!=KeyPhase.RAW)return INVALID_KEY_CONSUMER~;work.prevented=true;}
fn InputPreference? KeyControl.input_preference(self){KeyDispatchState* work=key_control(self)!;return key_preference(work,work.step.event);}
fn void? KeyControl.contexts(self,kb::ScopePath* output)
{KeyDispatchState* work=key_control(self)!;if(!output)return INVALID_KEY_CONSUMER~;*output=work.scopes;}
fn text::editing::DispatchOutcome? KeyControl.edit(self,ui::text_input::Controller* controller,elements::ElementId target,text::editing::Buffer* buffer,platform::clipboard::Service clipboard={})
{
    KeyDispatchState* work=key_control(self)!;
    if(work.step.phase!=KeyPhase.RAW || work.editor_called || !controller || !buffer)return INVALID_KEY_CONSUMER~;
    if(work.prevented || !work.propagate)return {};
    // Providers receive text/composition transport; the independent controller
    // still handles navigation, selection, deletion, clipboard and undo keys.
    if(elements::provider_event(work.raw)&&work.record.tree.has_input_handler()!)return {};
    if(!work.record.tree.focused()!.equals(target) || !work.record.tree.edit_action()!)return {};
    text::editing::DispatchOutcome outcome=controller.dispatch_outcome(&work.record.tree,target,buffer,work.raw,clipboard,work.token)!;
    work.editor_called=true;work.token_spent=true;work.editor_handled=outcome.handled;return outcome;
}
fn void? key_scopes(KeyDispatchState* work) @private
{
    elements::State* state=work.record.tree.state;
    work.captured_origin=state.focused.slot?state.focused:state.action_root;
    work.record.tree.key_scopes(work.captured_origin,&work.scopes)!;
}
fn KeyDispatchState*? begin_key_dispatch(Context window,gpui::EntityId owner,kb::Keymap* map,kb::NamedKeymap* named,input::Event event,ulong now,bool expiry,bool composing,input::typed_bindings::Keymap* typed_map=null,input::typed_named_bindings::NamedKeymap* typed_named=null) @private
{
    Record* record=context_data(window)!;
    if(typed_map){typed_map.validate()!;if(typed_map.routing.ordered)return kb::INVALID_MAP~;map=&typed_map.routing;}
    if(window.handle.registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(gpui::app_action_running(window.handle.registry.app))return gpui::APP_ACTION_BUSY~;
    if(record.key_dispatch || record.tree.state.key_consumer)return KEY_CONSUMER_BUSY~;
    if(!expiry && (!event.valid() || !consumer_event(event.kind)))return input::INVALID_EVENT~;
    if(typed_named){if(map || named || typed_map)return kb::INVALID_MAP~;typed_named.validate()!;}
    else if((map==null)==(named==null) || (map && !map.valid()) || (named && !named.valid()))return kb::INVALID_MAP~;
    (void)elements::chord_tree(&record.tree,now)!;
    KeyDispatchState* work=mem::new(KeyDispatchState);defer catch {if(work.typed_map){work.typed_map.release()!!;mem::free(work.typed_map);}mem::free(work);}
    work.window=window;work.owner=owner;work.record=record;work.now=now;work.expiry=expiry;work.composing=composing;
    key_scopes(work)!;
    if(typed_named)attach_typed_named(work,typed_named)!;
    if(typed_map)
    {
        foreach(value:typed_map.values)if(value.kind==input::typed_bindings::ValueKind.TYPED && value.typed.app!=window.handle.registry.app)return gpui::WRONG_APP~;
        work.typed_map=mem::new(input::typed_bindings::Keymap);*work.typed_map=input::typed_bindings_transport::pin_map(typed_map)!;map=&work.typed_map.routing;
    }
    work.original=event;work.conditional=named!=null;if(map)work.map=*map;if(named)work.named=*named;
    work.stage=expiry?KeyStage.RESOLVE:KeyStage.INTERCEPT;
    work.report_old.has_keyboard=record.tree.state.chords.resolver.captured.has_keyboard;work.report_old.keyboard=record.tree.state.chords.resolver.captured.keyboard;
    work.report_current.has_keyboard=named?named.has_keyboard:work.map.has_keyboard;work.report_current.keyboard=named?named.keyboard:work.map.keyboard;
    foreach(packet:record.tree.state.chords.packets[:record.tree.state.chords.count])if(packet.key.kind==input::Kind.KEY_DOWN)work.report_saved[work.report_saved_count++]=packet.key;
    if(!expiry && event.kind==input::Kind.KEY_DOWN)work.report_fresh=event;
    if(!expiry && (event.kind==input::Kind.MODIFIERS_CHANGED || event.kind==input::Kind.MODIFIERS_SYNC))
    {
        input::ModifierState preview=record.tree.state.modifiers;input::Key recognized=preview.update(event)!;
        if(recognized!=input::Key.NONE)work.report_fresh={.kind=input::Kind.KEY_DOWN,.key=recognized};
    }
    uint bound=work.report_saved_count+(work.report_fresh.kind==input::Kind.KEY_DOWN?1u:0u);
    if(work.report_fresh.kind==input::Kind.KEY_DOWN && gpui::has_key_interceptors(window.handle.registry.app))
    {gpui::key_intercept_room(window.handle.registry.app)!;(void)kb::received_keystroke(&work.report_current,work.report_fresh)!;}
    gpui::begin_key_report_batch(window.handle.registry.app,&work.reports,bound,work,&preflight_key_reports)!;
    if((work.typed_map!=null)!=(record.typed_keymap!=null) && record.tree.state.chords.resolver.buffered.count)(void)record.tree.cancel_chords()!;
    if(work.typed_map && record.typed_keymap && (record.typed_named_source!=typed_named || (typed_named && record.typed_named_identity!=work.named_identity)) && record.tree.state.chords.resolver.buffered.count)(void)record.tree.cancel_chords()!;
    if(!work.typed_map)retire_typed_keys(record);
    if(work.typed_map){record.tree.state.chord_retire=&retire_typed_key_context;record.tree.state.chord_retire_context=record;}
    record.key_dispatch=work;record.tree.state.key_consumer=true;return work;
}
fn void close_key_dispatch(KeyDispatchState* work) @private
{
    if(!work)return;Record* record=work.record;
    if(work.raw_open && !work.token_spent){if(catch ignored=record.tree.cancel_default(work.token)){};}
    if(!work.expiry && !work.native_evidence_committed)(void)record.tree.state.modifiers.update(work.original)!!;
    gpui::end_key_report_batch(&work.reports);
    if(work.command_action.app)work.command_action.release()!!;close_typed_keys(work);
    record.tree.state.key_consumer_access=false;record.tree.state.key_consumer=false;record.key_dispatch=null;
    record.dirty=true;work.window.handle.registry.app.dirty=true;mem::free(work);
}
fn bool yield_key_step(KeyDispatchState* work,KeyPhase phase,input::Event event,elements::ActionEntry action={},bool binding=false) @private
{
    work.step_serial++;work.yielding=true;
    work.step={phase,event,action,binding,work.prevented,key_preference(work,event)};return true;
}
fn bool? intercept_key_step(KeyDispatchState* work,input::Event event) @private
{
    (void)yield_key_step(work,KeyPhase.INTERCEPT,event);
    if(gpui::has_key_interceptors(work.window.handle.registry.app))
    {
        gpui::KeyInterceptFrame* frame=&work.interception;frame.app=work.window.handle.registry.app;frame.window=work.window;
        frame.control={work.window,{},work.step_serial,{}};
        frame.value.info={.keystroke=kb::received_keystroke(&work.report_current,event)!, .preference=key_preference(work,event)};frame.value.contexts=work.scopes;
        gpui::dispatch_key_interceptors(frame)!;
    }
    if(work.record.remove_requested){work.yielding=false;work.result.retired=true;work.result.consumed=!work.propagate;work.stage=KeyStage.FINISHED;return false;}
    if(!work.propagate)
    {
        stopped_key_raw(work)!;work.yielding=false;return false;
    }
    work.step.preference=key_preference(work,event);return true;
}
fn void start_raw(KeyDispatchState* work,input::Event event,bool current,KeyStage resume) @private
{work.raw=event;work.raw_current=current;work.raw_resume=resume;work.raw_preference=key_preference(work,event);work.raw_stopped=false;work.stage=KeyStage.RAW;}
fn void? stopped_key_raw(KeyDispatchState* work) @private
{
    // Source finish_dispatch_key_event still enters the first raw key closure
    // with propagation false. Keep the pending resolver untouched.
    work.batch.recognized_modifier=work.record.tree.state.modifiers.update(work.original)!;
    work.native_evidence_committed=true;
    start_raw(work,work.original,true,KeyStage.FINISHED);work.raw_stopped=true;
}
fn void? start_command(KeyDispatchState* work,elements::KeyMatch match) @private
{
    elements::Tree* tree=&work.record.tree;work.match=match;work.candidate=0;
    if(work.command_action.app)work.command_action.release()!!;
    if(!match.keys.valid() || !match.evidence.valid(match.keys))return elements::STALE_ROUTE~;
    work.action_event=kb::evidence_event(&match.evidence,match.keys,match.keys.count-1);work.action_event.repeat=match.repeat;
    work.action_preference=key_preference(work,work.action_event);
    if(work.typed_named)
    {
        validate_typed_named(work)!;
        work.route=elements::binding_route_impl(tree,&work.map,match,work.composing,&work.typed_contexts,false,match.origin)!;
        work.candidates=work.map.candidates(match.keys,work.typed_contexts.storage[:work.typed_contexts.count],match.repeat,&match.evidence)!;
    }
    else if(work.conditional)
    {
        work.route=elements::binding_route_when_impl(tree,&work.named,match,work.composing,match.origin)!;
        elements::ConditionalDispatch* captured=elements::conditional_dispatch(tree,&work.named,match.origin)!;defer mem::free(captured);
        work.candidates=captured.resolved.map.candidates(match.keys,captured.resolved.contexts.storage[:captured.resolved.contexts.count],match.repeat,&match.evidence)!;
    }
    else
    {
        work.route=elements::binding_route_impl(tree,&work.map,match,work.composing,null,false,match.origin)!;
        if(work.map.ordered)
        {
            kb::ContextPath path=tree.key_contexts(match.origin)!;
            work.candidates=work.map.candidates(match.keys,path.storage[:path.count],match.repeat,&match.evidence)!;
        }
        else {work.candidates={.count=1};work.candidates.storage[0]={match.action,match.context,true};}
    }
    if(work.typed_map)typed_command(work,match)!;
    work.action_binding=true;work.action_resume=KeyStage.ITEM;work.stage=KeyStage.ACTION;
}
fn void? finish_raw(KeyDispatchState* work) @private
{
    // The lexical caller's model update has ended before this continuation.
    // A typed weak provider may now update that same entity without reentrancy.
    if(!work.prevented&&work.propagate&&!work.editor_handled&&!work.token_spent&&elements::provider_event(work.raw)&&elements::input_handler_node(work.record.tree.state,true))
    {work.editor_handled=work.record.tree.dispatch_input_handler(work.raw,work.token)!;work.token_spent=true;}
    elements::Tree* tree=&work.record.tree;bool handled=work.prevented || !work.propagate || work.editor_handled;
    elements::KeyOutcome outcome;
    bool preserve_pending=work.raw_stopped || (work.typed_map && !work.raw_current && tree.state.chords.resolver.buffered.count!=0);
    if(!work.prevented && work.propagate && !work.editor_handled && (work.raw.kind==input::Kind.KEY_DOWN || work.raw.kind==input::Kind.KEY_UP))
    {
        if(work.token_spent)
        {
            if(work.raw.key_text.mode!=input::KeyTextMode.PREFER_CHARACTER)outcome=elements::key_outcome_impl(tree,work.raw.key,work.raw.kind==input::Kind.KEY_DOWN,work.raw.repeat,work.raw.modifiers,preserve_pending)!;
        }
        else {outcome=elements::complete_key_default(tree,work.raw,work.token,preserve_pending)!;work.token_spent=true;}
        handled|=outcome.handled;
    }
    if(!work.token_spent){tree.cancel_default(work.token)!;work.token_spent=true;}
    work.raw_open=false;if(work.raw_current)work.result.consumed|=handled;
    work.raw_report_ready=work.propagate && (work.raw.kind==input::Kind.KEY_DOWN ||
        (work.raw_current && (work.raw.kind==input::Kind.MODIFIERS_CHANGED || work.raw.kind==input::Kind.MODIFIERS_SYNC) && work.batch.recognized_modifier!=input::Key.NONE));
    work.stage=work.raw_resume;
    if(outcome.action)
    {
        if(work.command_action.app)work.command_action.release()!!;
        work.route=tree.action_route(outcome.action)!;work.action_event=work.raw;work.action_binding=false;work.action_resume=work.raw_resume;
        work.candidates={.count=1};work.candidates.storage[0]={.action=outcome.action,.consumed=true};work.candidate=0;work.stage=KeyStage.ACTION;
    }
    else {complete_raw_key_report(work)!;}
}
fn void? accepted_key_action(KeyDispatchState* work) @private
{
    work.result.commands++;if(work.action_binding && work.command_group)work.accepted_groups|=1u<<work.command_group;
    if(work.action_binding && !work.batch.retry && !work.expiry)work.result.consumed=true;
    if(work.action_binding){queue_completed_key(work,work.action_event,work.route.action,!work.batch.retry && !work.expiry,work.action_preference,work.command_action)!;}
    else {complete_raw_key_report(work)!;}
}
fn bool? next_key_step(KeyDispatchState* work) @private
{
    Record* record=context_data(work.window)!;elements::Tree* tree=&record.tree;
    if(record.key_dispatch!=work)return STALE_KEY_CONTROL~;
    record.tree.state.key_consumer_access=true;defer record.tree.state.key_consumer_access=false;
    if(record.remove_requested)
    {
        if(work.yielding && work.step.phase==KeyPhase.ACTION && !work.propagate)accepted_key_action(work)!;
        if(work.yielding && work.step.phase==KeyPhase.RAW && work.raw_current)work.result.consumed|=work.editor_handled || work.prevented || !work.propagate;
        work.yielding=false;work.result.retired=true;work.result.pending=false;work.stage=KeyStage.FINISHED;return false;
    }
    if(work.yielding)
    {
        work.yielding=false;
        switch(work.step.phase)
        {
            case KeyPhase.INTERCEPT:
                if(!work.propagate)
                {
                    // Native modifier evidence precedes interception even when
                    // the binding/default path is suppressed by this callback.
                    stopped_key_raw(work)!;
                }
            case KeyPhase.ACTION:
                if(!work.propagate)
                {
                    accepted_key_action(work)!;
                    work.stage=work.action_resume;
                }
                else {work.route.propagate();}
            case KeyPhase.RAW:finish_raw(work)!;
        }
        if(record.remove_requested){work.result.retired=true;work.stage=KeyStage.FINISHED;}
    }
    while(true)
    {
        switch(work.stage)
        {
            case KeyStage.INTERCEPT:
                work.stage=KeyStage.RESOLVE;work.propagate=true;
                if(work.original.kind==input::Kind.KEY_DOWN)
                {if(intercept_key_step(work,work.original)!)return true;continue;}
                if(work.original.kind==input::Kind.MODIFIERS_CHANGED || work.original.kind==input::Kind.MODIFIERS_SYNC)
                {
                    input::ModifierState preview=record.tree.state.modifiers;
                    input::Key recognized=preview.update(work.original)!;
                    if(recognized!=input::Key.NONE)
                    {if(intercept_key_step(work,{.kind=input::Kind.KEY_DOWN,.key=recognized})!)return true;continue;}
                }
            case KeyStage.RESOLVE:
                if(work.typed_named)validate_typed_named(work)!;
                input::Event event=work.original;
                if(event.key_text.mode==input::KeyTextMode.PREFER_CHARACTER && key_preference(work,event)==InputPreference.KEY_BINDINGS)event.key_text.mode=input::KeyTextMode.PREVIEW;
                finalize_rematch_packets(work);bool rematched=false;work.accepted_groups=0;work.command_group=0;
                if(work.typed_map && !work.composing && tree.state.window_active && (work.expiry || !elements::cancellation_event(event.kind)))
                    {rematched=elements::rematch_chords(tree,&work.map,event,work.now,work.expiry,&work.batch,work.typed_named?&work.typed_contexts:null,work.typed_named?&work.scopes:null,work.typed_named?&work.named:null)!;}
                kb::Keymap* lookup=&work.map;
                if(work.typed_map && event.repeat && tree.state.chords.resolver.buffered.count && !tree.state.chords.resolver.captured.same(&work.map))lookup=&tree.state.chords.resolver.captured;
                kb::NamedKeymap* named_lookup=work.typed_named && lookup!=&work.map?&tree.state.chords.named_map:&work.named;
                if(rematched){}
                else if(work.expiry)
                {
                    if(work.typed_named){elements::expire_chords_impl(tree,lookup,work.now,&work.batch,work.composing,&work.typed_contexts,&work.scopes,named_lookup)!;}
                    else if(work.conditional){tree.expire_chords_when(&work.named,work.now,&work.batch,work.composing)!;}
                    else {tree.expire_chords(lookup,work.now,&work.batch,work.composing)!;}
                }
                else
                {
                    if(work.typed_named){elements::key_chords_impl(tree,lookup,event,work.now,&work.batch,work.composing,&work.typed_contexts,&work.scopes,named_lookup,false,work.captured_origin)!;}
                    else if(work.conditional){elements::key_chords_when_impl(tree,&work.named,event,work.now,&work.batch,work.composing,false,work.captured_origin)!;}
                    else {elements::key_chords_impl(tree,lookup,event,work.now,&work.batch,work.composing,null,null,null,false,work.captured_origin)!;}
                }
                if(!work.batch.retry && work.batch.pending)work.result.consumed=true;
                if(!rematched)work.native_evidence_committed=true;
                work.replay_origin=tree.state.focused.slot?tree.state.focused:tree.state.action_root;
                work.item=0;work.stage=KeyStage.ITEM;
            case KeyStage.ITEM:
                if(work.item<work.batch.count)
                {
                    elements::ChordItem item=work.batch.storage[work.item++];
                    if(item.kind==elements::ChordKind.COMMAND){work.command_group=item.command_group;work.fallback_start=item.has_fallback?item.fallback_start:0;work.fallback_limit=item.has_fallback?item.fallback_start+item.fallback_count:work.batch.unhandled_count;start_command(work,item.command)!;}
                    else if(!item.conditional_replay || !(work.accepted_groups&(1u<<item.command_group))){start_raw(work,item.key.event(),false,KeyStage.ITEM);}
                    continue;
                }
                if(work.batch.retry)
                {
                    if(++work.retries>input::CAPACITY)return INVALID_KEY_CONSUMER~;
                    if(work.batch.has_retry_input)work.original=work.batch.retry_input;
                    work.stage=KeyStage.RESOLVE;continue;
                }
                if(!work.expiry && !work.batch.consumed){start_raw(work,work.original,true,KeyStage.FINISHED);continue;}
                work.stage=KeyStage.FINISHED;
            case KeyStage.ACTION:
                elements::ActionStep action=tree.next_action(&work.route)!;
                if(action.present)
                {
                    work.propagate=action.entry.phase==elements::ActionPhase.CAPTURE;
                    if(action.entry.typed ? record.typed_action_consumer!=null : record.action_consumer!=null)
                    {
                        work.propagate=deliver_element_action(work.window,action.entry,work.command_action)!;
                        if(!work.propagate){accepted_key_action(work)!;work.stage=work.action_resume;}
                        else {work.route.propagate();}
                        if(record.remove_requested){work.result.retired=true;work.stage=KeyStage.FINISHED;}
                        continue;
                    }
                    return yield_key_step(work,KeyPhase.ACTION,work.action_event,action.entry,work.action_binding);
                }
                // After the complete Element bubble, visit matching App-owned
                // handlers for this candidate before trying another binding.
                gpui::AppActionFrame global={.app=work.window.handle.registry.app,.window=work.window,.action=work.route.action,.typed=work.route.typed,.concrete=work.route.concrete,.value=work.command_action};
                (void)yield_key_step(work,KeyPhase.ACTION,work.action_event,{.action=work.route.action,.phase=elements::ActionPhase.BUBBLE,.typed=work.route.typed,.concrete=work.route.concrete},work.action_binding);
                global.control={work.window,{},work.step_serial,{}};
                bool accepted=gpui::dispatch_app_actions(&global)!;work.yielding=false;
                if(accepted){accepted_key_action(work)!;work.stage=work.action_resume;}
                if(record.remove_requested){work.result.retired=true;work.stage=KeyStage.FINISHED;continue;}
                if(accepted)continue;
                if(++work.candidate<work.candidates.count)
                {if(work.typed_map){if(work.typed_named)validate_typed_named(work)!;elements::KeyMatch next=work.match;next.action=work.candidates.storage[work.candidate].action;next.context=work.candidates.storage[work.candidate].context;typed_command(work,next)!;}
                 else {work.route=tree.action_route(work.candidates.storage[work.candidate].action,work.match.origin)!;}continue;}
                if(work.action_binding){work.fallback=work.fallback_start;work.replay_origin=tree.state.focused.slot?tree.state.focused:tree.state.action_root;work.stage=KeyStage.FALLBACK;}
                else {complete_raw_key_report(work)!;work.stage=work.action_resume;}
            case KeyStage.FALLBACK:
                if(work.fallback<work.fallback_limit)
                {
                    uint index=work.fallback++;bool current=!work.batch.retry && !work.expiry && work.fallback==work.fallback_limit;
                    start_raw(work,work.batch.unhandled_input[index].event(),current,KeyStage.FALLBACK);continue;
                }
                work.stage=KeyStage.ITEM;
            case KeyStage.RAW:
                work.editor_called=false;work.editor_handled=false;work.token_spent=false;work.prevented=false;
                bool keyboard=work.raw.kind==input::Kind.KEY_DOWN || work.raw.kind==input::Kind.KEY_UP;
                elements::EventResult raw=elements::dispatch_tree_event(tree,work.raw,false,keyboard,work.raw_current?work.captured_origin:work.replay_origin,!work.raw_stopped)!;
                work.result.raw_steps++;work.token=raw.token;work.raw_open=true;work.propagate=raw.propagate;work.prevented=raw.default_prevented;
                work.stage=KeyStage.RAW_DONE;
                if(work.propagate)return yield_key_step(work,KeyPhase.RAW,work.raw);
            case KeyStage.RAW_DONE:finish_raw(work)!;
            case KeyStage.FINISHED:
                work.result.pending=record.tree.state.chords.resolver.buffered.count!=0;return false;
        }
    }
}
