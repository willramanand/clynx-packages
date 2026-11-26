// ActionRegistry / App action metadata adaptation from Zed
// f0d896f2c18a543335eb155f729d36b624695591 action.rs:233-410,
// app.rs:2784-2837 (Apache-2.0). Explicit startup declarations replace inventory.
module gpui;
import std::encoding::json,std::collections::object,ownership::bounded_lease @public;

struct ActionDescriptor
{
    String name;String namespace_name;
    String[] deprecated_aliases;
    String documentation,deprecation_message,schema_json;
    bool no_json,no_register;
    // Nonempty values imply presence; flags also represent an explicit empty value.
    bool has_documentation,has_deprecation_message;
}
alias ActionBuildFn @private=fn ActionOwner?(ActionType type,ActionJson json,void* callback);
struct ActionDeclaration @private
{
    typeid concrete;ActionOps ops;ActionBuildFn build;void* callback;
    String name,documentation,deprecation_message,schema_json;
    bool registered,no_json;
    bool has_documentation,has_deprecation_message;
}
struct ActionName @private {String name;uint type_index;bool is_alias;}
struct ActionJsonScope @private {ulong generation;bool active;object::Object* root;}
struct ActionJsonToken @private {App* app;ulong identity,generation;uint scope;object::Object* node;}
struct ActionJson {ActionJsonToken token;}
enum ActionJsonKind {OBJECT,ARRAY,STRING,INTEGER,FLOAT,BOOLEAN,NULL}
struct ActionParams {bool present;String json;}
enum ActionBuildKind {SUCCESS,NOT_FOUND,BUILD_ERROR}
struct ActionBuildResult {ActionOwner action;ActionBuildKind kind;fault cause;String requested_name;}
fn ActionOwner? ActionBuildResult.take_action(&self)
{if(self.kind!=ActionBuildKind.SUCCESS)return ACTION_BUILD_ERROR~;return self.action.take();}
fn void ActionBuildResult.dispose(&self)
{if(self.action.app)self.action.release()!!;mem::free(self.requested_name);*self={};}

// Snapshot rows borrow immutable metadata. Keep their explicit snapshot lease
// alive while using these slices; assignment retains no snapshot lease.
struct ActionMetadata
{String name,canonical_name,schema_json,documentation,deprecation_message;typeid concrete;bool is_alias,has_schema;bool has_documentation,has_deprecation_message;}
struct ActionSnapshotData @private {App* app;ActionMetadata[] rows;}
alias ActionSnapshotLeases @private=ownership::bounded_lease::Registry{ActionSnapshotData,8,32};
alias ActionSnapshotLease @private=ownership::bounded_lease::Owner{ActionSnapshotData,8,32};
struct ActionCatalogSnapshot {App* app;ulong identity;ActionSnapshotLease lease;}
enum ActionSchemaKind {UNKNOWN,WITHOUT_SCHEMA,WITH_SCHEMA}
struct ActionSchema {ActionCatalogSnapshot snapshot;uint row;ActionSchemaKind kind;}
struct ActionCatalog @private
{
    ActionDeclaration[ACTION_TYPE_LIMIT] types;uint type_count;
    ActionName[ACTION_NAME_LIMIT] names;uint name_count;
    ActionLeases values;ActionScope[LIMIT] scopes;
    ActionJsonScope[LIMIT] json_scopes;
    ActionSnapshotLeases snapshots;
    bool closed;
}
fn ActionCatalog*? action_catalog(App* app) @private
{validate_app(app)!;if(!app.action_catalog)app.action_catalog=mem::new(ActionCatalog);if(app.action_catalog.closed)return ACTION_CATALOG_CLOSED~;return app.action_catalog;}
fn void? action_catalog_preflight(App* app) @private
{
    if(!app.action_catalog)return;
    app.action_catalog.values.close()!;app.action_catalog.snapshots.close()!;
    foreach(scope:app.action_catalog.json_scopes)if(scope.active)return BORROW_CONFLICT~;
}
fn void close_action_catalog(App* app) @private
{
    if(!app.action_catalog || app.action_catalog.closed)return;
    action_catalog_preflight(app)!!;ActionCatalog* catalog=app.action_catalog;
    foreach(&entry:catalog.types[:catalog.type_count])
    {mem::free(entry.name);mem::free(entry.documentation);mem::free(entry.deprecation_message);mem::free(entry.schema_json);}
    foreach(&entry:catalog.names[:catalog.name_count])mem::free(entry.name);
    // Keep the header until App.close. Checked handles first validate the App;
    // its storage must outlive every checked handle, including stale aliases.
    catalog.closed=true;
}
fn void? App.close_action_catalog(&self)
{(void)action_catalog(self)!;action_catalog_preflight(self)!;close_action_catalog(self);}
fn uint find_action_name(ActionCatalog* catalog,String name) @private
{foreach(i,entry:catalog.names[:catalog.name_count])if(entry.name==name)return (uint)i+1;return 0;}
fn ActionType? declare_action(App* app,typeid concrete,ActionDescriptor descriptor,ActionOps ops,void* callback,ActionBuildFn build=null) @private
{
    ActionCatalog* catalog=action_catalog(app)!;
    if(descriptor.name.contains("::"))return ACTION_INVALID_NAME~;
    String name=descriptor.name;
    if(descriptor.namespace_name.len)name=string::tformat("%s::%s",descriptor.namespace_name,descriptor.name);
    if(catalog.type_count==ACTION_TYPE_LIMIT)return CAPACITY~;
    foreach(entry:catalog.types[:catalog.type_count])if(entry.concrete==concrete)return ACTION_DUPLICATE~;
    if(!descriptor.no_register)
    {
        if(descriptor.deprecated_aliases.len+1>(usz)(ACTION_NAME_LIMIT-catalog.name_count))return CAPACITY~;
        if(find_action_name(catalog,name))return ACTION_DUPLICATE~;
        foreach(i,alias_name:descriptor.deprecated_aliases)
        {
            if(alias_name==name || find_action_name(catalog,alias_name))return ACTION_DUPLICATE~;
            foreach(previous:descriptor.deprecated_aliases[:i])if(previous==alias_name)return ACTION_DUPLICATE~;
        }
    }
    if(descriptor.schema_json.len && !descriptor.no_json)
    {
        @pool()
        {object::Object* schema=json::parse(tmem,descriptor.schema_json,json::JsonFlavor.JSON)!;
        if(!schema.is_map() && !schema.is_bool())return ACTION_JSON_TYPE~;};
    }
    // Publish only after all collision, capacity and schema checks succeed.
    ActionDeclaration entry={.concrete=concrete,.ops=ops,.build=build,.callback=callback,
        .name=name.copy(mem),.documentation=descriptor.documentation.copy(mem),
        .deprecation_message=descriptor.deprecation_message.copy(mem),
        .schema_json=descriptor.no_json ? (String){} : descriptor.schema_json.copy(mem),
        .registered=!descriptor.no_register,.no_json=descriptor.no_json,
        .has_documentation=descriptor.has_documentation || descriptor.documentation.len>0,
        .has_deprecation_message=descriptor.has_deprecation_message || descriptor.deprecation_message.len>0};
    uint index=catalog.type_count;catalog.types[index]=entry;catalog.type_count++;
    if(!descriptor.no_register)
    {
        foreach(alias_name:descriptor.deprecated_aliases)catalog.names[catalog.name_count++]={alias_name.copy(mem),index,true};
        catalog.names[catalog.name_count++]={name.copy(mem),index,false};
    }
    return {app,app.identity,index+1,concrete};
}
fn ActionType? App.action_type_by_id(&self,typeid concrete)
{
    ActionCatalog* catalog=action_catalog(self)!;
    foreach(i,entry:catalog.types[:catalog.type_count])if(entry.registered && entry.concrete==concrete)return {self,self.identity,(uint)i+1,concrete};
    return ACTION_NOT_FOUND~;
}
// Action::name_for_type (action.rs:127-130): static type name, including
// no_register declarations. Copied with the caller allocator; never borrowed.
fn String? App.action_name_for_type(&self,typeid concrete,Allocator allocator)
{
    ActionCatalog* catalog=action_catalog(self)!;
    foreach(entry:catalog.types[:catalog.type_count])if(entry.concrete==concrete)return entry.name.copy(allocator);
    return ACTION_NOT_FOUND~;
}
fn String? ActionType.name_copy(self,Allocator allocator)=>action_declaration(self)!.name.copy(allocator);
fn ActionType? App.action_type_by_name(&self,String name)
{
    ActionCatalog* catalog=action_catalog(self)!;uint found=find_action_name(catalog,name);if(!found)return ACTION_NOT_FOUND~;
    uint index=catalog.names[found-1].type_index;return {self,self.identity,index+1,catalog.types[index].concrete};
}
fn ActionJson? begin_action_json(App* app,object::Object* root) @private
{
    foreach(i,&scope:app.action_catalog.json_scopes)
    {
        if(scope.active || scope.generation==ulong::max)continue;
        scope.generation++;scope.root=root;scope.active=true;
        return {{app,app.identity,scope.generation,(uint)i+1,root}};
    }
    return CAPACITY~;
}
fn void end_action_json(ActionJson view) @private
{ActionJsonScope* scope=&view.token.app.action_catalog.json_scopes[view.token.scope-1];scope.active=false;scope.root=null;}
fn object::Object*? action_json_node(ActionJson view) @private
{
    validate_action_catalog(view.token.app,view.token.identity)!;
    if(!view.token.scope || view.token.scope>LIMIT)return STALE_ACTION~;
    ActionJsonScope* scope=&view.token.app.action_catalog.json_scopes[view.token.scope-1];
    if(!scope.active || scope.generation!=view.token.generation || !view.token.node)return STALE_ACTION~;
    return view.token.node;
}
fn ActionJsonKind? ActionJson.kind(self)
{
    object::Object* node=action_json_node(self)!;
    if(node.is_null())return ActionJsonKind.NULL;if(node.is_map())return ActionJsonKind.OBJECT;
    if(node.is_array())return ActionJsonKind.ARRAY;if(node.is_string())return ActionJsonKind.STRING;
    if(node.is_bool())return ActionJsonKind.BOOLEAN;if(node.is_int())return ActionJsonKind.INTEGER;return ActionJsonKind.FLOAT;
}
fn ActionJson? ActionJson.field(self,String name)
{object::Object* node=action_json_node(self)!;if(!node.is_map())return ACTION_JSON_TYPE~;ActionJson result=self;result.token.node=node.get(name)!;return result;}
fn bool? ActionJson.has_field(self,String name)
{object::Object* node=action_json_node(self)!;if(!node.is_map())return ACTION_JSON_TYPE~;if(catch node.get(name))return false;return true;}
fn usz? ActionJson.len(self)
{object::Object* node=action_json_node(self)!;if(!node.is_map() && !node.is_array())return ACTION_JSON_TYPE~;return (usz)node.len();}
fn ActionJson? ActionJson.at(self,usz index)
{
    object::Object* node=action_json_node(self)!;if(!node.is_array())return ACTION_JSON_TYPE~;
    if(index>=(usz)node.len())return ACTION_JSON_FIELD~;
    ActionJson result=self;result.token.node=node.get_at((sz)index);return result;
}
// Explicit descriptor policy: required fields + allowed optional fields. Unknown
// keys are rejected only when the builder calls this strict helper.
fn void? ActionJson.require_fields(self,String[] required,String[] optional={})
{
    object::Object* node=action_json_node(self)!;if(!node.is_map())return ACTION_JSON_TYPE~;
    foreach(key:required)if(!self.has_field(key)!)return ACTION_JSON_FIELD~;
    if(node.type==void)return;
    @pool()
    {
        foreach(key:node.map.keys(tmem))
        {
            bool allowed=false;foreach(candidate:required)if(key==candidate)allowed=true;
            foreach(candidate:optional)if(key==candidate)allowed=true;
            if(!allowed)return ACTION_JSON_FIELD~;
        }
    };
}
fn long? ActionJson.integer(self)
{
    object::Object* node=action_json_node(self)!;if(!node.is_int())return ACTION_JSON_TYPE~;
    if(node.i<long::min || node.i>long::max)return ACTION_JSON_TYPE~;return (long)node.i;
}
fn bool? ActionJson.boolean(self)
{object::Object* node=action_json_node(self)!;if(!node.is_bool())return ACTION_JSON_TYPE~;return node.b;}
fn double? ActionJson.floating(self)
{object::Object* node=action_json_node(self)!;if(!node.is_float())return ACTION_JSON_TYPE~;return node.f;}
// Return an independent allocation; no JSON DOM string escapes its scope.
fn String? ActionJson.string_copy(self,Allocator allocator)
{object::Object* node=action_json_node(self)!;if(!node.is_string())return ACTION_JSON_TYPE~;return node.s.copy(allocator);}
fn ActionBuildResult? App.build_action(&self,String name,ActionParams params={})
{
    ActionCatalog* catalog=action_catalog(self)!;
    ActionBuildResult result={.kind=ActionBuildKind.NOT_FOUND,.requested_name=name.copy(mem)};
    uint found=find_action_name(catalog,name);if(!found)return result;
    uint index=catalog.names[found-1].type_index;ActionDeclaration* declaration=&catalog.types[index];
    result.kind=ActionBuildKind.BUILD_ERROR;
    if(declaration.no_json || !declaration.build){result.cause=ACTION_NO_JSON;return result;}
    @pool()
    {
        object::Object*? parsed=json::parse(tmem,params.present ? params.json : "{}",json::JsonFlavor.JSON);
        if(catch error=parsed){result.cause=error;return result;}
        object::Object* root=parsed;
        ActionJson? started=begin_action_json(self,root);
        if(catch error=started){result.cause=error;return result;}
        ActionJson view=started;defer end_action_json(view);
        ActionOwner? built=declaration.build({self,self.identity,index+1,declaration.concrete},view,declaration.callback);
        if(catch error=built){result.cause=error;return result;}
        result.action=built;result.kind=ActionBuildKind.SUCCESS;return result;
    };
}
fn ActionBuildResult? App.build_action_type(&self,typeid concrete)
{ActionType type=self.action_type_by_id(concrete)!;return self.build_action(action_declaration(type)!.name);}

fn void ActionSnapshotData.dispose(&self)
{mem::free(self.rows);detach_resource(self.app);*self={};}
fn ActionCatalogSnapshot? App.all_action_names(&self)
{
    ActionCatalog* catalog=action_catalog(self)!;
    ActionMetadata[] rows=mem::new_array(ActionMetadata,catalog.name_count);defer catch mem::free(rows);
    foreach(i,name:catalog.names[:catalog.name_count])
    {
        ActionDeclaration entry=catalog.types[name.type_index];
        rows[i]={.name=name.name,.canonical_name=entry.name,.schema_json=entry.schema_json,
            .documentation=entry.documentation,.deprecation_message=entry.deprecation_message,
            .concrete=entry.concrete,.is_alias=name.is_alias,.has_schema=entry.schema_json.len>0,
            .has_documentation=entry.has_documentation,.has_deprecation_message=entry.has_deprecation_message};
    }
    attach_resource(self)!;defer catch detach_resource(self);
    ActionSnapshotLease lease=catalog.snapshots.new({self,rows})!;return {self,self.identity,lease};
}
fn ActionSnapshotData*? action_snapshot(ActionCatalogSnapshot snapshot) @private
{
    validate_action_catalog(snapshot.app,snapshot.identity)!;
    if(snapshot.lease.registry!=&snapshot.app.action_catalog.snapshots)return STALE_ACTION~;
    return bounded_lease::access{ActionSnapshotData,8,32}(snapshot.lease);
}
fn usz? ActionCatalogSnapshot.len(self)=>action_snapshot(self)!.rows.len;
fn ActionMetadata? ActionCatalogSnapshot.get(self,usz index)
{ActionSnapshotData* data=action_snapshot(self)!;if(index>=data.rows.len)return CAPACITY~;return data.rows[index];}
fn ActionCatalogSnapshot? ActionCatalogSnapshot.clone(self)
{(void)action_snapshot(self)!;return {self.app,self.identity,self.lease.clone()!};}
fn ActionCatalogSnapshot ActionCatalogSnapshot.take(&self)
{ActionCatalogSnapshot result=*self;*self={};return result;}
fn void? ActionCatalogSnapshot.release(&self)
{(void)action_snapshot(*self)!;self.lease.release()!;*self={};}
fn ActionSchema? App.action_schema_by_name(&self,String name)
{
    ActionCatalogSnapshot snapshot=self.all_action_names()!;ActionSchema result={.snapshot=snapshot};
    for(usz i=0;i<snapshot.len()!;i++)
    {ActionMetadata row=snapshot.get(i)!;if(row.name==name){result.row=(uint)i;result.kind=row.has_schema ? ActionSchemaKind.WITH_SCHEMA : ActionSchemaKind.WITHOUT_SCHEMA;return result;}}
    return result;
}
fn String? ActionSchema.json(self)
{(void)action_snapshot(self.snapshot)!;if(self.kind!=ActionSchemaKind.WITH_SCHEMA)return ACTION_NOT_FOUND~;return self.snapshot.get(self.row)!.schema_json;}
fn void? ActionSchema.release(&self){self.snapshot.release()!;*self={};}
