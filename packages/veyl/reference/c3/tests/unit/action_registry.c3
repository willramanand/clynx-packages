module action_registry_checks;
import gpui @public,gpui::typed_action,gpui::unit_action,action_value_checks @public,ownership,std::io;
alias check=action_value_checks::check;
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
alias Number=action_value_checks::Number;
struct Defaulted {long value;}
struct Hidden {long value;}
struct NoJson {long value;}
struct BadSchema {long value;}
struct Collision {long value;}
struct AliasCycle {long value;}
struct Unit {char marker;}
fn bool Defaulted.equals(self,Defaulted other)=>self.value==other.value;
fn bool Hidden.equals(self,Hidden other)=>self.value==other.value;
fn bool NoJson.equals(self,NoJson other)=>self.value==other.value;
fn bool BadSchema.equals(self,BadSchema other)=>self.value==other.value;
fn bool Collision.equals(self,Collision other)=>self.value==other.value;
fn bool AliasCycle.equals(self,AliasCycle other)=>self.value==other.value;
gpui::ActionJson escaped_json;
action_value_checks::Trace owned_trace;
gpui::App* building_app;
fn Number? build_number(gpui::ActionJson json)
{escaped_json=json;json.require_fields({"value"})!;return {json.field("value")!.integer()!};}
fn Defaulted? build_defaulted(gpui::ActionJson json)
{json.require_fields({},{"value"})!;return {json.has_field("value")! ? json.field("value")!.integer()! : 42};}
fn action_value_checks::Owned? build_owned(gpui::ActionJson json)
{
    json.require_fields({"text"})!;
    check(@fault_is(building_app.close_action_catalog(),gpui::BORROW_CONFLICT) || @fault_is(building_app.close_action_catalog(),ownership::OWNERS_REMAIN),"Active JSON build scope blocks catalog close");
    return {json.field("text")!.string_copy(mem)!,&owned_trace};
}
fn void builders_and_metadata()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    String name="Number".copy(mem);String docs="Required numeric action".copy(mem);String alias_name="old::Number".copy(mem);
    String[1] aliases={alias_name};
    gpui::ActionType number=typed_action::declare{Number}(app,{.name=name,.namespace_name="test",.deprecated_aliases=aliases[..],
        .documentation=docs,.deprecation_message="Use test::Number",.schema_json=`{"type":"object","required":["value"]}`},&build_number)!!;
    mem::free(name);mem::free(docs);mem::free(alias_name);
    gpui::ActionType defaults=typed_action::declare{Defaulted}(app,{.name="Defaulted"},&build_defaulted)!!;
    gpui::ActionType no_json=typed_action::declare{NoJson}(app,{.name="NoJson",.no_json=true})!!;
    gpui::ActionType hidden=typed_action::declare{Hidden}(app,{.name="Hidden",.no_register=true})!!;
    gpui::ActionType unit=unit_action::declare{Unit}(app,{.name="Unit"})!!;
    check(app.action_type_by_name("old::Number")!!.concrete==Number && app.action_type_by_id(Number)!!.index==number.index,"Alias and type lookup resolve canonical type");
    gpui::ActionBuildResult built=app.build_action("old::Number",{true,`{"value":7}`})!!;
    check(built.kind==gpui::ActionBuildKind.SUCCESS && built.requested_name=="old::Number","Alias builder preserves requested name");
    gpui::ActionOwner value=built.take_action()!!;built.dispose();
    String canonical=value.name_copy(mem)!!;check(canonical=="test::Number","Alias produces canonical action name");mem::free(canonical);
    gpui::@with_action(value;gpui::ActionView view)
    {check(typed_action::downcast{Number}(view)!!.read()!!.value==7,"Builder carries actual payload");}!!;value.release()!!;
    check(@fault_is(escaped_json.kind(),gpui::STALE_ACTION),"JSON view expires after builder");
    built=app.build_action("test::Number")!!;
    check(built.kind==gpui::ActionBuildKind.BUILD_ERROR && built.cause==gpui::ACTION_JSON_FIELD,"Absent parameters become {} and missing required field fails");built.dispose();
    built=app.build_action("test::Number",{true,"null"})!!;
    check(built.kind==gpui::ActionBuildKind.BUILD_ERROR && built.cause==gpui::ACTION_JSON_TYPE,"Explicit null remains null");built.dispose();
    foreach(String json:{`{"value":1,"unknown":2}`,`{"value":"bad"}`,`{"value":1,}`,`{/*x*/"value":1}`,`{"value":`})
    {built=app.build_action("test::Number",{true,json})!!;check(built.kind==gpui::ActionBuildKind.BUILD_ERROR && built.cause,"Unknown fields invalid values JSONC trailing comma and malformed JSON fail");built.dispose();}
    built=app.build_action_type(Defaulted)!!;
    check(built.kind==gpui::ActionBuildKind.SUCCESS,"Explicit default hook builds from {}");
    gpui::@with_action(built.action;gpui::ActionView view)
    {check(typed_action::downcast{Defaulted}(view)!!.read()!!.value==42,"Descriptor default supplies omitted field");}!!;built.dispose();
    built=app.build_action("NoJson")!!;check(built.kind==gpui::ActionBuildKind.BUILD_ERROR && built.cause==gpui::ACTION_NO_JSON,"no_json build always errors");built.dispose();
    built=app.build_action("Hidden")!!;check(built.kind==gpui::ActionBuildKind.NOT_FOUND,"no_register absent from name catalog");built.dispose();
    check(@fault_is(app.build_action_type(Hidden),gpui::ACTION_NOT_FOUND),"no_register absent from type builder lookup");
    value=typed_action::create{Hidden}(hidden,{9})!!;value.release()!!;
    built=app.build_action("Unit")!!;check(built.kind==gpui::ActionBuildKind.SUCCESS,"Unit declaration supplies explicit {} builder");value=built.action.clone()!!;check(value.equals(built.action)!!,"Unit equality and semantic clone");value.release()!!;built.dispose();
    built=app.build_action("Unit",{true,"null"})!!;check(built.kind==gpui::ActionBuildKind.BUILD_ERROR,"Unit explicit default rejects null");built.dispose();
    gpui::ActionCatalogSnapshot snapshot=app.all_action_names()!!;
    check(snapshot.len()!!==5,"Snapshot enumerates aliases before canonical and excludes no_register");
    gpui::ActionMetadata row=snapshot.get(0)!!;
    check(row.is_alias && row.name=="old::Number" && row.canonical_name=="test::Number" && row.documentation=="Required numeric action" && row.has_schema,"Metadata owns declaration strings after caller frees them");
    check(snapshot.get(1)!!.name=="test::Number" && snapshot.get(1)!!.deprecation_message=="Use test::Number","Canonical docs and deprecation included");
    gpui::ActionCatalogSnapshot pin=snapshot.clone()!!;gpui::ActionCatalogSnapshot stale=snapshot;snapshot.release()!!;
    check(@fault_is(stale.len(),ownership::STALE_HANDLE) && pin.len()!!==5,"Snapshot clone explicitly pins metadata and assignment does not");
    check(@fault_is(app.close_action_catalog(),ownership::OWNERS_REMAIN),"Metadata pins block catalog close");pin.release()!!;
    gpui::ActionSchema known=app.action_schema_by_name("old::Number")!!;
    gpui::ActionSchema absent=app.action_schema_by_name("NoJson")!!;
    gpui::ActionSchema unknown=app.action_schema_by_name("unknown")!!;
    check(known.kind==gpui::ActionSchemaKind.WITH_SCHEMA && known.json()!!.len && absent.kind==gpui::ActionSchemaKind.WITHOUT_SCHEMA && unknown.kind==gpui::ActionSchemaKind.UNKNOWN,"Schema unknown known absent and known present are distinct");
    known.release()!!;absent.release()!!;unknown.release()!!;app.close()!!;
}
fn void collisions_and_transaction()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    gpui::ActionType number=typed_action::declare{Number}(app,{.name="Number",.deprecated_aliases={"Old"},.no_json=true})!!;
    check(@fault_is(typed_action::declare{Collision}(app,{.name="Old",.no_json=true}),gpui::ACTION_DUPLICATE),"Canonical cannot collide with old alias");
    check(@fault_is(typed_action::declare{Collision}(app,{.name="New",.deprecated_aliases={"Number"},.no_json=true}),gpui::ACTION_DUPLICATE),"Alias cannot collide with canonical");
    check(@fault_is(typed_action::declare{Collision}(app,{.name="New",.deprecated_aliases={"New"},.no_json=true}),gpui::ACTION_DUPLICATE),"Self alias cycle rejects");
    check(@fault_is(typed_action::declare{AliasCycle}(app,{.name="Old",.deprecated_aliases={"Number"},.no_json=true}),gpui::ACTION_DUPLICATE),"Mutual alias cycle cannot publish");
    check(@fault_is(typed_action::declare{Collision}(app,{.name="New",.deprecated_aliases={"Dup","Dup"},.no_json=true}),gpui::ACTION_DUPLICATE),"Duplicate aliases reject transactionally");
    check(@fault_is(typed_action::declare{Collision}(app,{.name="bad::name",.no_json=true}),gpui::ACTION_INVALID_NAME),"Name override cannot contain namespace separator");
    check(@fault_is(typed_action::declare{BadSchema}(app,{.name="Broken",.schema_json="[1]"}),gpui::ACTION_JSON_TYPE),"Schema non object or boolean rejects");
    bool failed=false;if(catch typed_action::declare{BadSchema}(app,{.name="Broken",.schema_json="{"}))failed=true;check(failed,"Malformed schema rejects");
    String[192] aliases;foreach(i,&name:aliases)*name=string::tformat("Capacity%d",(uint)i);
    check(@fault_is(typed_action::declare{Collision}(app,{.name="Big",.deprecated_aliases=aliases[..],.no_json=true}),gpui::CAPACITY),"Name capacity preflight rejects before publishing");
    check(@fault_is(app.action_type_by_name("New"),gpui::ACTION_NOT_FOUND) && @fault_is(app.action_type_by_name("Big"),gpui::ACTION_NOT_FOUND),"Faults publish neither canonical nor aliases");
    gpui::ActionType valid=typed_action::declare{Collision}(app,{.name="New",.no_json=true})!!;
    gpui::ActionType repaired=typed_action::declare{BadSchema}(app,{.name="Repaired",.schema_json="{}"})!!;
    gpui::ActionCatalogSnapshot snapshot=app.all_action_names()!!;check(snapshot.len()!!==4,"Failed declarations leave type capacity and catalog intact");snapshot.release()!!;app.close()!!;
}
fn void owned_builder_rollback()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;building_app=app;owned_trace={};
    gpui::ActionType type=typed_action::declare{action_value_checks::Owned}(app,{.name="Owned"},&build_owned)!!;
    gpui::ActionBuildResult built=app.build_action("Owned",{true,`{"text":"independent"}`})!!;
    check(built.kind==gpui::ActionBuildKind.SUCCESS,"Disposable builder adopts concrete result");
    gpui::@with_action(built.action;gpui::ActionView view)
    {action_value_checks::Owned copy=typed_action::downcast{action_value_checks::Owned}(view)!!.clone_owned()!!;check(copy.text=="independent","Built string survives temporary JSON scope");copy.dispose();}!!;
    gpui::ActionOwner[127] owners;foreach(&owner:owners)*owner=built.action.clone()!!;
    uint drops=owned_trace.drops;
    gpui::ActionBuildResult rejected=app.build_action("Owned",{true,`{"text":"rollback"}`})!!;
    check(rejected.kind==gpui::ActionBuildKind.BUILD_ERROR && rejected.cause==ownership::CAPACITY && owned_trace.drops==drops+1,"Builder admission failure disposes returned owned payload exactly once");
    rejected.dispose();foreach(&owner:owners)owner.release()!!;built.dispose();app.close()!!;
}
fn void run(){builders_and_metadata();collisions_and_transaction();owned_builder_rollback();io::printfn("Typed action catalog checks passed");}
