// Owned logical actions reuse the existing source-backed Windows layout mapper.
// Selected Zed f0d896f2c18a543335eb155f729d36b624695591 keyboard/keymap
// contracts (Apache-2.0); no layout handles or implicit action ownership escape.
module input::typed_named_bindings;
import input::bindings,input::keyboard,platform,gpui;
alias b=module input::bindings;
alias kb=module input::keyboard;
fn bool? NamedKeymap.set_keyboard(&self,kb::Snapshot* snapshot)
{
    self.validate()!;
    b::NamedKeymap* candidate=mem::new(b::NamedKeymap);defer mem::free(candidate);*candidate=self.routing;
    if(!candidate.set_keyboard(snapshot)!)return false;
    ulong identity=self.anchor?self.identity:fresh_identity()!;
    self.routing=*candidate;self.anchor=self;self.identity=identity;self.thread=platform::thread_id();return true;
}
fn bool? NamedKeymap.suspend_keyboard(&self)
{
    self.validate()!;
    b::NamedKeymap* candidate=mem::new(b::NamedKeymap);defer mem::free(candidate);*candidate=self.routing;
    if(!candidate.suspend_keyboard()!)return false;
    ulong identity=self.anchor?self.identity:fresh_identity()!;
    self.routing=*candidate;self.anchor=self;self.identity=identity;self.thread=platform::thread_id();return true;
}
// Capture failure disables logical matching before propagating the fault. Keep
// registrations for recovery; physical bindings continue through the same map.
fn bool? NamedKeymap.refresh_keyboard(&self)
{return refresh_keyboard_from(self,&kb::capture);}
alias KeyboardCapture @private=fn void?(kb::Snapshot* output);
fn void? capture_keyboard_locked(NamedKeymap* self,kb::Snapshot* output,KeyboardCapture capture) @private
{
    self.busy=true;defer self.busy=false;
    capture(output)!;
    if(!output.valid())return kb::INVALID_LAYOUT~;
}
fn bool? refresh_keyboard_from(NamedKeymap* self,KeyboardCapture capture) @private
{
    self.validate()!;
    if(!capture)return gpui::INVALID_CALLBACK~;
    kb::Snapshot* snapshot=mem::new(kb::Snapshot);defer mem::free(snapshot);
    if(catch error=capture_keyboard_locked(self,snapshot,capture)){(void)self.suspend_keyboard()!;return error~;}
    return self.set_keyboard(snapshot);
}
fn uint? NamedKeymap.add_logical_binding(&self,String keys,BindingSpec spec,platform::OperatingSystem os,kb::Policy policy=kb::Policy.CURRENT_LAYOUT)
{return add_rule(self,{.source=keys,.os=os,.policy=policy,.logical=true},spec,b::RuleKind.ACTION,"");}
fn uint? NamedKeymap.replace_logical_at(&self,uint index,String keys,BindingSpec spec,platform::OperatingSystem os,kb::Policy policy=kb::Policy.CURRENT_LAYOUT)
{return add_rule(self,{.source=keys,.os=os,.policy=policy,.logical=true},spec,b::RuleKind.ACTION,"",index);}
fn uint? NamedKeymap.add_logical_unbind(&self,String keys,String canonical_name,platform::OperatingSystem os,String condition="",uint source=0,kb::Policy policy=kb::Policy.CURRENT_LAYOUT)
{return add_rule(self,{.source=keys,.os=os,.policy=policy,.logical=true},{.condition=condition,.source=source},b::RuleKind.UNBIND,canonical_name);}
fn uint? NamedKeymap.add_logical_no_action(&self,String keys,platform::OperatingSystem os,String condition="",uint source=0,kb::Policy policy=kb::Policy.CURRENT_LAYOUT)
{return add_rule(self,{.source=keys,.os=os,.policy=policy,.logical=true},{.condition=condition,.source=source},b::RuleKind.NO_ACTION,"");}
fn void? NamedKeymap.binding_display(&self,uint registration,b::BindingDisplay* output)
{self.validate()!;self.routing.binding_display(registration,output)!;}

module input::bindings_transport;
import input::bindings @public;
fn bool same_rule_keys(bindings::NamedKeymap* map,bindings::ConditionalRule* a,bindings::ConditionalRule* b)
{return bindings::rule_keys_same(map,a,b);}
