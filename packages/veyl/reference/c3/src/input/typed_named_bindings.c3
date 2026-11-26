// Selected Zed f0d896f2c18a543335eb155f729d36b624695591 contracts:
// keymap.rs:30-46 canonical-name Unbind, :93-138 payload inspection,
// :160-280 depth/source/registration precedence; binding.rs:20-28 boxed_clone.
// Apache-2.0. Original bounded C3 adapter; context parsing/depth/coverage and
// ordered physical resolution reuse the existing input modules.
// Assignment retains nothing. Explicit clone/take/release; private Window transport below.
module input::typed_named_bindings;
import gpui,gpui::action,gpui::action_transport,input::bindings,input::bindings_transport,input::typed_bindings,input::context,input::keyboard,platform;
alias b=module input::bindings;
alias t=module input::typed_bindings;
struct Slot @private {t::Value value;String name;bool used;}
ulong next_map_identity @private=1;
// Address-stable owning map. Checked anchor rejects plain assigned copies before
// touching their names, including maps that contain only Unbind controls.
struct NamedKeymap {b::NamedKeymap routing;Slot[b::LIMIT] slots;NamedKeymap* anchor;ulong identity;uint thread;bool busy;}
struct BindingSpec {t::Value action;String condition;uint source;bool repeatable;}
struct ResolvedKeymap {t::Keymap map;b::ScopePath scopes;b::ContextPath contexts;ulong revision,source_identity;NamedKeymap* source;}
// Inspection metadata contains no action lease. action_at explicitly clones.
struct BindingInfo {b::Sequence keys;input::context::Predicate predicate;uint registration,source;bool conditional,repeatable;b::LogicalKeys logical;input::keyboard::Policy policy;}
struct Inspection {BindingInfo[b::LIMIT] storage;uint count;ulong revision;}
fn void? NamedKeymap.validate(&self)
{
    if(!self)return b::INVALID_MAP~;
    if(self.anchor && self.anchor!=self)return gpui::STORE_MOVED~;
    if((self.anchor!=null)!= (self.identity!=0) || (self.anchor!=null)!=(self.thread!=0) ||
        (!self.anchor && self.routing.count) || self.busy || !self.routing.valid())return b::INVALID_MAP~;
    if(self.thread && self.thread!=platform::thread_id())return gpui::WRONG_THREAD~;
    bool[b::LIMIT] used;
    foreach(rule:self.routing.entries[:self.routing.count])
    {
        if(rule.kind==b::RuleKind.NO_ACTION)continue;
        uint slot=(uint)rule.action;
        if(!slot || slot>b::LIMIT || used[slot-1] || !self.slots[slot-1].used)return b::INVALID_MAP~;
        used[slot-1]=true;
        if(rule.kind==b::RuleKind.ACTION){self.slots[slot-1].value.validate()!;}
        else if(self.slots[slot-1].value.kind!=t::ValueKind.NONE || !self.slots[slot-1].name.len)return b::INVALID_MAP~;
    }
    foreach(i,slot:self.slots)if(slot.used!=used[i])return b::INVALID_MAP~;
}
fn void drop_slots(NamedKeymap* map) @private
{
    foreach(&slot:map.slots)
    {if(slot.value.kind!=t::ValueKind.NONE)slot.value.release()!!;mem::free(slot.name);*slot={};}
}
fn void? NamedKeymap.release(&self) {self.validate()!;self.busy=true;drop_slots(self);*self={};}
fn void? NamedKeymap.take_into(&self,NamedKeymap* destination)
{
    self.validate()!;if(!destination || destination==self || destination.routing.count)return b::INVALID_MAP~;
    destination.validate()!;*destination=*self;if(destination.anchor)destination.anchor=destination;*self={};
}
fn ulong? fresh_identity() @private
{if(next_map_identity==ulong::max)return gpui::GENERATION_EXHAUSTED~;return next_map_identity++;}
fn void? NamedKeymap.clone(&self,NamedKeymap* output)
{
    self.validate()!;if(!output || output==self || output.routing.count)return b::INVALID_MAP~;
    output.validate()!;self.busy=true;defer self.busy=false;
    NamedKeymap* stage=mem::new(NamedKeymap);defer mem::free(stage);defer catch drop_slots(stage);
    stage.routing=self.routing;stage.thread=self.thread;
    foreach(i,slot:self.slots)if(slot.used)
    {
        stage.slots[i].used=true;stage.slots[i].name=slot.name.copy(mem);
        if(slot.value.kind!=t::ValueKind.NONE)stage.slots[i].value=slot.value.clone()!;
    }
    if(self.anchor){stage.identity=fresh_identity()!;stage.anchor=output;}
    *output=*stage;*stage={};
}
fn uint free_slot(NamedKeymap* map) @private
{foreach(i,slot:map.slots)if(!slot.used)return (uint)i;return b::LIMIT;}
struct Pattern @private {b::Stroke[] keys;String source;platform::OperatingSystem os;input::keyboard::Policy policy;bool logical;}
fn uint? add_rule(NamedKeymap* map,Pattern pattern,BindingSpec spec,b::RuleKind kind,String target,uint replace=b::LIMIT) @private
{
    map.validate()!;
    if(replace!=b::LIMIT && replace>=map.routing.count)return b::INVALID_BINDING~;
    if(map.routing.revision==ulong::max)return b::REVISION_EXHAUSTED~;
    if(pattern.logical){(void)b::logical_keys(pattern.source,pattern.os)!;}else{(void)b::sequence(pattern.keys)!;}
    if(kind==b::RuleKind.ACTION)spec.action.validate()!;
    if(kind==b::RuleKind.UNBIND && !target.len)return b::INVALID_BINDING~;
    // Preflight before user clone callbacks. Replacement is newest registration.
    b::NamedKeymap* routing=mem::new(b::NamedKeymap);defer mem::free(routing);*routing=map.routing; routing.revision=0;
    uint slot=free_slot(map);
    if(replace!=b::LIMIT)
    {
        uint prior=(uint)routing.entries[replace].action;
        if(prior)slot=prior-1;
        routing.remove_at(replace)!;
    }
    if(kind!=b::RuleKind.NO_ACTION && slot==b::LIMIT)return b::CAPACITY~;
    b::BindingSpec rule={.action=kind==b::RuleKind.NO_ACTION ? (action::Id)0 : (action::Id)(slot+1),
        .condition=spec.condition,.kind=kind,.source=spec.source,.repeatable=kind==b::RuleKind.ACTION && spec.repeatable};
    uint index=pattern.logical ? routing.add_logical_binding(pattern.source,rule,pattern.os,pattern.policy)! : routing.add_binding(pattern.keys,rule)!;
    // Publish replacement as one mutation, including the revision boundary.
    routing.revision=map.routing.revision+1;
    Slot candidate;defer {if(candidate.value.kind!=t::ValueKind.NONE)candidate.value.release()!!;mem::free(candidate.name);}
    map.busy=true;defer map.busy=false;
    if(kind==b::RuleKind.ACTION)
    {
        candidate.value=spec.action.clone()!;
        if(candidate.value.kind==t::ValueKind.TYPED)candidate.name=candidate.value.typed.name_copy(mem)!;
        candidate.used=true;
    }
    else if(kind==b::RuleKind.UNBIND)candidate={.name=target.copy(mem),.used=true};
    if(replace!=b::LIMIT)
    {
        uint prior=(uint)map.routing.entries[replace].action;
        if(prior)
        {Slot* old=&map.slots[prior-1];if(old.value.kind!=t::ValueKind.NONE)old.value.release()!!;mem::free(old.name);*old={};}
    }
    if(!map.anchor){map.identity=fresh_identity()!;map.anchor=map;}
    map.routing=*routing;map.thread=platform::thread_id();
    if(kind!=b::RuleKind.NO_ACTION){map.slots[slot]=candidate;candidate={};}
    return index;
}
fn uint? NamedKeymap.add_binding(&self,b::Stroke[] keys,BindingSpec spec)
{return add_rule(self,{.keys=keys},spec,b::RuleKind.ACTION,"");}
fn uint? NamedKeymap.replace_at(&self,uint index,b::Stroke[] keys,BindingSpec spec)
{return add_rule(self,{.keys=keys},spec,b::RuleKind.ACTION,"",index);}
fn uint? NamedKeymap.add_unbind(&self,b::Stroke[] keys,String canonical_name,String condition="",uint source=0)
{return add_rule(self,{.keys=keys},{.condition=condition,.source=source},b::RuleKind.UNBIND,canonical_name);}
fn uint? NamedKeymap.add_no_action(&self,b::Stroke[] keys,String condition="",uint source=0)
{return add_rule(self,{.keys=keys},{.condition=condition,.source=source},b::RuleKind.NO_ACTION,"");}
fn void? NamedKeymap.remove_at(&self,uint index)
{
    self.validate()!;if(index>=self.routing.count)return b::INVALID_BINDING~;
    uint slot=(uint)self.routing.entries[index].action;self.routing.remove_at(index)!;
    self.busy=true;defer self.busy=false;
    if(slot){Slot* old=&self.slots[slot-1];if(old.value.kind!=t::ValueKind.NONE)old.value.release()!!;mem::free(old.name);*old={};}
}
fn bool? NamedKeymap.clear(&self)
{self.validate()!;bool changed=self.routing.clear()!;self.busy=true;defer self.busy=false;if(changed)drop_slots(self);return changed;}
fn bool? covers(b::ConditionalRule* control,b::ConditionalRule* binding) @private
{
    if(!control.conditional && !control.numeric)return true;
    if(!binding.conditional && !binding.numeric)return false;
    if(control.numeric)return !binding.conditional && control.numeric==binding.numeric;
    if(!binding.conditional)return false;
    return control.predicate.is_superset(&binding.predicate);
}
fn void? NamedKeymap.bindings_for_action(&self,t::Value action,Inspection* output)
{
    if(!output)return b::INVALID_BINDING~;
    self.validate()!;action.validate()!;self.busy=true;defer self.busy=false;
    Inspection* result=mem::new(Inspection);defer mem::free(result);result.revision=self.routing.revision;
    foreach(i,&rule:self.routing.entries[:self.routing.count])
    {
        if(rule.kind!=b::RuleKind.ACTION || !self.slots[(uint)rule.action-1].value.equals(action)!)continue;
        bool hidden=false;
        foreach(&control:self.routing.entries[i+1:self.routing.count-i-1])
        {
            if(control.kind==b::RuleKind.ACTION || !input::bindings_transport::same_rule_keys(&self.routing,control,rule))continue;
            if(control.kind==b::RuleKind.UNBIND && self.slots[(uint)control.action-1].name!=self.slots[(uint)rule.action-1].name)continue;
            if(covers(control,rule)!){hidden=true;break;}
        }
        if(!hidden)result.storage[result.count++]={.keys=rule.keys,.predicate=rule.predicate,.registration=(uint)i,
            .source=rule.source,.conditional=rule.conditional,.repeatable=rule.repeatable,.logical=rule.logical,.policy=rule.policy};
    }
    *output=*result;
}
fn t::Value? NamedKeymap.action_at(&self,uint registration)
{
    self.validate()!;if(registration>=self.routing.count || self.routing.entries[registration].kind!=b::RuleKind.ACTION)return b::INVALID_BINDING~;
    self.busy=true;defer self.busy=false;
    return self.slots[(uint)self.routing.entries[registration].action-1].value.clone();
}
fn void? append(ResolvedKeymap* stage,b::Binding value) @private
{if(stage.map.routing.count==b::LIMIT)return b::CAPACITY~;stage.map.routing.entries[stage.map.routing.count++]=value;}
// Output must be empty. Failed resolution leaves it empty and the source intact.
// Controls expand to all active payload slots with the same canonical name.
// A nonmatching Unbind uses the reserved routing sentinel LIMIT+1, retaining
// source prefix-control behavior without inventing an action owner.
fn void? NamedKeymap.resolve(&self,b::ScopePath* scopes,ResolvedKeymap* output)
{resolve_owned(self,scopes,output,false)!;}
fn t::Value? pin_payload(t::Value value) @private
{value.validate()!;if(value.kind==t::ValueKind.TYPED)value.typed=action_transport::pin(value.typed)!;return value;}
fn void? resolve_owned(NamedKeymap* self,b::ScopePath* scopes,ResolvedKeymap* output,bool pin) @private
{
    self.validate()!;
    if(!scopes || !scopes.valid() || !output || output.map.routing.count || output.revision)return b::INVALID_BINDING~;
    output.map.validate()!;
    b::ResolvedKeymap* named=mem::new(b::ResolvedKeymap);defer mem::free(named);
    self.routing.resolve(scopes,named)!;
    ResolvedKeymap* stage=mem::new(ResolvedKeymap);defer mem::free(stage);
    defer catch foreach(&value:stage.map.values)if(value.kind!=t::ValueKind.NONE)value.release()!!;
    stage.scopes=*scopes;stage.contexts=named.contexts;stage.revision=self.routing.revision;stage.source=self;stage.source_identity=self.identity;
    stage.map.routing={.ordered=true,.revision=self.routing.revision,.timeout_policy=self.routing.timeout_policy,
        .keyboard=named.map.keyboard,.has_keyboard=named.map.has_keyboard};
    foreach(binding:named.map.entries[:named.map.count])
    {
        if(binding.kind!=b::RuleKind.UNBIND){append(stage,binding)!;continue;}
        bool found=false;
        foreach(target:named.map.entries[:named.map.count])
        {
            if(target.kind!=b::RuleKind.ACTION || self.slots[(uint)target.action-1].name!=self.slots[(uint)binding.action-1].name)continue;
            b::Binding control=binding;control.action=target.action;append(stage,control)!;found=true;
        }
        if(!found){binding.action=(action::Id)(b::LIMIT+1);append(stage,binding)!;}
    }
    // Stage may be structurally incomplete until owners are cloned, so failure
    // cleanup releases only populated values rather than validating the map.
    self.busy=true;defer self.busy=false;
    foreach(binding:stage.map.routing.entries[:stage.map.routing.count])
    {
        if(binding.kind==b::RuleKind.ACTION)stage.map.values[(uint)binding.action-1]=pin ? pin_payload(self.slots[(uint)binding.action-1].value)! : self.slots[(uint)binding.action-1].value.clone()!;
    }
    stage.map.validate()!;*output=*stage;*stage={};
}
fn void? ResolvedKeymap.validate(&self,NamedKeymap* source,b::ScopePath* scopes)
{
    if(!self || !source || !scopes)return b::INVALID_MAP~;
    source.validate()!;self.map.validate()!;
    if(self.source!=source || self.source_identity!=source.identity || source.routing.revision!=self.revision || !self.scopes.same(scopes))return b::INVALID_MAP~;
}
fn void? ResolvedKeymap.release(&self) {self.map.release()!;*self={};}
fn void? ResolvedKeymap.take_into(&self,ResolvedKeymap* destination)
{
    self.map.validate()!;if(!destination || destination==self || destination.map.routing.count || destination.revision)return b::INVALID_MAP~;
    destination.map.validate()!;*destination=*self;*self={};
}

// Internal retained transport; intentionally absent from public reexports.
module input::typed_named_bindings_transport;
import input::typed_named_bindings @public,input::bindings;
fn void? resolve_pin(typed_named_bindings::NamedKeymap* source,bindings::ScopePath* scopes,typed_named_bindings::ResolvedKeymap* output)
{typed_named_bindings::resolve_owned(source,scopes,output,true)!;}
