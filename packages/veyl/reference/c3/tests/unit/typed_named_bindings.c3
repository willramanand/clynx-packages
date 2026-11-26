module typed_named_binding_checks;
import gpui,gpui::typed_action,input,input::bindings,input::typed_bindings,input::typed_named_bindings,input::context,ownership,std::io,std::thread,libc;
alias b=module input::bindings;
alias t=module input::typed_bindings;
alias n=module input::typed_named_bindings;
struct Trace {uint clones,drops,fail_at,rejected;n::NamedKeymap* reenter;}
struct Payload {String text;Trace* trace;}
struct Other {uint value;}
excuse {CLONE_FAULT}
fn bool Payload.equals(self,Payload other)=>self.text==other.text;
fn Payload? Payload.clone(self)
{
    if(self.trace.fail_at && self.trace.clones+1==self.trace.fail_at)return CLONE_FAULT~;
    if(self.trace.reenter)
    {if(catch error=self.trace.reenter.clear()){if(error==b::INVALID_MAP)self.trace.rejected++;}}
    self.trace.clones++;return {self.text.copy(mem),self.trace};
}
fn void Payload.dispose(&self){self.trace.drops++;mem::free(self.text);*self={};}
fn bool Other.equals(self,Other other)=>self.value==other.value;
const K=(b::Stroke){input::Key.K,input::CONTROL};
const C=(b::Stroke){input::Key.C,input::CONTROL};
fn void check(bool value,String message)
{if(!value){io::eprintfn("TYPED NAMED BINDING FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn t::Value make(gpui::ActionType type,String text,Trace* trace)
{Payload value={text.copy(mem),trace};gpui::ActionOwner owner=typed_action::adopt{Payload}(type,&value)!!;return t::adopt(&owner)!!;}
fn b::ScopePath path(String first,String second="")
{
    b::ScopePath result={.count=second.len ? 2 : 1};
    result.storage[0]={.named=input::context::parse_context(first)!!,.has_named=true};
    if(second.len)result.storage[1]={.named=input::context::parse_context(second)!!,.has_named=true};
    return result;
}
fn t::Resolution press(n::ResolvedKeymap* resolved,b::Stroke key,ulong now=0)
{
    t::Resolver* resolver=mem::new(t::Resolver);defer mem::free(resolver);*resolver=t::resolver(10)!!;defer resolver.release()!!;
    return resolver.step(&resolved.map,key,resolved.contexts.storage[:resolved.contexts.count],now)!!;
}
struct Foreign {n::NamedKeymap* map;bool rejected;}
fn int foreign_access(void* pointer)
{Foreign* state=pointer;state.rejected=@fault_is(state.map.validate(),gpui::WRONG_THREAD);return 0;}
fn void semantics()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    String[1] aliases={"editor::OldPayload"};
    gpui::ActionType type=typed_action::declare{Payload}(app,{.name="Payload",.namespace_name="editor",.deprecated_aliases=aliases[..],.no_json=true})!!;
    gpui::ActionType other_type=typed_action::declare{Other}(app,{.name="Other",.no_json=true})!!;
    t::Value one=make(type,"one",&trace);t::Value two=make(type,"two",&trace);
    gpui::ActionOwner other_owner=typed_action::create{Other}(other_type,{9})!!;t::Value other=t::adopt(&other_owner)!!;
    n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);
    n::ResolvedKeymap* resolved=mem::new(n::ResolvedKeymap);defer mem::free(resolved);
    n::Inspection* inspection=mem::new(n::Inspection);defer mem::free(inspection);
    b::Stroke[1] keys={K};b::ScopePath scopes=path("Workspace","Editor mode=insert");
    (void)map.add_binding(keys[..],{.action=one,.condition="Editor"})!!;
    (void)map.add_binding(keys[..],{.action=two,.condition="Editor && mode == insert"})!!;
    map.bindings_for_action(one,inspection)!!;check(inspection.count==1,"Inspection distinguishes first payload of a concrete type");
    map.bindings_for_action(two,inspection)!!;check(inspection.count==1 && inspection.storage[0].registration==1,"Inspection distinguishes second payload of the same type");
    map.resolve(&scopes,resolved)!!;
    t::Resolution delivery=press(resolved,K);check(delivery.count==1 && delivery.storage[0].action.equals(two)!!,"Later matching registration wins at the same named depth");delivery.release();resolved.release()!!;
    (void)map.add_unbind(keys[..],"editor::OldPayload","Editor")!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].action.equals(two)!!,"Deprecated alias is not the canonical-name Unbind target");delivery.release();resolved.release()!!;
    (void)map.add_unbind(keys[..],"editor::Payload","Editor")!!;
    map.bindings_for_action(one,inspection)!!;check(!inspection.count,"Canonical-name control hides first payload by context coverage");
    map.bindings_for_action(two,inspection)!!;check(!inspection.count,"Canonical-name control hides second unequal payload");
    map.resolve(&scopes,resolved)!!;
    b::Candidates candidates=resolved.map.routing.candidates(b::sequence(keys[..])!!,resolved.contexts.storage[:resolved.contexts.count])!!;
    check(!candidates.count,"Runtime Unbind suppresses every payload of canonical action name");
    check(@fault_is(resolved.map.bind(K,one),b::INVALID_MAP) && @fault_is(resolved.map.unbind_sequence(keys[..]),b::INVALID_MAP),"Resolved ordered map rejects physical mutation APIs");resolved.release()!!;
    (void)map.add_binding(keys[..],{.action=other,.condition="Editor"})!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].action.equals(other)!!,"Canonical target leaves another concrete action available");delivery.release();resolved.release()!!;
    (void)map.add_binding(keys[..],{.action=one,.condition="Editor"})!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].action.equals(one)!!,"Binding registered after Unbind becomes available again");delivery.release();
    b::ScopePath changed=path("Workspace","Editor mode=normal");
    check(@fault_is(resolved.validate(map,&changed),b::INVALID_MAP),"Resolution rejects changed context values despite identical numeric depth");
    resolved.validate(map,&scopes)!!;
    Foreign foreign={map,false};thread::Thread worker;worker.create(&foreign_access,&foreign)!!;worker.join()!!;
    check(foreign.rejected,"Owned named map checks the owning main thread in optimized builds");
    (void)map.clear()!!;check(@fault_is(resolved.validate(map,&scopes),b::INVALID_MAP),"Clear invalidates source-version validation");
    delivery=press(resolved,K);check(delivery.storage[0].action.equals(one)!!,"Owned resolved snapshot remains dispatchable after source clear");delivery.release();resolved.release()!!;
    one.release()!!;two.release()!!;other.release()!!;map.release()!!;
    check(!app.live_resources && trace.drops==trace.clones+2,"Semantic clones and original payloads release once");app.close()!!;
}
fn void scope_precedence()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(app,{.name="Hidden",.no_json=true,.no_register=true})!!;
    t::Value shallow=make(type,"shallow",&trace);t::Value deep=make(type,"deep",&trace);
    n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);
    n::ResolvedKeymap* resolved=mem::new(n::ResolvedKeymap);defer mem::free(resolved);
    b::Stroke[1] keys={K};b::ScopePath scopes=path("Workspace","Editor");
    (void)map.add_binding(keys[..],{.action=deep,.condition="Workspace > Editor",.source=0})!!;
    (void)map.add_binding(keys[..],{.action=shallow,.condition="Workspace",.source=2})!!;
    map.resolve(&scopes,resolved)!!;t::Resolution delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].action.equals(deep)!!,"Deeper descendant predicate outranks later shallow registration");delivery.release();resolved.release()!!;
    (void)map.add_no_action(keys[..],"Editor",1)!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].action.equals(deep)!!,"NoAction preserves stronger source and suppresses weaker sources");delivery.release();resolved.release()!!;
    (void)map.add_unbind(keys[..],"Hidden","Workspace")!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].action.equals(deep)!!,"Shallow Unbind cannot suppress a deeper canonical match");delivery.release();resolved.release()!!;
    (void)map.add_unbind(keys[..],"Hidden","Editor")!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(delivery.count==1 && delivery.storage[0].kind==b::DeliveryKind.REPLAY,"Canonical name also works for no_register typed actions");delivery.release();resolved.release()!!;
    (void)map.clear()!!;
    b::Stroke[2] chord={K,C};
    (void)map.add_binding(chord[..],{.action=deep,.condition="Editor"})!!;
    (void)map.add_unbind(chord[..],"MissingCanonical","Editor")!!;
    map.resolve(&scopes,resolved)!!;delivery=press(resolved,K);
    check(!delivery.pending,"Nonmatching Unbind retains upstream complete-sequence pending suppression");delivery.release();resolved.release()!!;
    (void)map.clear()!!;map.release()!!;shallow.release()!!;deep.release()!!;
    check(!app.live_resources && trace.drops==trace.clones+2,"Context/source controls own no phantom action payloads");app.close()!!;
}
fn void rollback_and_lifetime()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    gpui::ActionType type=typed_action::declare{Payload}(app,{.name="Payload",.no_json=true})!!;
    t::Value one=make(type,"one",&trace);t::Value two=make(type,"two",&trace);
    n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);
    n::NamedKeymap* copied=mem::new(n::NamedKeymap);defer mem::free(copied);
    n::ResolvedKeymap* resolved=mem::new(n::ResolvedKeymap);defer mem::free(resolved);
    b::Stroke[1] keys={K};b::ScopePath scopes=path("Editor");
    (void)map.add_binding(keys[..],{.action=one,.condition="Editor"})!!;
    (void)map.add_binding(keys[..],{.action=two,.condition="Editor"})!!;
    ulong revision=map.routing.revision;uint before=trace.clones;
    trace.fail_at=before+1;
    check(@fault_is(map.replace_at(0,keys[..],{.action=two}),CLONE_FAULT) && map.routing.revision==revision && map.routing.count==2,"Replacement clone fault preserves original rules and revision");
    trace.fail_at=before+2;
    check(@fault_is(map.resolve(&scopes,resolved),CLONE_FAULT) && !resolved.map.routing.count && app.live_resources==4,"Second resolution clone fault cleans the first staged payload and leaves output empty");
    check(@fault_is(map.clone(copied),CLONE_FAULT) && !copied.routing.count && app.live_resources==4,"Named clone fault rolls back previously cloned payloads");
    trace.fail_at=0;trace.reenter=map;map.resolve(&scopes,resolved)!!;
    check(trace.rejected==2 && map.routing.revision==revision,"Payload clone reentry cannot clear the map being resolved");trace.reenter=null;
    resolved.release()!!;map.clone(copied)!!;
    uint replacement=map.replace_at(0,keys[..],{.action=one,.condition="Editor"})!!;
    check(replacement==1 && map.routing.revision==revision+1,"Replacement becomes latest registration in one revision");
    map.resolve(&scopes,resolved)!!;t::Resolution delivery=press(resolved,K);
    check(delivery.storage[0].action.equals(one)!!,"Replacement takes same-depth precedence");delivery.release();resolved.release()!!;
    t::Value retained=copied.action_at(0)!!;n::NamedKeymap* assigned=mem::new(n::NamedKeymap);defer mem::free(assigned);*assigned=*copied;
    copied.release()!!;check(@fault_is(assigned.validate(),gpui::STORE_MOVED),"Assignment does not retain named-map payload owners");*assigned={};
    check(retained.equals(one)!!,"Explicit action clone survives named-map release");retained.release()!!;
    (void)map.clear()!!;
    for(uint i=0;i<b::LIMIT;i++)(void)map.add_binding(keys[..],{.action=one})!!;
    before=trace.clones;revision=map.routing.revision;
    check(@fault_is(map.add_binding(keys[..],{.action=two}),b::CAPACITY) && trace.clones==before && map.routing.revision==revision,"Full registration capacity rejects before semantic clone");
    map.remove_at(b::LIMIT-1)!!;(void)map.add_unbind(keys[..],"Payload")!!;
    check(@fault_is(map.resolve(&scopes,resolved),b::CAPACITY) && !resolved.map.routing.count && trace.clones==before,"Canonical-control expansion capacity rejects atomically before cloning");
    (void)map.clear()!!;map.release()!!;copied.release()!!;one.release()!!;two.release()!!;
    check(!app.live_resources && trace.drops==trace.clones+2,"Capacity, rollback, replacement and snapshot owners release exactly once");app.close()!!;
}
fn void control_only_ownership()
{
    n::NamedKeymap* map=mem::new(n::NamedKeymap);defer mem::free(map);
    n::NamedKeymap* assigned=mem::new(n::NamedKeymap);defer mem::free(assigned);
    n::NamedKeymap* cloned=mem::new(n::NamedKeymap);defer mem::free(cloned);
    n::NamedKeymap* moved=mem::new(n::NamedKeymap);defer mem::free(moved);
    n::ResolvedKeymap* resolved=mem::new(n::ResolvedKeymap);defer mem::free(resolved);
    b::Stroke[1] keys={K};b::ScopePath scopes=path("Editor");
    char[7] name={'P','a','y','l','o','a','d'};
    (void)map.add_unbind(keys[..],(String)name[..],"Editor")!!;name[0]='X';
    map.clone(cloned)!!;ulong identity=map.identity;
    check(cloned.identity!=identity,"Explicit clone owns a fresh source identity and independent control names");
    *assigned=*map;map.resolve(&scopes,resolved)!!;map.release()!!;
    check(@fault_is(assigned.release(),gpui::STORE_MOVED) && @fault_is(assigned.clear(),gpui::STORE_MOVED) &&
        @fault_is(assigned.clone(map),gpui::STORE_MOVED),"Assigned Unbind-only aliases reject before freeing or reading released name storage");*assigned={};
    (void)map.add_unbind(keys[..],"Payload","Editor")!!;
    check(map.routing.revision==resolved.revision && map.identity!=identity &&
        @fault_is(resolved.validate(map,&scopes),b::INVALID_MAP),"Same-address same-revision recreation cannot revive source-version validation");
    resolved.release()!!;cloned.take_into(moved)!!;cloned.validate()!!;moved.validate()!!;
    check(!cloned.anchor && moved.anchor==moved,"Explicit take rebinds destination authority and clears source");
    moved.release()!!;cloned.release()!!;map.release()!!;
}
fn void run(){semantics();scope_precedence();rollback_and_lifetime();control_only_ownership();io::printfn("Typed named binding predicate/canonical-name/ownership checks passed");}
