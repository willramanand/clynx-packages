// Retained frame cursor requests follow GPUI window.rs CursorStyleRequest and
// Div style.mouse_cursor, Zed Industries Apache-2.0, pinned f0d896f2.
module ui::elements;
import ui::drag @public,platform::cursor @public,platform::windowing,ui,input,std::math;
alias cursor=module platform::cursor;alias cw=module platform::windowing;
struct CursorRegion @private {ui::Rect bounds;cw::CursorStyle style;}
struct CursorTree @private {
    CursorRegion[] current,draft;uint count,draft_count; // reserved to limits.nodes
    cw::CursorStyle window_style,draft_window_style;bool window_override,draft_window_override,overflow;
    float x,y;bool hovered;
}
fn Element Element.cursor(self,cw::CursorStyle style){self.mouse_cursor={style,true};return self;}
fn Element Element.clear_cursor(self){self.mouse_cursor={};return self;}
fn CursorTree*? ensure_cursors(State* state) @private
{
    if(state.cursors)return state.cursors;
    CursorTree* tree=mem::new(CursorTree);
    defer catch {@stable_release(tree.current,state.limits.nodes);@stable_release(tree.draft,state.limits.nodes);mem::free(tree);}
    @stable_reserve(tree.current,state.limits.nodes)!;@stable_reserve(tree.draft,state.limits.nodes)!;
    state.cursors=tree;return tree;
}
fn void? prepare_cursor_nodes(State* state) @private
{CursorTree* tree=ensure_cursors(state)!;tree.draft_count=0;tree.draft_window_override=false;tree.overflow=false;}
fn void paint_cursor_node(State* state,uint index) @private
{
    NodeData* node=&state.nodes[index];if(!node.style.mouse_cursor.enabled)return;
    CursorTree* tree=state.cursors;if(!tree)return;
    ui::Rect hit=node.bounds.intersection(node.clip_bounds)!!;if(!hit.width||!hit.height)return;
    if(catch @stable_ensure(tree.draft,(sz)tree.draft_count+1,state.limits.nodes)){tree.overflow=true;return;}
    // Cosmetic authored cursor is independent of disabled activation/focus.
    tree.draft[tree.draft_count++]={hit,node.style.mouse_cursor.style};
}
fn void? finish_cursor_nodes(State* state) @private
{if(state.cursors&&state.cursors.overflow)return CAPACITY~;}
fn void commit_cursors(State* state) @private
{if(!state.cursors)return;CursorTree* tree=state.cursors;@stable_swap(tree.current,tree.draft);tree.count=tree.draft_count;tree.window_style=tree.draft_window_style;tree.window_override=tree.draft_window_override;}
fn void abort_cursors(State* state) @private
{if(state.cursors){state.cursors.draft_count=0;state.cursors.draft_window_override=false;state.cursors.overflow=false;}}
fn void close_cursors(State* state) @private
{if(!state.cursors)return;@stable_release(state.cursors.current,state.limits.nodes);@stable_release(state.cursors.draft,state.limits.nodes);mem::free(state.cursors);state.cursors=null;}
fn cw::CursorStyle? Tree.cursor_at(&self,float x,float y)
{
    State* state=validate_tree(self)!;if(state.active)return FRAME_BUSY~;if(!state.committed_epoch||state.layout_dirty)return STALE_LAYOUT~;
    if(!math::is_finite(x)||!math::is_finite(y))return INVALID_ELEMENT~;
    CursorTree* tree=state.cursors;
    if(tree){
        if(tree.window_override)return tree.window_style;
        for(uint i=tree.count;i>0;i--)if(tree.current[i-1].bounds.contains(x,y))return tree.current[i-1].style;
    }
    // C3 compatibility: absent/cleared authored requests retain the original
    // action/editor inference. Explicit requests, including Arrow, win above.
    Hit hit=hit_at(state.hits[:state.hit_count],x,y);
    if(!hit.id.slot)return cw::CursorStyle.ARROW;
    foreach(entry:state.focus_entries[:state.focus_count])
        if(entry.id.equals(hit.id)&&entry.editable)return cw::CursorStyle.IBEAM;
    return hit.action?cw::CursorStyle.POINTING_HAND:cw::CursorStyle.ARROW;
}
fn cursor::Selection? Tree.current_cursor(&self)
{State* state=validate_tree(self)!;if(state.active)return FRAME_BUSY~;if(!state.committed_epoch||state.layout_dirty)return STALE_LAYOUT~;CursorTree* tree=state.cursors;if(!tree||!tree.hovered)return{};platform::cursor::Request drag_cursor=ui::drag::active_cursor(self.app)!;return{drag_cursor.enabled?drag_cursor.style:self.cursor_at(tree.x,tree.y)!,true};}
fn void? track_cursor_event(State* state,input::Event event) @private
{
    bool point=event.kind==input::Kind.MOVE||event.kind==input::Kind.PRESS||event.kind==input::Kind.RELEASE||event.kind==input::Kind.WHEEL||event.kind==input::Kind.WHEEL_HORIZONTAL;
    if(!point&&event.kind!=input::Kind.LEAVE)return;CursorTree* tree=ensure_cursors(state)!;
    bool hovered=event.kind==input::Kind.MOVE?true:event.kind==input::Kind.LEAVE?false:tree.hovered;bool changed=tree.hovered!=hovered||(point&&(tree.x!=event.x||tree.y!=event.y));
    tree.hovered=hovered;if(point){tree.x=event.x;tree.y=event.y;}if(changed)state.owner.app.invalidate()!;
}
// Source unconditional window request wins over all hitbox requests. This
// imperative paint call explicitly disables enclosing render-cache capture;
// replaying pixels alone cannot silently discard a window-wide request.
fn void? CustomContext.window_cursor(self,cw::CursorStyle style)
{
    (void)custom_scope(self)!;if(self.step!=CustomStep.PAINT)return WRONG_PHASE~;if((uint)style>20)return INVALID_ELEMENT~;
    State* state=self.frame.tree.state;CursorTree* tree=ensure_cursors(state)!;tree.draft_window_style=style;tree.draft_window_override=true;
    foreach(index,&node:state.nodes[:state.node_count])if(node.cache.data&&cache_descendant(state,(uint)index,self.index))node.cache.unsupported=true;
}
