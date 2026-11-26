module ui::input_handler;
import gpui @public,ownership,ownership::lease @public,ui,text::unicode;
fn void? registry_ok(Registry* registry) @private
{if(!registry||!registry.anchor||registry.closed)return REGISTRY_CLOSED~;if(registry.anchor!=registry)return ownership::REGISTRY_MOVED~;gpui::validate_app(registry.app)!;if(registry.app.identity!=registry.app_identity)return gpui::WRONG_APP~;}
fn Data*? data(Handler handler) @private
{registry_ok(handler.registry)!;if(handler.token.registry!=&handler.registry.leases)return ownership::STALE_HANDLE~;return lease::access{Resource}(handler.token)!.data;}
fn void? Registry.init(&self,gpui::App* app)
{if(self.anchor)return gpui::ALREADY_INITIALIZED~;gpui::attach_resource(app)!;self.anchor=self;self.app=app;self.app_identity=app.identity;}
fn void? Registry.close(&self)
{registry_ok(self)!;if(self.running||self.cleanup)return HANDLER_BUSY~;self.leases.close()!;self.closed=true;gpui::detach_resource(self.app);}
fn void Registry.dispose(&self){if(self.anchor&&!self.closed)self.close()!!;}
fn void Resource.dispose(&self)
{Data* value=self.data;Registry* registry=value.registry;registry.cleanup++;bool previous=registry.app.global_mutating;registry.app.global_mutating=true;value.drop(value.capture);mem::free(value);*self={};registry.app.global_mutating=previous;registry.cleanup--;}
fn void? Handler.validate(self){(void)data(self)!;}
fn Handler? Handler.clone(self){(void)data(self)!;return {self.registry,self.token.clone()!};}
fn Handler Handler.take(&self){Handler result=*self;*self={};return result;}
fn void? Handler.release(&self){(void)data(*self)!;self.token.release()!;*self={};}
fn void Handler.dispose(&self){if(self.registry)self.release()!!;}
fn WeakHandler? Handler.downgrade(self){(void)data(self)!;return {self.registry,self.token.downgrade()!};}
fn Handler? WeakHandler.upgrade(self)
{registry_ok(self.registry)!;if(self.token.registry!=&self.registry.leases)return ownership::STALE_HANDLE~;return {self.registry,self.token.upgrade()!};}
fn bool? Handler.same(self,Handler other)
{if(!self.registry||!other.registry)return !self.registry&&!other.registry;return data(self)! == data(other)!;}
fn void? admit(Registry* registry,void* source) @private
{registry_ok(registry)!;if(!source)return gpui::INVALID_CALLBACK~;if(registry.cleanup||registry.app.global_mutating)return gpui::GLOBAL_BUSY~;foreach(slot:registry.leases.slots)if(slot.alive&&slot.value.data.payload==source)return gpui::BORROW_CONFLICT~;}
fn Handler? publish(Registry* registry,void* capture,void* payload,typeid value_type,DeliverFn deliver,DropFn drop) @private
{Data* value=mem::new(Data);defer catch mem::free(value);*value={registry,capture,payload,value_type,deliver,drop};return {registry,registry.leases.new((Resource){value})!};}
fn Registry*? scope_registry(Scope scope) @private
{Registry* registry=scope.registry;registry_ok(registry)!;if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;if(!registry.running||!registry.reply||registry.serial!=scope.serial)return STALE_SCOPE~;return registry;}
fn void*? scope_payload(Scope scope,typeid value_type) @private
{Registry* registry=scope_registry(scope)!;if(registry.running.value_type!=value_type)return STALE_SCOPE~;return registry.running.payload;}
fn void? Control.accept(self,bool accepted=true)
{Registry* registry=scope_registry(self.scope)!;registry.reply.accepted=accepted;registry.reply.present=true;}
fn void? Control.selected(self,Utf16Range range,bool reversed=false)
{Registry* registry=scope_registry(self.scope)!;if(!range.valid()){registry.failure=INVALID_REPLY;return INVALID_REPLY~;}registry.reply.selection={range,reversed};registry.reply.present=true;}
fn void? Control.range(self,Utf16Range range)
{Registry* registry=scope_registry(self.scope)!;if(!range.valid()){registry.failure=INVALID_REPLY;return INVALID_REPLY~;}registry.reply.range=range;registry.reply.present=true;}
fn void? Control.text(self,String text,Utf16Range adjusted)
{
    Registry* registry=scope_registry(self.scope)!;Reply* reply=registry.reply;
    if(!adjusted.valid()||!unicode::valid_utf8(text)||text.len>TEXT_LIMIT){registry.failure=INVALID_REPLY;return INVALID_REPLY~;}
    if(text.len>reply.output.len){registry.failure=OUTPUT_FULL;return OUTPUT_FULL~;}
    foreach(i,value:text)reply.output[i]=value;reply.written=(uint)text.len;reply.range=adjusted;reply.present=true;
}
fn void? Control.bounds(self,ui::Rect bounds)
{Registry* registry=scope_registry(self.scope)!;if(!valid_rect(bounds)){registry.failure=INVALID_REPLY;return INVALID_REPLY~;}registry.reply.bounds=bounds;registry.reply.present=true;}
fn void? Control.rectangles(self,ui::Rect[] rectangles)
{Registry* registry=scope_registry(self.scope)!;if(rectangles.len>64){registry.failure=OUTPUT_FULL;return OUTPUT_FULL~;}foreach(rect:rectangles)if(!valid_rect(rect)){registry.failure=INVALID_REPLY;return INVALID_REPLY~;}foreach(i,rect:rectangles)registry.reply.rectangles[i]=rect;registry.reply.count=(uint)rectangles.len;registry.reply.present=true;}
fn void? Control.index(self,uint index)
{Registry* registry=scope_registry(self.scope)!;registry.reply.index=index;registry.reply.present=true;}
fn void? invoke(Handler handler,Request request,Reply* output) @private
{
    Data* value=data(handler)!;Registry* registry=handler.registry;
    if(!output||!request.valid())return INVALID_REQUEST~;
    if(registry.running||registry.cleanup)return HANDLER_BUSY~;
    if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(registry.serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    Handler pin=handler.clone()!;defer pin.dispose();
    sz capacity=output.output.len>TEXT_LIMIT?TEXT_LIMIT:output.output.len;
    char[] staged=mem::new_array(char,capacity);defer mem::free(staged);
    Reply reply={.output=staged};registry.running=value;registry.reply=&reply;registry.failure={};registry.serial++;
    defer {registry.running=null;registry.reply=null;registry.failure={};}
    value.deliver(value.capture,registry.app,{registry,registry.serial},request)!;
    if(registry.failure)return registry.failure~;
    foreach(i,byte:staged[:reply.written])output.output[i]=byte;
    reply.output=output.output;*output=reply;
}
