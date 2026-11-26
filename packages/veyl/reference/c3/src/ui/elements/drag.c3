module ui::elements;
import ui::drag @public,input::listeners @public,input,gpui @public,ui,std::math;
alias dr=module ui::drag;alias dl=module input::listeners;
fn Element? Element.on_drag(self,dl::Listener listener){if(listener.spec()!.kind!=dl::Kind.DRAG_START)return INVALID_ELEMENT~;return self.listen(listener);}
fn Element? Element.on_drag_move(self,dl::Listener listener){if(listener.spec()!.kind!=dl::Kind.DRAG_MOVE)return INVALID_ELEMENT~;return self.listen(listener);}
fn Element? Element.on_drop(self,dl::Listener listener){if(listener.spec()!.kind!=dl::Kind.DROP)return INVALID_ELEMENT~;return self.listen(listener);}
fn void? validate_drag_listeners(dl::Set* set) @private {
 uint sources=0;
 foreach(index,listener:set.items[:set.count]){
  dl::Data* data=dl::access(listener)!;
  if(data.spec.kind==dl::Kind.DRAG_START){if(++sources>1||!data.drag_item.registry||dr::access(data.drag_item)!.value_type!=data.drag_type)return INVALID_ELEMENT~;}
  if(data.spec.kind==dl::Kind.DROP)for(uint i=0;i<index;i++){
   dl::Data* prior=dl::access(set.items[i])!;if(prior.spec.kind==dl::Kind.DROP&&prior.drag_type==data.drag_type)return INVALID_ELEMENT~;
  }
 }
}
fn void? drag_node(State* state,ListenerNode* node,input::Event event,dl::Phase phase,dl::Routing* route) @private {
 // External file routing translates to mouse events but owns a separate session.
 if(route.files)return;
 dr::Registry* registry=dr::from_app(state.owner.app)!;if(!registry)return;
 if(!node.enabled)return;
 if(event.kind==input::Kind.MOVE&&phase==dl::Phase.CAPTURE){
  foreach(listener:node.owners.items[:node.owners.count]){
   if(!registry.active)return;dl::Data* data=dl::access(listener)!;
   if(data.spec.kind!=dl::Kind.DRAG_MOVE||data.drag_type!=dr::access(registry.active.value)!.value_type)continue;
   dr::Call call={.registry=registry,.value=registry.active.value.clone()!,.move={event,node.bounds}};defer dr::dispose_call(&call);
   route.drag=&call;defer route.drag=null;(void)dl::invoke(listener,route,listener_event(node,event,dl::Kind.DRAG_MOVE,phase))!;
   if(!route.propagate)return;
  }
 }
 else if(event.kind==input::Kind.MOVE&&phase==dl::Phase.BUBBLE&&node.drag_source&&node.pending&&!node.drag_spent&&!registry.active&&node.down.button==input::MouseButton.LEFT){
  float dx=event.x-node.down.x;float dy=event.y-node.down.y;
  // Pinned Point<Pixels>::magnitude squares/adds asf32 before f64sqrt.
  if(dx*dx+dy*dy<=4)return;
  if(registry.next_session==ulong::max)return gpui::GENERATION_EXHAUSTED~;
  foreach(listener:node.owners.items[:node.owners.count]){
   dl::Data* data=dl::access(listener)!;if(data.spec.kind!=dl::Kind.DRAG_START)continue;
   dr::Call call={.registry=registry,.value=data.drag_item.clone()!,.start={event,node.bounds,{event.x-node.bounds.x,event.y-node.bounds.y}}};defer dr::dispose_call(&call);
   if(!math::is_finite(call.start.cursor_offset.x)||!math::is_finite(call.start.cursor_offset.y))return dr::INVALID_DRAG~;
   node.drag_spent=true;node.pending=false;node.captured_down=false;cancel_held(state);
   route.drag=&call;defer route.drag=null;
   bool delivered=dl::invoke(listener,route,listener_event(node,event,dl::Kind.DRAG_START,phase))!;
   if(!delivered)return;
   if(!dr::valid_preview(&call.preview))return dr::INVALID_DRAG~;
   (void)call.preview.view.validate()!;if(call.preview.view.registry.app!=registry.app)return gpui::WRONG_APP~;
   dr::Session* session=mem::new(dr::Session);
   *session={call.value.take(),call.preview.take(),call.start.cursor_offset,node.drag_cursor,++registry.next_session};
   registry.active=session;registry.app.invalidate()!;route.propagate=false;return;
  }
 }
 else if(event.kind==input::Kind.RELEASE&&phase==dl::Phase.BUBBLE&&registry.active&&node.hit.contains(event.x,event.y)){
  foreach(listener:node.owners.items[:node.owners.count]){
   dl::Data* data=dl::access(listener)!;if(data.spec.kind!=dl::Kind.DROP||data.drag_type!=dr::access(registry.active.value)!.value_type)continue;
   dr::Item pin=registry.active.value.clone()!;
   dr::Session* session=registry.active;registry.active=null;defer dr::drop_session(registry,session);registry.app.invalidate()!;
   dr::Call call={.registry=registry,.value=pin.take(),.drop={event,node.bounds}};defer dr::dispose_call(&call);
   route.drag=&call;defer route.drag=null;
   bool accepted=dl::invoke(listener,route,listener_event(node,event,dl::Kind.DROP,phase))!;
   registry.app.invalidate()!;if(accepted)route.propagate=false;return;
  }
 }
}
