module typed_binding_checks;
import gpui,gpui::typed_action,input,input::bindings,input::typed_bindings,ownership,std::io,libc;
alias b=module input::bindings;
alias t=module input::typed_bindings;
struct Trace {uint clones,drops,fail_at;bool fail;}
struct Payload {String text;Trace* trace;}
struct Other {uint number;}
excuse {CLONE_FAULT}
fn bool Payload.equals(self,Payload other)=>self.text==other.text;
fn Payload? Payload.clone(self)
{if(self.trace.fail || (self.trace.fail_at && self.trace.clones+1==self.trace.fail_at))return CLONE_FAULT~;self.trace.clones++;return {self.text.copy(mem),self.trace};}
fn void Payload.dispose(&self){self.trace.drops++;mem::free(self.text);*self={};}
fn bool Other.equals(self,Other other)=>self.number==other.number;
const K=(b::Stroke){input::Key.K,input::CONTROL};
const C=(b::Stroke){input::Key.C,input::CONTROL};
const D=(b::Stroke){input::Key.D,input::CONTROL};
const X=(b::Stroke){input::Key.X,input::CONTROL};
fn void check(bool value,String message)
{if(!value){io::eprintfn("TYPED BINDING FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn t::Value make(gpui::ActionType type,String text,Trace* trace)
{
    Payload payload={text.copy(mem),trace};
    gpui::ActionOwner owner=typed_action::adopt{Payload}(type,&payload)!!;
    return t::adopt(&owner)!!;
}
fn String payload_text(t::Value value)
{
    String result;
    gpui::@with_action(value.typed;gpui::ActionView view)
    {Payload copy=typed_action::downcast{Payload}(view)!!.clone_owned()!!;result=copy.text.copy(mem);copy.dispose();}!!;
    return result;
}
fn void inspection_and_ownership()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(app,{.name="Payload",.no_json=true})!!;
    t::Value first=make(type,"one",&trace);t::Value second=make(type,"two",&trace);
    defer if(first.kind!=t::ValueKind.NONE)first.release()!!;
    defer if(second.kind!=t::ValueKind.NONE)second.release()!!;
    t::Value old=t::legacy((gpui::action::Id)1)!!;
    defer if(old.kind!=t::ValueKind.NONE)old.release()!!;
    check(!first.equals(old)!!,"Legacy numeric key remains tagged separately from concrete type");
    t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);
    check(map.bind(K,first)!! && map.bind(C,second)!!,"Bindings own independent semantic clones");
    check(map.bindings_for_action(first)!!.count==1 && map.bindings_for_action(second)!!.storage[0].keys.storage[0].equals(C),"Same-type unequal payloads inspect separately");
    ulong revision=map.routing.revision;uint clones=trace.clones;
    check(!map.bind(K,first)!! && map.routing.revision==revision && trace.clones==clones,"Identical semantic binding is a no-op");
    t::Keymap* copy=mem::new(t::Keymap);defer mem::free(copy);*copy=map.clone()!!;
    check(trace.clones==clones+2 && copy.same(map)!!,"Map clone semantically clones each concrete payload");
    trace.fail=true;
    check(@fault_is(map.bind(K,second),CLONE_FAULT) && map.routing.revision==revision && map.bindings_for_action(first)!!.count==1,"Failed binding clone leaves map unchanged");
    check(@fault_is(map.clone(),CLONE_FAULT),"Failed map clone rolls back owned stage");trace.fail=false;
    t::Value assigned=first;first.release()!!;
    check(@fault_is(assigned.validate(),ownership::STALE_HANDLE),"Assignment does not retain action ownership");
    t::Value inspected=copy.action_at(0)!!;check(map.clear()!!,"Clear releases all map owners");
    check(inspected.typed.action_type()!!.concrete==type.concrete,"Explicit inspected clone survives map clear");
    inspected.release()!!;copy.release()!!;map.release()!!;second.release()!!;old.release()!!;
    check(!app.live_resources && trace.drops==trace.clones+2,"Map clones and original payloads drop exactly once");app.close()!!;
}
fn void resolver_ownership()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(app,{.name="Payload",.no_json=true})!!;
    t::Value fallback=make(type,"short",&trace);t::Value longer=make(type,"long",&trace);t::Value replacement=make(type,"replacement",&trace);
    defer if(fallback.kind!=t::ValueKind.NONE)fallback.release()!!;
    defer if(longer.kind!=t::ValueKind.NONE)longer.release()!!;
    defer if(replacement.kind!=t::ValueKind.NONE)replacement.release()!!;
    t::Keymap* map=mem::new(t::Keymap);defer mem::free(map);
    b::Stroke[3] keys={K,C,D};
    (void)map.bind(K,fallback)!!;(void)map.bind_sequence(keys[..],longer)!!;
    t::Resolver* resolver=mem::new(t::Resolver);defer mem::free(resolver);*resolver=t::resolver(10)!!;
    t::Resolution result=resolver.step(map,K,{},0)!!;check(result.pending && !result.count,"Ambiguous prefix captures owned pins");result.release();
    uint clones=trace.clones;
    trace.fail=true;
    check(@fault_is(resolver.expire(map,{},10),CLONE_FAULT) && resolver.wait_ms(10)!!==0,"Delivery clone fault preserves original pending fallback");trace.fail=false;
    result=resolver.expire(map,{},10)!!;
    check(!result.pending && result.count==1 && trace.clones==clones+1,"Timeout delivery semantically clones exact fallback");
    (void)map.clear()!!;
    String text=payload_text(result.storage[0].action);check(text=="short","Owned delivery payload survives map clear");mem::free(text);result.release();
    (void)map.bind(K,fallback)!!;(void)map.bind_sequence(keys[..],longer)!!;
    result=resolver.step(map,K,{},20)!!;result.release();
    result=resolver.step(map,C,{},21)!!;result.release();
    result=resolver.step(map,X,{},22)!!;
    check(result.count==3 && result.storage[0].kind==b::DeliveryKind.COMMAND &&
        result.storage[1].kind==b::DeliveryKind.REPLAY && result.storage[1].stroke.equals(C) && result.storage[2].stroke.equals(X),"Mismatch emits typed fallback then ordered unmatched suffix and fresh replay");result.release();
    result=resolver.step(map,K,{},30)!!;result.release();
    gpui::WeakAction old_pending=resolver.captured.values[0].typed.downgrade()!!;
    (void)map.bind(K,replacement)!!;
    result=resolver.expire(map,{},39)!!;
    check(result.pending && !result.count && resolver.wait_ms(39)!!==1,"Map replacement does not resolve before the original deadline");result.release();
    result=resolver.expire(map,{},40)!!;
    check(!result.cancelled && result.count==1 && !result.pending,"Timeout rematches the current map after payload replacement");
    text=payload_text(result.storage[0].action);check(text=="replacement","Timeout delivers replacement payload, never the retired fallback");mem::free(text);result.release();
    check(@fault_is(old_pending.upgrade(),ownership::STALE_HANDLE),"Successful current-map rematch releases old pending snapshot");
    result=resolver.step(map,K,{},50)!!;result.release();
    (void)map.clear()!!;result=resolver.expire(map,{},60)!!;
    check(!result.cancelled && result.count==1 && !result.pending && result.storage[0].kind==b::DeliveryKind.REPLAY && result.storage[0].stroke.equals(K),"Map clear rematches and replays pending input without the old action");result.release();
    t::Value legacy=t::legacy((gpui::action::Id)17)!!;(void)map.bind(X,legacy)!!;
    result=resolver.step(map,X,{},70)!!;
    check(result.count==1 && result.storage[0].action.kind==t::ValueKind.LEGACY && result.storage[0].action.legacy==(gpui::action::Id)17,"Explicit legacy delivery retains numeric identity");result.release();legacy.release()!!;
    (void)map.clear()!!;(void)map.bind(K,fallback)!!;(void)map.bind_sequence(keys[..],longer)!!;
    result=resolver.step(map,K,{},80)!!;result.release();
    result=resolver.step(map,C,{},81)!!;result.release();
    (void)map.clear()!!;(void)map.bind(K,fallback)!!;(void)map.bind(C,replacement)!!;
    trace.fail_at=trace.clones+2;
    check(@fault_is(resolver.step(map,X,{},82),CLONE_FAULT) && resolver.routing.buffered.count==2 && resolver.wait_ms(82)!!==9,"Second rematched output clone fault rolls back staged outputs and preserves original pending state");
    trace.fail_at=0;result=resolver.step(map,X,{},82)!!;
    check(result.count==3 && result.storage[0].action.equals(fallback)!! && result.storage[1].action.equals(replacement)!! && result.storage[2].kind==b::DeliveryKind.REPLAY,"Current-map rematch can emit two independently owned payloads before fresh replay");result.release();
    (void)map.clear()!!;(void)map.bind(K,fallback)!!;(void)map.bind_sequence(keys[..],longer)!!;
    result=resolver.step(map,K,{},90)!!;result.release();
    gpui::ActionOwner[123] fillers;foreach(&owner:fillers)*owner=fallback.typed.clone()!!;
    check(@fault_is(resolver.expire(map,{},100),ownership::CAPACITY) && resolver.wait_ms(100)!!==0,"Output capacity fault rolls back concrete clone and keeps due pending input retryable");
    foreach(&owner:fillers)owner.release()!!;
    result=resolver.expire(map,{},100)!!;check(result.count==1,"Capacity rollback permits exactly one later delivery");result.release();
    check(@fault_is(resolver.step(map,K,{},99),b::INVALID_CLOCK) && !resolver.routing.buffered.count,"Backward clock rejects without unsigned deadline underflow or input mutation");
    check(@fault_is(resolver.step(map,K,{},ulong::max-5),b::DEADLINE_EXHAUSTED) && resolver.routing.last_time==100,"Deadline overflow leaves clock and owners unchanged");
    result=resolver.step(map,K,{},110)!!;result.release();
    (void)map.bind_sequence(keys[..],replacement)!!;
    result=resolver.step(map,C,{},111)!!;check(result.pending && !result.count,"Replacement chord rematches its existing prefix");result.release();
    result=resolver.step(map,D,{},112)!!;
    check(result.count==1 && result.storage[0].action.equals(replacement)!!,"Completing a pending chord delivers the current replacement payload");
    t::Value delivered=result.storage[0].action.take();result.release();
    check(delivered.equals(replacement)!!,"Taking an owned delivery clears the result's disposal responsibility");delivered.release()!!;
    resolver.release()!!;map.release()!!;fallback.release()!!;longer.release()!!;replacement.release()!!;
    check(!app.live_resources && trace.drops==trace.clones+3,"Pending snapshots, failed stages, output and map owners all release once");app.close()!!;
}
fn void run(){inspection_and_ownership();resolver_ownership();io::printfn("Typed keybinding ownership/resolver checks passed");}
