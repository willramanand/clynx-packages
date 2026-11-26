module ui::elements;
import ui::drag @public,gpui @public,ui::views @public,ui,std::math;
fn bool? Frame.mount_drag_preview(self,Node parent,Key key){
 State* state=require_phase(self,Phase.BUILD)!;(void)validate_node(self,parent)!;confine_tooltip(state,parent.index)!;
 if(parent.index||state.drag_preview_root||state.drag_preview_registry)return INVALID_ELEMENT~;
 ui::drag::Registry* registry=ui::drag::from_app(self.tree.app)!;if(!registry||!registry.active)return false;
 if(registry.previewing||registry.cleanup||registry.dispatching)return ui::drag::DRAG_BUSY~;
 ui::drag::Session* session=registry.active;
 views::AnyView pin=session.preview.view.clone()!;defer pin.dispose();
 ui::drag::Point position={state.pointer.x-session.cursor_offset.x,state.pointer.y-session.cursor_offset.y};
 if(state.cursors)position={state.cursors.x-session.cursor_offset.x,state.cursors.y-session.cursor_offset.y};
 if(!math::is_finite(position.x)||!math::is_finite(position.y))return ui::drag::INVALID_DRAG~;
 Element description=box(key,session.preview.size.height).width(px(session.preview.size.width)).column(0,0).absolute().left(px(0)).top(px(0));description.height_size=px(session.preview.size.height);
 registry.previewing++;state.drag_preview_registry=registry;
 Node root=pin.mount(self,parent,description)!;self.defer_draw(root)!;
 state.drag_preview_position=position;state.drag_preview_root=root.index+1;return true;
}
fn void end_drag_preview(State* state) @private {if(state.drag_preview_registry){state.drag_preview_registry.previewing--;state.drag_preview_registry=null;}}
fn bool terminal_drag_node(State* state,uint index) @private {
 if(!state.drag_preview_root)return false;uint root=state.drag_preview_root-1;
 return root==index||path_ancestor(&state.nodes[root].path,&state.nodes[index].path);
}
