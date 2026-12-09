// Behavioral adaptation of GPUI Window dispatch_mouse_event/key_down_up_event
// and Div's paint-time click state (Zed Apache-2.0, pinned f0d896f2c18a...).
module ui::elements;
import ui::drag @public;
import input::listeners @public,input,ui,gpui;
alias listeners=module input::listeners;
fn input::MouseButton listener_button(input::Event event) @private
{return event.button==input::MouseButton.NONE ? input::MouseButton.LEFT : event.button;}
fn listeners::MouseDown listener_mouse(input::Event event) @private
{return {event.x,event.y,event.modifiers,listener_button(event),event.click_count};}
fn listeners::Event listener_event(ListenerNode* node,input::Event event,listeners::Kind kind,listeners::Phase phase,listeners::Click click={}) @private
{
    return {kind,phase,event,{node.id.tree,node.id.generation,node.id.slot},
        {node.bounds.x,node.bounds.y,node.bounds.width,node.bounds.height},click,false};
}
fn bool mouse_spec(listeners::Spec spec,input::Event event) @private
{
    switch(event.kind)
    {
        case input::Kind.PRESS:return spec.kind==listeners::Kind.MOUSE_DOWN && (spec.any_button || spec.button==listener_button(event));
        case input::Kind.RELEASE:return spec.kind==listeners::Kind.MOUSE_UP && (spec.any_button || spec.button==listener_button(event));
        case input::Kind.MOVE:return spec.kind==listeners::Kind.MOUSE_MOVE;
        case input::Kind.WHEEL:case input::Kind.WHEEL_HORIZONTAL:return spec.kind==listeners::Kind.SCROLL;
        default:return false;
    }
}
fn void? click_group(ListenerNode* node,input::Event event,listeners::Routing* route,listeners::Click click,listeners::Kind kind) @private
{
    // Source Div's one registered click closure iterates all its listeners;
    // stop_propagation is checked by Window only after this group returns.
    foreach(listener:node.owners.items[:node.owners.count])
    {
        if(listener.spec()!.kind!=kind)continue;
        (void)listeners::invoke(listener,route,listener_event(node,event,kind,listeners::Phase.BUBBLE,click))!;
    }
}
fn void? mouse_click_step(State* state,ListenerNode* node,input::Event event,listeners::Phase phase,listeners::Routing* route) @private
{
    if(!node.enabled || (!node.click && !node.aux && !node.drag_source))return;
    bool hover=listener_hovered(state,node,event);
    if(event.kind==input::Kind.PRESS && phase==listeners::Phase.BUBBLE)
    {
        if(hover && (listener_button(event)==input::MouseButton.LEFT || node.aux))
        {node.down=listener_mouse(event);node.pending=true;state.owner.app.invalidate()!;}
    }
    else if(event.kind==input::Kind.RELEASE && phase==listeners::Phase.CAPTURE)
    {
        // Source captured_mouse_down is closure-local: a capture that finds no
        // pending DOWN does not erase an earlier captured DOWN whose bubble
        // was stopped. A new render replaces that temporary closure state.
        if(node.pending)
        {
            if(hover){node.captured_down=true;node.captured=node.down;}
            node.pending=false;state.owner.app.invalidate()!;
        }
    }
    else if(event.kind==input::Kind.RELEASE && phase==listeners::Phase.BUBBLE && node.captured_down)
    {
        node.captured_down=false;
        listeners::Click click={.source=listeners::ClickSource.MOUSE,.down=node.captured,.up=listener_mouse(event)};
        // Pinned source selects by DOWN button, deliberately not UP equality.
        click_group(node,event,route,click,node.captured.button==input::MouseButton.LEFT ? listeners::Kind.CLICK : listeners::Kind.AUX_CLICK)!;
    }
}
// Pinned Div gates mouse listeners with hitbox.is_hovered (scroll with
// should_handle_scroll), so occluding hitboxes hide listeners behind them.
// LEAVE carries no coordinates: the fallback probes the last pointer position.
fn bool listener_fallback_hit(State* state,ListenerNode* node,input::Event event) @private
{
    if(event.kind==input::Kind.LEAVE)return node.hit.contains(state.pointer.x,state.pointer.y);
    return node.hit.contains(event.x,event.y);
}
fn bool listener_hovered(State* state,ListenerNode* node,input::Event event) @private
{
    if(!state.hitboxes || !node.hitbox.present())return listener_fallback_hit(state,node,event);
    return hitbox_hovered(state,node.hitbox);
}
fn bool listener_scroll_target(State* state,ListenerNode* node,input::Event event) @private
{
    if(!state.hitboxes || !node.hitbox.present())return listener_fallback_hit(state,node,event);
    return hitbox_scroll_target(state,node.hitbox);
}
fn void? invoke_kind(ListenerNode* node,input::Event event,listeners::Routing* route,listeners::Kind kind,listeners::Phase phase) @private
{
    foreach(listener:node.owners.items[:node.owners.count])
    {
        if(listener.spec()!.kind!=kind)continue;
        (void)listeners::invoke(listener,route,listener_event(node,event,kind,phase))!;
        if(!route.propagate)return;
    }
}
// Pinned on_mouse_down_out (outside the element bounds, any button) and
// on_mouse_up_out (matching button, element not hovered); capture phase.
fn void? out_listeners(State* state,ListenerNode* node,input::Event event,listeners::Routing* route) @private
{
    foreach(listener:node.owners.items[:node.owners.count])
    {
        listeners::Spec spec=listener.spec()!;
        bool fire=false;
        if(event.kind==input::Kind.PRESS && spec.kind==listeners::Kind.MOUSE_DOWN_OUT)fire=!node.bounds.contains(event.x,event.y);
        if(event.kind==input::Kind.RELEASE && spec.kind==listeners::Kind.MOUSE_UP_OUT)fire=spec.button==listener_button(event) && !listener_hovered(state,node,event);
        if(!fire)continue;
        (void)listeners::invoke(listener,route,listener_event(node,event,spec.kind,listeners::Phase.CAPTURE))!;
        if(!route.propagate)return;
    }
}
// Window LEAVE: pinned on_mouse_exit (hovered element) and on_hover(false).
fn void? leave_node(State* state,ListenerNode* node,input::Event event,listeners::Phase phase,listeners::Routing* route) @private
{
    if(phase!=listeners::Phase.BUBBLE)return;
    if(listener_hovered(state,node,event)){invoke_kind(node,event,route,listeners::Kind.MOUSE_EXIT,phase)!;if(!route.propagate)return;}
    hover_step(state,node,false,event,route)!;
}
fn void? mouse_node(State* state,ListenerNode* node,input::Event event,listeners::Phase phase,listeners::Routing* route) @private
{
    if(!node.enabled)return;
    if(event.kind==input::Kind.LEAVE){leave_node(state,node,event,phase,route)!;return;}
    drag_node(state,node,event,phase,route)!;if(!route.propagate)return;
    if(phase==listeners::Phase.BUBBLE)
    {
        mouse_click_step(state,node,event,phase,route)!;
        if(!route.propagate)return;
    }
    if(phase==listeners::Phase.CAPTURE && (event.kind==input::Kind.PRESS || event.kind==input::Kind.RELEASE))
    {
        out_listeners(state,node,event,route)!;
        if(!route.propagate)return;
    }
    bool scroll=event.kind==input::Kind.WHEEL || event.kind==input::Kind.WHEEL_HORIZONTAL;
    if(scroll ? listener_scroll_target(state,node,event) : listener_hovered(state,node,event))
    {
        for(uint ordinal=0;ordinal<node.owners.count;ordinal++)
        {
            uint index=phase==listeners::Phase.CAPTURE ? ordinal : node.owners.count-ordinal-1;
            listeners::Listener listener=node.owners.items[index];listeners::Spec spec=listener.spec()!;
            if(spec.phase!=phase || !mouse_spec(spec,event))continue;
            (void)listeners::invoke(listener,route,listener_event(node,event,spec.kind,phase))!;
            if(!route.propagate)return;
        }
    }
    if(phase==listeners::Phase.BUBBLE && event.kind==input::Kind.MOVE)
    {
        hover_step(state,node,hover_target(state,node),event,route)!;
        if(!route.propagate)return;
    }
    if(phase==listeners::Phase.CAPTURE)mouse_click_step(state,node,event,phase,route)!;
}
fn bool activation_key(input::Event event) @private
{return (input::enter_key(event.key) || event.key==input::Key.SPACE) && !(uint)event.modifiers;}
fn bool? key_node(State* state,ListenerNode* node,input::Event event,listeners::Phase phase,listeners::Routing* route) @private
{
    if(!node.enabled)return false;
    // Div.paint_mouse_listeners registers the focused keyboard-click closure
    // BEFORE paint_keyboard_listeners registers user raw-key listeners. It is
    // installed only on the focused click element, not each click ancestor.
    if(node.click && node.id.equals(state.focused))
    {
        if(phase==listeners::Phase.BUBBLE && !route.default_prevented)
        {
            if(event.kind==input::Kind.KEY_DOWN)
            {
                node.key_generation=activation_key(event) ? state.listeners.focus_generation : 0;
                node.key=activation_key(event) ? event.key : input::Key.NONE;
            }
            else
            {
                ulong generation=node.key_generation;node.key_generation=0;node.key=input::Key.NONE;
                if(activation_key(event) && generation && generation==state.listeners.focus_generation)
                {
                    listeners::Click click={.source=listeners::ClickSource.KEYBOARD,.key=event.key};
                    click_group(node,event,route,click,listeners::Kind.CLICK)!;
                }
            }
        }
        if(!route.propagate)return true;
    }
    listeners::Kind kind=event.kind==input::Kind.KEY_DOWN ? listeners::Kind.KEY_DOWN : listeners::Kind.KEY_UP;
    // Div paints all down wrappers before all up wrappers. Window checks the
    // propagation flag after EACH wrapper, including a phase/type mismatch.
    for(uint group=0;group<2;group++)
    {
        listeners::Kind registered=group==0?listeners::Kind.KEY_DOWN:listeners::Kind.KEY_UP;
        foreach(listener:node.owners.items[:node.owners.count])
        {
            listeners::Spec spec=listener.spec()!;
            if(spec.kind!=registered)continue;
            if(spec.phase==phase && spec.kind==kind)
            {(void)listeners::invoke(listener,route,listener_event(node,event,kind,phase))!;}
            if(!route.propagate)return true;
        }
    }
    return false;
}
fn void? route_listener_event(State* state,input::Event event,listeners::Routing* route,ElementId captured_origin={}) @private
{
    ListenerBank* bank=state.listeners.current;
    switch(event.kind)
    {
        case input::Kind.PRESS:case input::Kind.RELEASE:case input::Kind.MOVE:case input::Kind.WHEEL:case input::Kind.WHEEL_HORIZONTAL:case input::Kind.LEAVE:
            for(uint phase=0;phase<2;phase++)
            {
                for(uint ordinal=0;ordinal<bank.count;ordinal++)
                {
                    uint order=phase==0 ? ordinal : bank.count-ordinal-1;
                    mouse_node(state,&bank.nodes[bank.order[order]],event,(listeners::Phase)phase,route)!;
                    if(!route.propagate)return;
                }
            }
        case input::Kind.KEY_DOWN:case input::Kind.KEY_UP:
            ElementId origin=captured_origin.slot?captured_origin:state.focused;
            if(!state.window_active || !origin.slot)return;
            Path target;
            foreach(&node:bank.nodes[:bank.used])if(node.id.equals(origin)){target=node.path;break;}
            if(!target.depth)return;
            for(uint phase=0;phase<2;phase++)
            {
                for(uint ordinal=0;ordinal<target.depth;ordinal++)
                {
                    uint depth=phase==0 ? ordinal+1 : target.depth-ordinal;
                    foreach(&node:bank.nodes[:bank.used])
                    {
                        if(node.path.depth!=depth || (!path_equals(&node.path,&target) && !path_ancestor(&node.path,&target)))continue;
                        if(key_node(state,node,event,(listeners::Phase)phase,route)!)return;
                    }
                }
            }
        case input::Kind.MODIFIERS_CHANGED:case input::Kind.MODIFIERS_SYNC:
            if(!state.window_active || !route.propagate)return;
            ElementId origin=captured_origin.slot?captured_origin:(state.focused.slot?state.focused:state.action_root);
            Path target;
            foreach(&node:bank.nodes[:bank.used])if(node.id.equals(origin)){target=node.path;break;}
            for(uint depth=target.depth;depth>0;depth--)
            {
                foreach(&node:bank.nodes[:bank.used])
                {
                    if(!node.enabled || node.path.depth!=depth || (!path_equals(&node.path,&target) && !path_ancestor(&node.path,&target)))continue;
                    foreach(listener:node.owners.items[:node.owners.count])
                    {
                        if(listener.spec()!.kind!=listeners::Kind.MODIFIERS_CHANGED)continue;
                        (void)listeners::invoke(listener,route,listener_event(node,event,listeners::Kind.MODIFIERS_CHANGED,listeners::Phase.BUBBLE))!;
                        if(!route.propagate)return;
                    }
                }
            }
        case input::Kind.FOCUS_OUT:case input::Kind.CANCEL:case input::Kind.KEYBOARD_LAYOUT:case input::Kind.RESIZE:
            cancel_listener_pending(state);
        default:
    }
}
fn EventResult? Tree.dispatch_event(&self,input::Event event)
{if(validate_tree(self)!.key_consumer)return FRAME_BUSY~;return dispatch_tree_event(self,event);}
fn EventResult? dispatch_tree_event(Tree* self,input::Event event,bool resize_applied=false,bool key_defaults_deferred=false,ElementId captured_origin={},bool initial_propagate=true) @private
{
    State* state=validate_tree(self)!;
    if(state.active || listener_tree_busy(self))return FRAME_BUSY~;
    if(state.listeners){state.listeners.token={};state.listeners.token_used=true;}
    if(!event.valid()||input::file_kind(event.kind))return input::INVALID_EVENT~;
    if(key_defaults_deferred && event.kind!=input::Kind.KEY_DOWN && event.kind!=input::Kind.KEY_UP)return input::INVALID_EVENT~;
    ui::drag::Registry* drag_dispatch;
    if(event.kind==input::Kind.MOVE||event.kind==input::Kind.PRESS||event.kind==input::Kind.RELEASE)drag_dispatch=ui::drag::begin_dispatch(self.app)!;
    defer ui::drag::end_dispatch(drag_dispatch,event.kind==input::Kind.RELEASE);
    if(!has_event_listeners(state))
    {
        track_hit_event(state,event)!;
        defer finish_hit_event(state,event);
        track_cursor_event(state,event)!;
        dispatch_tooltips(state,event)!;
        ui::Action action;
        if(initial_propagate && !key_defaults_deferred && !(resize_applied && event.kind==input::Kind.RESIZE))action=dispatch_default(self,event)!;
        return {.action=action,.propagate=initial_propagate,.consumed=!initial_propagate || (bool)action};
    }
    if(self.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(state.layout_dirty && (event.kind==input::Kind.PRESS || event.kind==input::Kind.RELEASE || event.kind==input::Kind.MOVE || event.kind==input::Kind.WHEEL || event.kind==input::Kind.WHEEL_HORIZONTAL || event.kind==input::Kind.KEY_DOWN || event.kind==input::Kind.KEY_UP || event.kind==input::Kind.MODIFIERS_CHANGED || event.kind==input::Kind.MODIFIERS_SYNC))return STALE_LAYOUT~;
    ListenerTree* runtime=state.listeners;
    if(runtime.serial==ulong::max)return GENERATION_EXHAUSTED~;
    track_hit_event(state,event)!;
    defer finish_hit_event(state,event);
    uint guard=enter_listener_tree(self)!;defer leave_listener_tree(guard);
    defer catch {runtime.token={};runtime.token_used=true;cancel_listener_pending(state);cancel_held(state);}
    track_cursor_event(state,event)!;
    listeners::Routing route={.propagate=initial_propagate};route_listener_event(state,event,&route,captured_origin)!;
    dispatch_tooltips(state,event)!;
    ui::Action action;
    if(route.propagate && !route.default_prevented && !key_defaults_deferred && !(resize_applied && event.kind==input::Kind.RESIZE))action=dispatch_default(self,event)!;
    runtime.token={self.identity,state.committed_epoch,++runtime.serial};runtime.token_kind=event.kind;
    runtime.default_blocked=!route.propagate || route.default_prevented;runtime.token_used=false;
    return {action,route.propagate,route.default_prevented,!route.propagate || route.default_prevented || (bool)action,runtime.token};
}
