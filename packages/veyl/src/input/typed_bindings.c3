// Owned action transport for the bounded C3 physical/numeric-context keymap.
// Selected boxed_clone / partial_eq contracts: Zed
// f0d896f2c18a543335eb155f729d36b624695591, keymap/binding.rs, Apache-2.0.
// Numeric routing slots are private implementation values, never action types.
// Assignment retains nothing; use clone/take/release explicitly.
module input::typed_bindings;
import gpui,gpui::action,gpui::action_transport,input::bindings,input::keyboard;

enum ValueKind { NONE, LEGACY, TYPED }
struct Value { ValueKind kind; action::Id legacy; gpui::ActionOwner typed; }
fn Value? legacy(action::Id id)
{if(!id)return bindings::INVALID_BINDING~;return {.kind=ValueKind.LEGACY,.legacy=id};}
fn Value? typed(gpui::ActionOwner value)
{return {.kind=ValueKind.TYPED,.typed=value.clone()!};}
fn Value? adopt(gpui::ActionOwner* value)
{
    if(!value)return bindings::INVALID_BINDING~;
    (void)value.action_type()!;return {.kind=ValueKind.TYPED,.typed=value.take()};
}
fn void? Value.validate(self)
{
    switch(self.kind)
    {
        case ValueKind.LEGACY: if(!self.legacy || self.typed.app)return bindings::INVALID_BINDING~;
        case ValueKind.TYPED: if(self.legacy)return bindings::INVALID_BINDING~;(void)self.typed.action_type()!;
        default: return bindings::INVALID_BINDING~;
    }
}
fn Value? Value.clone(self)
{self.validate()!;return self.kind==ValueKind.TYPED ? typed(self.typed) : legacy(self.legacy);}
fn Value? pin_value(Value value) @private
{value.validate()!;if(value.kind==ValueKind.TYPED)value.typed=action_transport::pin(value.typed)!;return value;}
fn Value Value.take(&self) {Value result=*self;*self={};return result;}
fn void? Value.release(&self)
{self.validate()!;if(self.kind==ValueKind.TYPED)self.typed.release()!;*self={};}
fn bool? Value.equals(self,Value other)
{
    self.validate()!;other.validate()!;if(self.kind!=other.kind)return false;
    return self.kind==ValueKind.LEGACY ? self.legacy==other.legacy : self.typed.equals(other.typed);
}

struct Keymap { bindings::Keymap routing; Value[bindings::LIMIT] values; }
struct BindingInfo { bindings::Sequence keys; bindings::Context context; bool repeatable; uint registration; bindings::LogicalKeys logical; input::keyboard::Policy policy; }
struct Inspection { BindingInfo[bindings::LIMIT] storage; uint count; ulong revision; }
fn void? Keymap.validate(&self)
{
    if(!self || !self.routing.valid())return bindings::INVALID_MAP~;
    bool[bindings::LIMIT] used;
    foreach(binding:self.routing.entries[:self.routing.count])
    {
        if(binding.kind!=bindings::RuleKind.ACTION)continue;
        uint slot=(uint)binding.action;
        if(!slot || slot>bindings::LIMIT || used[slot-1])return bindings::INVALID_MAP~;
        used[slot-1]=true;self.values[slot-1].validate()!;
    }
    // Ordered named-map controls borrow routing identity, never payload owners.
    foreach(binding:self.routing.entries[:self.routing.count])
        if(binding.kind==bindings::RuleKind.UNBIND &&
            ((uint)binding.action>bindings::LIMIT+1 ||
             ((uint)binding.action<=bindings::LIMIT && !used[(uint)binding.action-1])))return bindings::INVALID_MAP~;
    foreach(i,value:self.values)
        if((value.kind!=ValueKind.NONE)!=used[i])return bindings::INVALID_MAP~;
}
fn void? Keymap.release(&self)
{
    self.validate()!;
    foreach(&value:self.values)if(value.kind!=ValueKind.NONE)value.release()!!;
    *self={};
}
fn Keymap Keymap.take(&self) {Keymap result=*self;*self={};return result;}
fn Keymap? copy_map(Keymap* self,bool semantic) @private
{
    self.validate()!;
    Keymap* result=mem::new(Keymap);defer mem::free(result);
    defer catch foreach(&value:result.values)if(value.kind!=ValueKind.NONE)value.release()!!;
    // Routing has no ownership. Populate owners independently before publication.
    foreach(i,value:self.values)
        if(value.kind!=ValueKind.NONE)result.values[i]=semantic ? value.clone()! : pin_value(value)!;
    result.routing=self.routing;return result.take();
}
fn Keymap? Keymap.clone(&self)
{
    Keymap* snapshot=mem::new(Keymap);defer mem::free(snapshot);
    *snapshot=copy_map(self,false)!;defer snapshot.release()!!;
    return copy_map(snapshot,true);
}
fn bool? Keymap.same(&self,Keymap* other)
{
    self.validate()!;other.validate()!;
    if(!self.routing.same(&other.routing))return false;
    foreach(i,value:self.values)
        if(value.kind!=ValueKind.NONE && !value.equals(other.values[i])!)return false;
    return true;
}
// The map clones its action on successful binding. The caller retains its value.
fn bool? Keymap.bind_sequence(&self,bindings::Stroke[] keys,Value action,bindings::Context context=(bindings::Context)0,bool repeatable=false)
{
    self.validate()!;action.validate()!;
    if(self.routing.ordered)return bindings::INVALID_MAP~;
    bindings::Sequence parsed=bindings::sequence(keys)!;
    uint slot=bindings::LIMIT;bool old_repeatable;
    foreach(binding:self.routing.entries[:self.routing.count])
        if(binding.context==context && binding.sequence.equals(parsed))
        {slot=(uint)binding.action-1;old_repeatable=binding.repeatable;break;}
    if(slot<bindings::LIMIT && old_repeatable==repeatable && self.values[slot].equals(action)!)return false;
    if(slot==bindings::LIMIT)
    {foreach(i,value:self.values)if(value.kind==ValueKind.NONE){slot=(uint)i;break;}}
    if(slot==bindings::LIMIT)return bindings::CAPACITY~;
    if(self.routing.revision==ulong::max)return bindings::REVISION_EXHAUSTED~;
    ulong revision=self.routing.revision;
    Value copy=action.clone()!;defer if(copy.kind!=ValueKind.NONE)copy.release()!!;
    self.validate()!;if(self.routing.revision!=revision)return bindings::INVALID_MAP~;
    // A payload change is a map revision even when its routing slot is stable.
    if(self.values[slot].kind!=ValueKind.NONE)
    {
        foreach(&binding:self.routing.entries[:self.routing.count])
            if((uint)binding.action==slot+1){binding.repeatable=repeatable;break;}
        self.routing.revision++;self.values[slot].release()!!;
    }
    else {(void)self.routing.bind_sequence(keys,(action::Id)(slot+1),context,repeatable)!;}
    self.values[slot]=copy.take();return true;
}
fn bool? Keymap.bind(&self,bindings::Stroke key,Value value,bindings::Context context=(bindings::Context)0,bool repeatable=false)
{bindings::Stroke[1] keys={key};return self.bind_sequence(keys[..],value,context,repeatable);}
fn bool? Keymap.unbind_sequence(&self,bindings::Stroke[] keys,bindings::Context context=(bindings::Context)0)
{
    self.validate()!;bindings::Sequence parsed=bindings::sequence(keys)!;
    if(self.routing.ordered)return bindings::INVALID_MAP~;
    foreach(binding:self.routing.entries[:self.routing.count])
    {
        if(binding.context!=context || !binding.sequence.equals(parsed))continue;
        uint slot=(uint)binding.action-1;
        (void)self.routing.unbind_sequence(keys,context)!;self.values[slot].release()!!;return true;
    }
    return false;
}
fn bool? Keymap.clear(&self)
{
    self.validate()!;bool changed=self.routing.clear()!;
    if(changed)foreach(&value:self.values)if(value.kind!=ValueKind.NONE)value.release()!!;
    return changed;
}
// Inspection checks concrete type and semantic payload equality, never just type.
// Returned metadata owns no action leases; action_at explicitly clones a value.
fn Inspection? Keymap.bindings_for_action(&self,Value action)
{
    self.validate()!;action.validate()!;Inspection result={.revision=self.routing.revision};
    foreach(i,binding:self.routing.entries[:self.routing.count])
        if(binding.kind==bindings::RuleKind.ACTION && self.values[(uint)binding.action-1].equals(action)!)
        {result.storage[result.count++]={.keys=binding.sequence,.context=binding.context,.repeatable=binding.repeatable,.registration=(uint)i,.logical=binding.logical,.policy=binding.policy};}
    return result;
}
fn Value? Keymap.action_at(&self,uint registration)
{
    self.validate()!;if(registration>=self.routing.count)return bindings::INVALID_BINDING~;
    if(self.routing.entries[registration].kind!=bindings::RuleKind.ACTION)return bindings::INVALID_BINDING~;
    return self.values[(uint)self.routing.entries[registration].action-1].clone();
}

// Internal transport namespace, deliberately absent from public reexports.
module input::typed_bindings_transport;
import input::typed_bindings,gpui::action_transport;
fn typed_bindings::Keymap? pin_map(typed_bindings::Keymap* map)
{
    map.validate()!;
    typed_bindings::Keymap* result=mem::new(typed_bindings::Keymap);defer mem::free(result);
    defer catch foreach(&value:result.values)if(value.kind!=typed_bindings::ValueKind.NONE)value.release()!!;
    foreach(i,value:map.values)
    {
        if(value.kind==typed_bindings::ValueKind.TYPED)value.typed=action_transport::pin(value.typed)!;
        result.values[i]=value;
    }
    result.routing=map.routing;return result.take();
}
