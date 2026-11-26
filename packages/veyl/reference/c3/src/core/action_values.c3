// Selected Action boxed_clone / partial_eq / Any and ActionRegistry contracts,
// Zed f0d896f2c18a543335eb155f729d36b624695591 action.rs, Apache-2.0.
// C3 adaptation: explicit main-thread App service, checked leases and scopes.
// Assignment retains nothing. Keep the App address stable through checked use.
module gpui;
import ownership,ownership::bounded_lease @public;

excuse { STALE_ACTION, ACTION_TYPE_MISMATCH, ACTION_CATALOG_CLOSED,
         ACTION_DUPLICATE, ACTION_INVALID_NAME, ACTION_NO_JSON, ACTION_NOT_FOUND,
         ACTION_JSON_TYPE, ACTION_JSON_FIELD, ACTION_BUILD_ERROR }
const ACTION_TYPE_LIMIT=64;
const ACTION_VALUE_LIMIT=128;
const ACTION_NAME_LIMIT=192;
struct ActionType {App* app;ulong identity;uint index;typeid concrete;}
alias ActionPayloadClone @private=fn void*?(void* payload);
alias ActionPayloadEqual @private=fn bool(void* left,void* right);
alias ActionPayloadDrop @private=fn void(void* payload);
struct ActionOps @private
{ActionPayloadClone clone;ActionPayloadEqual equals;ActionPayloadDrop drop;}
struct ActionRecord @private {ActionType type;void* payload;}
alias ActionLeases @private=ownership::bounded_lease::Registry{ActionRecord,128,512};
alias ActionLease @private=ownership::bounded_lease::Owner{ActionRecord,128,512};
alias ActionWeakLease @private=ownership::bounded_lease::Weak{ActionRecord,128,512};
struct ActionOwner {App* app;ulong identity;ActionLease lease;}
struct WeakAction {App* app;ulong identity;ActionWeakLease lease;}
struct ActionScope @private {ulong generation;bool active;}
struct ActionViewToken @private {ActionOwner pin;ulong generation;uint scope;}
struct ActionView {ActionViewToken token;}

fn void? validate_action_catalog(App* app,ulong identity) @private
{
    validate_app(app)!;
    if(app.identity!=identity || !app.action_catalog || app.action_catalog.closed)return ACTION_CATALOG_CLOSED~;
}
fn ActionDeclaration*? action_declaration(ActionType type) @private
{
    validate_action_catalog(type.app,type.identity)!;
    if(!type.index || type.index>type.app.action_catalog.type_count)return STALE_ACTION~;
    ActionDeclaration* entry=&type.app.action_catalog.types[type.index-1];
    if(entry.concrete!=type.concrete)return ACTION_TYPE_MISMATCH~;
    return entry;
}
fn ActionRecord*? action_record(ActionOwner owner) @private
{
    validate_action_catalog(owner.app,owner.identity)!;
    if(owner.lease.registry!=&owner.app.action_catalog.values)return STALE_ACTION~;
    return bounded_lease::access{ActionRecord,128,512}(owner.lease);
}
fn void ActionRecord.dispose(&self)
{
    ActionDeclaration* declaration=action_declaration(self.type)!!;
    declaration.ops.drop(self.payload);detach_resource(self.type.app);*self={};
}
fn ActionOwner? admit_action(ActionType type,void* payload) @private
{
    (void)action_declaration(type)!;attach_resource(type.app)!;
    ActionLease? result=type.app.action_catalog.values.new({type,payload});
    if(catch error=result){detach_resource(type.app);return error~;}
    return {type.app,type.identity,result};
}
fn ActionOwner? pin_action(ActionOwner owner) @private
{(void)action_record(owner)!;return {owner.app,owner.identity,owner.lease.clone()!};}
// Public clone calls the concrete payload's semantic clone, never lease.clone.
fn ActionOwner? ActionOwner.clone(self) @nodiscard
{
    ActionOwner pin=pin_action(self)!;defer pin.release()!!;
    ActionRecord* record=action_record(pin)!;
    ActionType type=record.type;
    ActionOps ops=action_declaration(record.type)!.ops;
    void* payload=ops.clone(record.payload)!;defer catch ops.drop(payload);
    return admit_action(type,payload);
}
fn ActionOwner ActionOwner.take(&self) @nodiscard {ActionOwner result=*self;*self={};return result;}
fn void? ActionOwner.release(&self)
{(void)action_record(*self)!;self.lease.release()!;*self={};}
fn ActionType? ActionOwner.action_type(self)=>action_record(self)!.type;
fn typeid? ActionOwner.concrete_type(self)=>action_record(self)!.type.concrete;
fn String? ActionOwner.name_copy(self,Allocator allocator)
{return action_declaration(action_record(self)!.type)!.name.copy(allocator);}
fn bool? ActionOwner.equals(self,ActionOwner other)
{
    ActionOwner left_pin=pin_action(self)!;defer left_pin.release()!!;
    ActionOwner right_pin=pin_action(other)!;defer right_pin.release()!!;
    ActionRecord* left=action_record(left_pin)!;ActionRecord* right=action_record(right_pin)!;
    if(left.type.concrete!=right.type.concrete)return false;
    return action_declaration(left.type)!.ops.equals(left.payload,right.payload);
}
fn WeakAction? ActionOwner.downgrade(self)
{(void)action_record(self)!;return {self.app,self.identity,self.lease.downgrade()!};}
// A weak upgrade pins the original value; it does not perform boxed_clone.
fn ActionOwner? WeakAction.upgrade(self)
{
    validate_action_catalog(self.app,self.identity)!;
    if(self.lease.registry!=&self.app.action_catalog.values)return STALE_ACTION~;
    return {self.app,self.identity,self.lease.upgrade()!};
}
fn ActionView? begin_action_view(ActionOwner owner) @private
{
    ActionOwner pin=pin_action(owner)!;defer catch pin.release()!!;
    foreach(i,&scope:owner.app.action_catalog.scopes)
    {
        if(scope.active || scope.generation==ulong::max)continue;
        scope.generation++;scope.active=true;return {{pin,scope.generation,(uint)i+1}};
    }
    return CAPACITY~;
}
fn ActionRecord*? action_view_record(ActionView view) @private
{
    ActionViewToken token=view.token;
    (void)action_record(token.pin)!;
    if(!token.scope || token.scope>LIMIT)return STALE_ACTION~;
    ActionScope* scope=&token.pin.app.action_catalog.scopes[token.scope-1];
    if(!scope.active || scope.generation!=token.generation)return STALE_ACTION~;
    return action_record(token.pin);
}
fn void end_action_view(ActionView* view) @private
{view.token.pin.app.action_catalog.scopes[view.token.scope-1].active=false;view.token.pin.release()!!;*view={};}
fn typeid? ActionView.concrete_type(self)=>action_view_record(self)!.type.concrete;
macro void? @with_action(ActionOwner owner;@body(ActionView view))
{ActionView view=begin_action_view(owner)!;defer end_action_view(&view);@body(view);}
