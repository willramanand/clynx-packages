// Explicit heap packet transport for selected pinned Window property observers.
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module gpui;
import ui::windows @public;
struct WindowPropertyPacket @private {ui::windows::WindowProperties value;bool visibility_before_known;ui::windows::WindowVisibility visibility_before;}
struct WindowPropertyPlan @private
{WindowNotice[4] notices;uint[4] indices;uint count;bool published,replace_visibility,remove_visibility;uint visibility_index;WindowNotice replacement;}
fn bool property_notice(WindowNoticeKind kind) @private => kind>=WindowNoticeKind.VISIBILITY && kind<=WindowNoticeKind.BUTTON_LAYOUT;
fn void drop_window_notice(App* app,WindowNotice* notice) @private
{
    if(notice.property){mem::free(notice.property);notice.property=null;app.window_lifecycle.property_packets--;}
    if(notice.pending){mem::free(notice.pending);notice.pending=null;app.window_lifecycle.pending_packets--;}
    *notice={};
}
fn void drop_window_notice_batch(App* app,WindowNotice* batch) @private
{for(uint i=0;i<LIFECYCLE_LIMIT;i++)drop_window_notice(app,&batch[i]);}
fn void cancel_window_property_plan(WindowPropertyPlan* plan) @private
{
    if(!plan.published){for(uint i=0;i<plan.count;i++)mem::free(plan.notices[i].property);mem::free(plan.replacement.property);}
    *plan={};
}
fn WindowPropertyPlan? prepare_window_properties(App* app,WindowRoute route,ui::windows::WindowProperties* previous,ui::windows::WindowProperties* value,uint changed) @private
{
    validate_app(app)!;if(app.global_mutating)return GLOBAL_BUSY~;
    if(!previous || !value || !value.valid() || (changed&~15u))return ui::windows::INVALID_WINDOW_PROPERTY~;
    WindowPropertyPlan plan;
    WindowLifecycleState* state=lifecycle_state(app);
    // Windows schedules visibility refreshes and reads final presentation state.
    // Coalesce only pending visibility, retaining its registration cutoff.
    if(changed&1)foreach(index,ready:state.ready_notices)
    {
        WindowNotice existing=state.notices[index];
        if(!ready || existing.kind!=WindowNoticeKind.VISIBILITY || !same_window_route(existing.route,route))continue;
        plan.visibility_index=(uint)index;
        plan.remove_visibility=existing.property.visibility_before_known && value.visibility_known && existing.property.visibility_before==value.visibility;
        plan.replace_visibility=!plan.remove_visibility;plan.replacement=existing;plan.replacement.property=null;changed&=~1u;break;
    }
    for(uint i=0;i<4;i++)
    {
        WindowNoticeKind kind=(WindowNoticeKind)(i+2);
        if((changed&(1u<<i)) && has_window_notice_listener(app,route,kind))plan.notices[plan.count++]={.route=route,.kind=kind};
    }
    uint reclaimed=plan.remove_visibility?1u:0u;
    effect_room(app,plan.count>reclaimed?plan.count-reclaimed:0)!;
    if(plan.count>LIFECYCLE_LIMIT-state.notice_count-state.pending_reserved+reclaimed)return CAPACITY~;
    if((ulong)state.pending_reserved>ulong::max-state.serial || (ulong)plan.count>ulong::max-state.serial-state.pending_reserved)return GENERATION_EXHAUSTED~;
    uint free=0;if(plan.count)foreach(i,ready:state.ready_notices)if((!ready && !state.promised_notices[i]) || (plan.remove_visibility && i==plan.visibility_index)){plan.indices[free++]=(uint)i;if(free==plan.count)break;}
    if(free!=plan.count)return CAPACITY~;
    for(uint i=0;i<plan.count;i++)
    {
        plan.notices[i].property=mem::new(WindowPropertyPacket);plan.notices[i].property.value=*value;
        plan.notices[i].property.visibility_before_known=previous.visibility_known;plan.notices[i].property.visibility_before=previous.visibility;
    }
    if(plan.replace_visibility)
    {
        plan.replacement.property=mem::new(WindowPropertyPacket);*plan.replacement.property=*state.notices[plan.visibility_index].property;
        plan.replacement.property.value=*value;
    }
    return plan;
}
fn void publish_window_properties(App* app,WindowPropertyPlan* plan) @private
{
    if(!plan.count && !plan.replace_visibility && !plan.remove_visibility){plan.published=true;return;}
    WindowLifecycleState* state=app.window_lifecycle;
    if(plan.replace_visibility){drop_window_notice(app,&state.notices[plan.visibility_index]);state.notices[plan.visibility_index]=plan.replacement;state.property_packets++;}
    if(plan.remove_visibility)
    {
        drop_window_notice(app,&state.notices[plan.visibility_index]);state.ready_notices[plan.visibility_index]=false;state.notice_count--;
        uint remaining=0;foreach(effect:app.effects[:app.effect_count])if(effect.kind!=EffectKind.WINDOW_LIFECYCLE || effect.index!=plan.visibility_index)app.effects[remaining++]=effect;
        app.effect_count=remaining;
    }
    for(uint i=0;i<plan.count;i++)
    {
        uint index=plan.indices[i];WindowNotice notice=plan.notices[i];notice.serial=++state.serial;notice.observer_cutoff=app.observer_order;
        state.notices[index]=notice;state.ready_notices[index]=true;state.notice_count++;state.property_packets++;
        app.effects[app.effect_count++]={EffectKind.WINDOW_LIFECYCLE,index};app.dirty=true;
    }
    plan.published=true;
}
fn void retire_window_property_packets(App* app,WindowRoute route) @private
{
    if(!app.window_lifecycle)return;
    WindowLifecycleState* state=app.window_lifecycle;
    bool[LIFECYCLE_LIMIT] dropped;
    foreach(i,ready:state.ready_notices)
    {
        if(!ready || !property_notice(state.notices[i].kind) || !same_window_route(state.notices[i].route,route))continue;
        drop_window_notice(app,&state.notices[i]);state.ready_notices[i]=false;state.notice_count--;dropped[i]=true;
    }
    uint remaining=0;foreach(effect:app.effects[:app.effect_count])if(effect.kind!=EffectKind.WINDOW_LIFECYCLE || !dropped[effect.index])app.effects[remaining++]=effect;
    app.effect_count=remaining;
}
