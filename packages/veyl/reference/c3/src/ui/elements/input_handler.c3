// Input provider pins share the existing transactional paint/listener banks;
// cached metadata replay admits fresh pins through owned descriptions.
module ui::elements;
import ui::input_handler @public,gpui,input,input::listeners,text::unicode,ui;
alias ih=module ui::input_handler;
fn Element? Element.handle_input(self,ih::Handler handler)
{handler.validate()!;self.text_input_handler=handler;self.accepts_focus=true;return self;}
fn ih::Handler? clone_input_handler(ih::Handler handler,gpui::App* app) @private
{if(!handler.registry)return {};handler.validate()!;if(handler.registry.app!=app)return gpui::WRONG_APP~;return handler.clone();}
fn bool draft_input_handler(State* state,uint index) @private
{return state.listeners && state.listeners.draft.nodes[index].input_handler.registry!=null;}
fn ListenerNode* input_handler_node(State* state,bool inactive=false) @private
{
    if(!state.listeners || (!inactive&&!state.window_active) || state.layout_dirty)return null;
    ListenerBank* bank=state.listeners.current;
    for(uint ordinal=bank.count;ordinal>0;ordinal--)
    {ListenerNode* node=&bank.nodes[bank.order[ordinal-1]];if(node.enabled&&node.id.equals(state.focused)&&node.input_handler.registry)return node;}
    return null;
}
fn bool? Tree.has_input_handler(&self)
{State* state=validate_tree(self)!;if(state.active)return FRAME_BUSY~;return input_handler_node(state)!=null;}
fn bool? Tree.input_request(&self,ih::Request request,ih::Reply* output,bool inactive=false)
{
    State* state=validate_tree(self)!;if(state.active)return FRAME_BUSY~;
    ListenerNode* node=input_handler_node(state,inactive);if(!node)return false;
    if(!output)return ih::INVALID_REQUEST~;
    uint guard=enter_listener_tree(self)!;defer leave_listener_tree(guard);
    ulong epoch=state.committed_epoch;ElementId focused=state.focused;bool active=state.window_active;
    sz capacity=output.output.len>ih::TEXT_LIMIT?ih::TEXT_LIMIT:output.output.len;
    char[] staged=mem::new_array(char,capacity);defer mem::free(staged);
    ih::Reply reply={.output=staged};
    request.element_bounds=node.bounds;ih::invoke(node.input_handler,request,&reply)!;
    if(state.active||state.layout_dirty||state.committed_epoch!=epoch||state.window_active!=active||!state.focused.equals(focused))return STALE_LAYOUT~;
    foreach(i,byte:staged[:reply.written])output.output[i]=byte;
    reply.output=output.output;*output=reply;return true;
}
fn bool provider_event(input::Event event) @private
{return event.kind==input::Kind.TEXT || event.kind==input::Kind.COMPOSITION_START || event.kind==input::Kind.COMPOSITION_UPDATE || event.kind==input::Kind.COMPOSITION_COMMIT || event.kind==input::Kind.COMPOSITION_END || event.kind==input::Kind.CANCEL || event.kind==input::Kind.FOCUS_OUT || event.kind==input::Kind.RESIZE || event.kind==input::Kind.KEYBOARD_LAYOUT || (event.kind==input::Kind.KEY_DOWN&&event.key_text.mode==input::KeyTextMode.REPLAY&&event.key_text.length);}
fn bool? Tree.dispatch_input_handler(&self,input::Event event,listeners::DefaultToken token={})
{
    if(!event.valid())return input::INVALID_EVENT~;
    if(!provider_event(event) || event.key_text.mode==input::KeyTextMode.PREFER_CHARACTER)return false;
    State* state=validate_tree(self)!;if(state.active)return FRAME_BUSY~;
    bool inactive=event.kind==input::Kind.CANCEL||event.kind==input::Kind.FOCUS_OUT||event.kind==input::Kind.RESIZE||event.kind==input::Kind.KEYBOARD_LAYOUT||event.kind==input::Kind.COMPOSITION_END;
    if(!input_handler_node(state,inactive))return false;
    if(!consume_listener_default(self,token,event.kind)!)return false;
    ih::Request request;char[4] scalar;
    switch(event.kind)
    {
        case input::Kind.TEXT:request.kind=ih::Kind.REPLACE_TEXT;request.text=input::encode(event.scalar,scalar[..])!;
        case input::Kind.KEY_DOWN:request.kind=ih::Kind.REPLACE_TEXT;request.text=event.key_text.value()!;
        case input::Kind.COMPOSITION_START:request.kind=ih::Kind.BEGIN_COMPOSITION;
        case input::Kind.COMPOSITION_UPDATE:
            request.kind=ih::Kind.REPLACE_AND_MARK;request.text=event.composition.value()!;
            uint anchor=unicode::utf16_offset(request.text,event.composition.anchor)!;uint caret=unicode::utf16_offset(request.text,event.composition.caret)!;
            request.selection={anchor<caret?(ih::Utf16Range){anchor,caret}:(ih::Utf16Range){caret,anchor},true};
        case input::Kind.COMPOSITION_COMMIT:request.kind=ih::Kind.REPLACE_TEXT;request.text=event.composition.value()!;
        default:request.kind=ih::Kind.UNMARK;
    }
    ih::Reply reply;(void)self.input_request(request,&reply,inactive)!;
    if(reply.present&&reply.accepted)self.app.invalidate()!;
    return reply.present&&reply.accepted;
}
fn input::TextInput? Tree.provider_text_input(&self)
{
    State* state=validate_tree(self)!;if(state.active)return FRAME_BUSY~;
    ListenerNode* node=input_handler_node(state);if(!node)return {};
    ih::Reply accepts;if(!self.input_request({.kind=ih::Kind.ACCEPTS_INPUT},&accepts)! || !accepts.present || !accepts.accepted)return {};
    ih::Reply marked;(void)self.input_request({.kind=ih::Kind.MARKED_RANGE},&marked)!;
    ih::Reply selected;(void)self.input_request({.kind=ih::Kind.SELECTED_RANGE,.ignore_disabled=true},&selected)!;if(!selected.present)return {};
    // GPUI PlatformInputHandler::compute_ime_candidate_bounds, platform.rs
    // 2175-2222, Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
    // During composition anchor candidates at the start of the caret's visual
    // line within the marked range, rather than moving with each preedit key.
    uint offset=selected.selection.reversed?selected.selection.range.start:selected.selection.range.end;
    if(marked.present)
    {
        offset=marked.range.start;
        uint caret=selected.selection.range.end;
        ih::Reply caret_bounds;(void)self.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{caret,caret},true}},&caret_bounds)!;
        if(caret_bounds.present)
        {
            for(uint index=caret;index>marked.range.start;)
            {
                index--;
                ih::Reply previous;(void)self.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{index,index},true}},&previous)!;
                if(previous.present&&(previous.bounds.y-caret_bounds.bounds.y>0.1f||caret_bounds.bounds.y-previous.bounds.y>0.1f))
                {offset=index+1;break;}
            }
        }
    }
    ih::Reply geometry;(void)self.input_request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{offset,offset},true}},&geometry)!;if(!geometry.present)return {};
    float scale=state.device_scale;ui::Rect bounds=geometry.bounds;
    // Native candidate positioning needs a nonempty caret even when a custom
    // provider reports the conventional zero-width insertion boundary.
    if(!bounds.width)bounds.width=1/scale;
    bounds=bounds.intersection(node.hit)!;
    input::TextInput result={{node.id.tree,node.id.generation,node.id.slot},bounds.x*scale,bounds.y*scale,bounds.width*scale,bounds.height*scale,marked.present};
    if(!result.target.slot || !bounds.width || !bounds.height)return {};
    if(!result.valid())return INVALID_ELEMENT~;return result;
}
