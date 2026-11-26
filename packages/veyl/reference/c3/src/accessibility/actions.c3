module accessibility;
import std::math, text::unicode, input;
fn bool zero_position(TextPosition position) @private => position.node==ROOT && !position.character;
fn bool ActionData.valid(self,Action action)
{
    if ((uint)action>21 || (uint)self.kind>8 || (uint)self.unit>1 || (uint)self.hint>5 || self.length>REQUEST_TEXT_LIMIT ||
        !math::is_finite(self.number) || !math::is_finite(self.point.x) || !math::is_finite(self.point.y)) return false;
    if (self.kind!=DataKind.CUSTOM_ACTION && self.custom_id) return false;
    if (self.kind!=DataKind.NUMERIC_VALUE && self.number!=0) return false;
    if (self.kind!=DataKind.SCROLL_TO_POINT && self.kind!=DataKind.SCROLL_OFFSET && (self.point.x || self.point.y)) return false;
    if (self.kind!=DataKind.SCROLL_UNIT && self.unit!=ScrollUnit.ITEM) return false;
    if (self.kind!=DataKind.SCROLL_HINT && self.hint!=ScrollHint.TOP_LEFT) return false;
    if (self.kind!=DataKind.TEXT_SELECTION && (!zero_position(self.selection.anchor) || !zero_position(self.selection.focus))) return false;
    if (self.kind!=DataKind.VALUE && self.length) return false;
    if (self.kind==DataKind.VALUE && !unicode::valid_utf8((String)self.value[:self.length])) return false;
    switch (action)
    {
        case Action.CUSTOM_ACTION: return self.kind==DataKind.CUSTOM_ACTION;
        case Action.REPLACE_SELECTED_TEXT: return self.kind==DataKind.VALUE;
        case Action.SCROLL_DOWN: case Action.SCROLL_LEFT: case Action.SCROLL_RIGHT: case Action.SCROLL_UP:
            return self.kind==DataKind.NONE || self.kind==DataKind.SCROLL_UNIT;
        case Action.SCROLL_INTO_VIEW: return self.kind==DataKind.NONE || self.kind==DataKind.SCROLL_HINT;
        case Action.SCROLL_TO_POINT: return self.kind==DataKind.SCROLL_TO_POINT;
        case Action.SET_SCROLL_OFFSET: return self.kind==DataKind.SCROLL_OFFSET;
        case Action.SET_TEXT_SELECTION: return self.kind==DataKind.TEXT_SELECTION;
        case Action.SET_VALUE: return self.kind==DataKind.VALUE || self.kind==DataKind.NUMERIC_VALUE;
        default: return self.kind==DataKind.NONE;
    }
}
fn ActionData? value_data(String value)
{
    if (value.len>REQUEST_TEXT_LIMIT) return CAPACITY~;
    if (!unicode::valid_utf8(value)) return INVALID_REQUEST~;
    ActionData result={.kind=DataKind.VALUE,.length=(uint)value.len}; foreach (i,byte : value) result.value[i]=byte; return result;
}
fn uint? admit_action(Frame frame,NodeId id,Action action,void* source) @private
{
    Draft* draft=frame_state(frame)!; uint node=frame_node(draft,id)!;
    if ((uint)action>21 || !source) return poison(draft,INVALID_REQUEST)~;
    if (draft.listeners.count==LISTENER_LIMIT) return poison(draft,CAPACITY)~;
    foreach (listener : draft.listeners.items[:draft.listeners.count]) if (listener.payload==source) return poison(draft,INVALID_REQUEST)~;
    return node;
}
fn void? publish_action(Frame frame,NodeId id,Action action,void* capture,void* payload,typeid value_type,DeliverFn deliver,DropFn drop) @private
{
    Draft* draft=frame_state(frame)!; uint node=frame_node(draft,id)!;
    if ((uint)action>21 || !capture || !payload || !deliver || !drop) return poison(draft,INVALID_REQUEST)~;
    if (draft.listeners.count==LISTENER_LIMIT) return poison(draft,CAPACITY)~;
    draft.listeners.items[draft.listeners.count++]={id,action,capture,payload,value_type,deliver,drop};
    draft.snapshot.data.nodes[node].actions|=1U<<(uint)action;
}
fn void*? action_payload(ActionScope scope,typeid value_type) @private
{
    State* state=store_state(scope.store)!;
    if (scope.identity!=scope.store.identity || !state.delivering || scope.serial!=state.invocation ||
        !state.current || state.current.revision!=scope.revision || !scope.listener || scope.listener!=state.running_listener ||
        !state.listeners || scope.listener>state.listeners.count) return STALE_SCOPE~;
    Listener listener=state.listeners.items[scope.listener-1];
    if (listener.value_type!=value_type) return STALE_SCOPE~;
    return listener.payload;
}
fn Dispatch? Store.dispatch(&self,ActionRequest request)
{
    State* state=store_state(self)!;
    if (state.delivering || state.draft) return BUSY~;
    if (!state.current) return NO_SNAPSHOT~;
    uint index=find(&state.current.data,request.target.id);
    if (request.target.tree!=self.identity || request.target.revision!=state.revision || !index ||
        !request.target.incarnation || state.current.data.nodes[index-1].incarnation!=request.target.incarnation) return STALE_NODE~;
    if (!request.data.valid(request.action)) return INVALID_REQUEST~;
    Dispatch result={.target=request.target}; Node* node=&state.current.data.nodes[index-1];
    if (!active(state) || state.needs_initial || !(node.actions&(1U<<(uint)request.action))) return result;
    if (request.action==Action.SET_TEXT_SELECTION && !selection_valid(&state.current.data,node.id,request.data.selection)) return INVALID_REQUEST~;
    if (state.invocation==ulong::max) return GENERATION_EXHAUSTED~;
    ulong serial=++state.invocation; fault error;
    state.delivering=true;
    foreach (i,listener : state.listeners.items[:state.listeners.count])
    {
        if (listener.node!=request.target.id || listener.action!=request.action) continue;
        result.delivered=true; state.running_listener=(uint)i+1;
        if (catch failure=listener.deliver(listener.capture,self,{self,self.identity,serial,state.revision,(uint)i+1},request)) { error=failure; break; }
    }
    state.running_listener=0; state.delivering=false;
    // Callback model effects remain caller effects; publication and capture
    // ownership stay intact on a callback fault. No partial automatic edits.
    if (error) return error~;
    if (result.delivered) return result;
    switch (request.action)
    {
        case Action.CLICK:
            if (node.geometry.present)
            {
                result.fallback=Builtin.CLICK;
                result.logical_point={node.geometry.logical.x+node.geometry.logical.width/2,node.geometry.logical.y+node.geometry.logical.height/2};
            }
        case Action.FOCUS: result.fallback=Builtin.FOCUS;
        case Action.BLUR: result.fallback=Builtin.BLUR;
        default:
    }
    return result;
}
// Source Click fallback is an internal primary single click. This only copies
// C3 input values; the caller's checked UI route decides how to apply them.
fn uint? Dispatch.copy_pointer_events(self,input::Event[] output)
{
    if (self.fallback!=Builtin.CLICK) return 0;
    if (output.len<2) return CAPACITY~;
    float x=(float)self.logical_point.x; float y=(float)self.logical_point.y;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_REQUEST~;
    input::Event down={.kind=input::Kind.PRESS,.x=x,.y=y,.button=input::MouseButton.LEFT,.click_count=1};
    input::Event up={.kind=input::Kind.RELEASE,.x=x,.y=y,.button=input::MouseButton.LEFT,.click_count=1};
    output[0]=down; output[1]=up; return 2;
}
