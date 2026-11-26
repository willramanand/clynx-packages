// Handler owners live in Resource, never in copied measurement Data snapshots.
module ui::list;
import ui::list::callbacks @public,ownership::lease @public,gpui;
alias cb=module ui::list::callbacks;
fn Resource*? writable_resource(State state) @private
{(void)write_access(state)!;return lease::access{Resource}(state.token);}
fn void? State.set_scroll_handler(self,cb::ScrollHandler* source)
{
    Resource* resource=writable_resource(self)!;if(!source)return cb::INVALID_HANDLER~;
    cb::Data* handler=cb::handler_data(source.value)!;
    if(handler.kind!=cb::Kind.SCROLL)return cb::INVALID_HANDLER~;
    if(handler.registry.app!=self.registry.app)return gpui::WRONG_APP~;
    if(handler.registry.running || handler.registry.cleanup)return cb::HANDLER_BUSY~;
    if(resource.scroll.value.registry && resource.scroll.value.registry.running)return cb::HANDLER_BUSY~;
    self.registry.app.invalidate()!;cb::ScrollHandler previous=resource.scroll;resource.scroll=source.take();previous.dispose();
}
fn void? State.set_item_measurement_readiness(self,cb::ReadinessHandler* source)
{
    Resource* resource=writable_resource(self)!;if(!source)return cb::INVALID_HANDLER~;
    cb::Data* handler=cb::handler_data(source.value)!;
    if(handler.kind!=cb::Kind.READINESS)return cb::INVALID_HANDLER~;
    if(handler.registry.app!=self.registry.app)return gpui::WRONG_APP~;
    if(handler.registry.running || handler.registry.cleanup)return cb::HANDLER_BUSY~;
    if(resource.readiness.value.registry && resource.readiness.value.registry.running)return cb::HANDLER_BUSY~;
    self.registry.app.invalidate()!;cb::ReadinessHandler previous=resource.readiness;resource.readiness=source.take();previous.dispose();
}
fn void? State.clear_scroll_handler(self)
{Resource* resource=writable_resource(self)!;if(resource.scroll.value.registry && resource.scroll.value.registry.running)return cb::HANDLER_BUSY~;resource.scroll.dispose();}
fn void? State.clear_item_measurement_readiness(self)
{Resource* resource=writable_resource(self)!;if(resource.readiness.value.registry && resource.readiness.value.registry.running)return cb::HANDLER_BUSY~;self.registry.app.invalidate()!;resource.readiness.dispose();}
fn bool? measurement_ready(Capture* capture,uint index) @private
{
    Resource* resource=lease::access{Resource}(capture.owner.token)!;
    if(!resource.readiness.value.registry)return true;
    if(resource.delivering)return cb::HANDLER_BUSY~;
    resource.delivering=true;defer resource.delivering=false;
    return cb::invoke(resource.readiness.value,{},index);
}
