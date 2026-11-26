// ExternalPaths subset of pinned GPUI Window/Div file-drop routing, Zed
// f0d896f2, Apache-2.0. No outbound or arbitrary internal drag value is claimed.
module ui::elements;
import input,input::listeners @public,gpui,ui;
alias files_listeners=module input::listeners;
struct FileSession @private {ulong window,session;input::FilePaths paths;}
fn void close_file_drop(State* state) @private{if(state.file_drop){mem::free(state.file_drop);state.file_drop=null;}}
fn Element? Element.on_file_drop(self,files_listeners::Listener listener)
{if(listener.spec()!.kind!=files_listeners::Kind.FILE_DROP)return INVALID_ELEMENT~;return self.listen(listener);}
fn void? route_file_listener(State* state,input::Event event,files_listeners::Kind kind,files_listeners::Routing* route) @private
{
    if(!state.listeners)return;ListenerBank* bank=state.listeners.current;
    for(uint ordinal=0;ordinal<bank.count;ordinal++){
        ListenerNode* node=&bank.nodes[bank.order[bank.count-ordinal-1]];if(!node.enabled)continue;
        if(kind!=files_listeners::Kind.FILE_EXIT&&!node.hit.contains(event.x,event.y))continue;
        foreach(listener:node.owners.items[:node.owners.count]){
            if(listener.spec()!.kind!=kind)continue;
            bool accepted=files_listeners::invoke(listener,route,listener_event(node,event,kind,files_listeners::Phase.BUBBLE))!;
            // Source takes active_drag before can_drop: rejection consumes the
            // external session too; it cannot fall through to a parent drop.
            if(kind==files_listeners::Kind.FILE_DROP){if(accepted)route.propagate=false;return;}
            if(!route.propagate)return;
        }
    }
}
// Host batches already contain logical coordinates. Standalone callers must
// normalize native coordinates once before Tree dispatch, as for mouse input.
fn EventResult? Tree.dispatch_batch_event(&self,input::Batch* batch,uint index)
{
    if(!batch||batch.count>input::CAPACITY||index>=batch.count)return input::INVALID_EVENT~;
    input::Event event=batch.storage[index];if(!input::file_kind(event.kind))return self.dispatch_event(event);
    return dispatch_file_event(self,event,&batch.files);
}
fn EventResult? dispatch_file_event(Tree* tree,input::Event event,input::FilePaths* paths) @private
{
    State* state=validate_tree(tree)!;
    if(state.active||listener_tree_busy(tree))return FRAME_BUSY~;
    if(state.listeners){state.listeners.token={};state.listeners.token_used=true;}
    if(!event.valid()||!input::file_kind(event.kind))return input::INVALID_EVENT~;
    if(tree.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(state.layout_dirty&&event.kind!=input::Kind.FILE_EXIT)return STALE_LAYOUT~;
    if(event.kind==input::Kind.FILE_ENTER){
        if(!paths||!paths.valid()||event.file_first>paths.count||event.file_count>paths.count-event.file_first)return input::INVALID_EVENT~;
        FileSession* candidate=mem::new(FileSession);defer catch mem::free(candidate);
        candidate.window=event.file_window;candidate.session=event.file_session;
        foreach(span:paths.spans[event.file_first:event.file_count])candidate.paths.append((String)paths.bytes[span.offset:span.length])!;
        close_file_drop(state);state.file_drop=candidate;
        cancel_listener_pending(state);cancel_held(state);
    }
    FileSession* session=state.file_drop;
    if(!session||session.window!=event.file_window||session.session!=event.file_session)return {.propagate=true};
    uint guard=enter_listener_tree(tree)!;defer leave_listener_tree(guard);
    defer catch {cancel_listener_pending(state);cancel_held(state);}
    bool terminal=event.kind==input::Kind.FILE_SUBMIT||event.kind==input::Kind.FILE_EXIT;
    if(terminal)state.file_drop=null;defer if(terminal)mem::free(session);
    files_listeners::Routing route={.propagate=true,.files=&session.paths};
    if(event.kind==input::Kind.FILE_EXIT){route_file_listener(state,event,files_listeners::Kind.FILE_EXIT,&route)!;tree.app.invalidate()!;return {.propagate=route.propagate,.default_prevented=route.default_prevented};}
    input::Event mouse={.kind=event.kind==input::Kind.FILE_SUBMIT ? input::Kind.RELEASE:input::Kind.MOVE,.x=event.x,.y=event.y};
    if(event.kind==input::Kind.FILE_SUBMIT){
        mouse.button=input::MouseButton.LEFT;mouse.click_count=1;
        route_file_listener(state,event,files_listeners::Kind.FILE_DROP,&route)!;
    }else{
        mouse.pressed_button=input::MouseButton.LEFT;
        route_file_listener(state,event,files_listeners::Kind.FILE_OVER,&route)!;
    }
    if(route.propagate&&state.listeners)route_listener_event(state,mouse,&route)!;
    ui::Action action;if(route.propagate&&!route.default_prevented)action=dispatch_default(tree,mouse)!;
    tree.app.invalidate()!;
    return {.action=action,.propagate=route.propagate,.default_prevented=route.default_prevented,.consumed=!route.propagate||route.default_prevented||(bool)action};
}
