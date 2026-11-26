module action_metadata_checks;
import gpui @public,gpui::typed_action,ownership,std::io,libc,std::thread;
struct Documented {long value;}
struct Plain {long value;}
struct Hidden {long value;}
struct ExplicitEmpty {long value;}
fn bool Documented.equals(self,Documented other)=>self.value==other.value;
fn bool Plain.equals(self,Plain other)=>self.value==other.value;
fn bool Hidden.equals(self,Hidden other)=>self.value==other.value;
fn bool ExplicitEmpty.equals(self,ExplicitEmpty other)=>self.value==other.value;
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("ACTION METADATA FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn bool text_is(gpui::ActionMetadataEntry row,String expected,bool name=false)
{String copy=name ? row.name_copy(mem)!! : row.value_copy(mem)!!;defer mem::free(copy);return copy==expected;}
struct Foreign {gpui::ActionMetadataCatalog catalog;gpui::ActionMetadataEntry entry;bool rejected;}
fn int foreign_access(void* argument)
{
    Foreign* state=argument;
    state.rejected=@fault_is(state.catalog.len(),gpui::WRONG_THREAD) &&
        @fault_is(state.catalog.clone(),gpui::WRONG_THREAD) &&
        @fault_is(state.catalog.release(),gpui::WRONG_THREAD) &&
        @fault_is(state.entry.name_copy(mem),gpui::WRONG_THREAD);return 0;
}
fn void filtering_and_lifetimes()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    String docs="Documented action".copy(mem);
    gpui::ActionType documented=typed_action::declare{Documented}(app,{.name="Documented",.namespace_name="test",.deprecated_aliases={"OldA","OldB"},.documentation=docs,.deprecation_message="Use replacement",.schema_json="false"})!!;
    mem::free(docs);
    gpui::ActionType plain=typed_action::declare{Plain}(app,{.name="Plain",.no_json=true})!!;
    gpui::ActionType hidden=typed_action::declare{Hidden}(app,{.name="Hidden",.no_register=true,.documentation="Hidden docs",.deprecation_message="Hidden message",.deprecated_aliases={"HiddenAlias"},.schema_json="{}"})!!;
    gpui::ActionMetadataCatalog schemas=app.action_schemas()!!;
    gpui::ActionMetadataCatalog aliases=app.deprecated_actions_to_preferred_actions()!!;
    gpui::ActionMetadataCatalog messages=app.action_deprecation_messages()!!;
    gpui::ActionMetadataCatalog documentation=app.action_documentation()!!;
    check(schemas.len()!!==4 && aliases.len()!!==2 && messages.len()!!==1 && documentation.len()!!==1,"Facades filter aliases canonical metadata empty fields and hidden declarations");
    check(text_is(schemas.get(0)!!,"OldA",true) && text_is(schemas.get(1)!!,"OldB",true) && text_is(schemas.get(2)!!,"test::Documented",true) && text_is(schemas.get(3)!!,"Plain",true),"Schemas preserve all names order including aliases");
    check(text_is(schemas.find("OldB")!!,"false") && schemas.get(0)!!.schema_kind()!!==gpui::ActionSchemaKind.WITH_SCHEMA && schemas.get(3)!!.schema_kind()!!==gpui::ActionSchemaKind.WITHOUT_SCHEMA,"Alias schema inherits explicit boolean schema and absent schema remains distinct");
    check(@fault_is(schemas.find("Unknown"),gpui::ACTION_NOT_FOUND) && @fault_is(schemas.get(3)!!.value_copy(mem),gpui::ACTION_NOT_FOUND) && @fault_is(schemas.get(4),gpui::CAPACITY),"Unknown absent schema and out of range fail distinctly");
    check(text_is(aliases.find("OldA")!!,"test::Documented") && @fault_is(aliases.find("test::Documented"),gpui::ACTION_NOT_FOUND),"Deprecated map contains aliases only with preferred canonical values");
    check(text_is(messages.find("test::Documented")!!,"Use replacement") && text_is(documentation.find("test::Documented")!!,"Documented action") && @fault_is(documentation.find("OldA"),gpui::ACTION_NOT_FOUND) && @fault_is(messages.find("Plain"),gpui::ACTION_NOT_FOUND),"Docs and messages contain only actual canonical entries");
    check(@fault_is(aliases.get(0)!!.schema_kind(),gpui::ACTION_TYPE_MISMATCH),"Schema accessor rejects other catalog kinds");
    gpui::ActionMetadataEntry escaped=documentation.get(0)!!;String independent=escaped.value_copy(mem)!!;
    gpui::ActionMetadataCatalog pin=documentation.clone()!!;gpui::ActionMetadataCatalog stale=documentation;documentation.release()!!;
    check(@fault_is(stale.len(),ownership::STALE_HANDLE) && @fault_is(escaped.value_copy(mem),ownership::STALE_HANDLE) && text_is(pin.get(0)!!,"Documented action"),"Assigned owners and escaped entries expire while explicit clone remains valid");
    gpui::ActionMetadataCatalog moved=pin.take();check(!pin.snapshot.app && @fault_is(pin.len(),gpui::APP_CLOSED),"Take clears source owner and checked access rejects it");
    Foreign state={moved,moved.get(0)!!,false};thread::Thread worker;worker.create(&foreign_access,&state)!!;worker.join()!!;check(state.rejected,"Foreign thread rejects catalog entry clone and release");
    gpui::App app_copy=*app;gpui::ActionMetadataCatalog forged=moved;forged.snapshot.app=&app_copy;
    check(@fault_is(forged.len(),gpui::APP_MOVED),"Moved App rejected before snapshot storage access");
    check(@fault_is(app.close(),ownership::OWNERS_REMAIN) && @fault_is(app.close_action_catalog(),ownership::OWNERS_REMAIN),"Live facade owner blocks App and catalog close");
    schemas.release()!!;aliases.release()!!;messages.release()!!;moved.release()!!;
    check(app.live_resources==0,"All facade snapshot resources released");app.close_action_catalog()!!;
    check(@fault_is(app.action_documentation(),gpui::ACTION_CATALOG_CLOSED),"Closed catalog rejects facade construction");app.close()!!;
    check(independent=="Documented action","Copied metadata survives catalog and App close");mem::free(independent);
    check(@fault_is(stale.len(),gpui::APP_CLOSED),"Closed App checked before stale storage access");
}
fn void capacity_and_rollback()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    gpui::ActionMetadataCatalog empty=app.action_documentation()!!;check(empty.len()!!==0,"Empty catalog is an owned empty map");empty.release()!!;
    gpui::ActionMetadataCatalog[8] owners;
    foreach(&owner:owners)*owner=app.action_schemas()!!;
    check(app.live_resources==8 && @fault_is(app.action_documentation(),ownership::CAPACITY) && app.live_resources==8,"Snapshot capacity failure rolls back attached resource");
    foreach(&owner:owners)owner.release()!!;
    gpui::ActionMetadataCatalog base=app.action_schemas()!!;gpui::ActionMetadataCatalog[31] clones;
    foreach(&owner:clones)*owner=base.clone()!!;
    check(@fault_is(base.clone(),ownership::CAPACITY) && base.len()!!==0 && app.live_resources==1,"Lease capacity failure preserves owner resource");
    foreach(&owner:clones)owner.release()!!;base.release()!!;
    app.live_resources=uint::max;
    check(@fault_is(app.action_deprecation_messages(),gpui::CAPACITY) && app.live_resources==uint::max,"Resource capacity fault rolls back new snapshot allocation");app.live_resources=0;
    base=app.action_schemas()!!;base.release()!!;check(app.live_resources==0,"Admission succeeds after resource capacity fault");app.close()!!;
}
fn void explicit_empty_metadata()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    gpui::ActionType empty=typed_action::declare{ExplicitEmpty}(app,{.name="Empty",.deprecated_aliases={"OldEmpty"},
        .documentation="",.deprecation_message="",.has_documentation=true,.has_deprecation_message=true})!!;
    gpui::ActionType absent=typed_action::declare{Plain}(app,{.name="Absent"})!!;
    gpui::ActionCatalogSnapshot snapshot=app.all_action_names()!!;
    gpui::ActionMetadata alias_row=snapshot.get(0)!!;
    gpui::ActionMetadata canonical=snapshot.get(1)!!;
    gpui::ActionMetadata missing=snapshot.get(2)!!;
    check(alias_row.is_alias && alias_row.has_documentation && alias_row.has_deprecation_message &&
        !canonical.is_alias && canonical.has_documentation && canonical.has_deprecation_message &&
        !missing.has_documentation && !missing.has_deprecation_message,"Snapshot preserves explicit empty and absent metadata presence");
    snapshot.release()!!;
    gpui::ActionMetadataCatalog docs=app.action_documentation()!!;
    gpui::ActionMetadataCatalog messages=app.action_deprecation_messages()!!;
    gpui::ActionMetadataCatalog aliases=app.deprecated_actions_to_preferred_actions()!!;
    check(docs.len()!!==1 && messages.len()!!==1 && text_is(docs.find("Empty")!!,"") && text_is(messages.find("Empty")!!,""),
        "Explicit empty docs and messages remain canonical map entries");
    check(aliases.len()!!==1 && text_is(aliases.find("OldEmpty")!!,"Empty") &&
        @fault_is(docs.find("OldEmpty"),gpui::ACTION_NOT_FOUND) && @fault_is(messages.find("OldEmpty"),gpui::ACTION_NOT_FOUND) &&
        @fault_is(docs.find("Absent"),gpui::ACTION_NOT_FOUND) && @fault_is(messages.find("Absent"),gpui::ACTION_NOT_FOUND),
        "Aliases and absent metadata do not become canonical docs or messages");
    gpui::ActionMetadataEntry escaped=docs.find("Empty")!!;
    String independent_docs=escaped.value_copy(mem)!!;
    String independent_message=messages.find("Empty")!!.value_copy(mem)!!;
    gpui::ActionMetadataCatalog pin=docs.clone()!!;docs.release()!!;
    check(@fault_is(escaped.value_copy(mem),ownership::STALE_HANDLE) && text_is(pin.find("Empty")!!,""),
        "Empty entry follows explicit snapshot lease lifetime");
    pin.release()!!;messages.release()!!;aliases.release()!!;app.close_action_catalog()!!;app.close()!!;
    check(independent_docs=="" && independent_message=="","Copied empty values survive catalog and App close");
    mem::free(independent_docs);mem::free(independent_message);
}
fn void run(){filtering_and_lifetimes();explicit_empty_metadata();capacity_and_rollback();io::printfn("Action metadata facade checks passed");}
