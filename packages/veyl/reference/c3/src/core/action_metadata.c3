// Selected catalog facade adaptation from Zed GPUI app.rs:2809-2837 and
// action.rs:325-332,369-410 at f0d896f2c18a543335eb155f729d36b624695591
// (Apache-2.0). Explicit schema text replaces schemars generation.
module gpui;

enum ActionMetadataCatalogKind {SCHEMAS,DEPRECATED_ALIASES,DEPRECATION_MESSAGES,DOCUMENTATION}
// Explicit owner. Assignment retains nothing. Rows are checked references to
// this lease, not owners; copy strings before releasing the catalog.
struct ActionMetadataCatalog {ActionCatalogSnapshot snapshot;ActionMetadataCatalogKind kind;}
struct ActionMetadataEntry {ActionMetadataCatalog catalog;usz index;}

fn ActionMetadataCatalog? App.action_schemas(&self)
{return {self.all_action_names()!,ActionMetadataCatalogKind.SCHEMAS};}
fn ActionMetadataCatalog? App.deprecated_actions_to_preferred_actions(&self)
{return {self.all_action_names()!,ActionMetadataCatalogKind.DEPRECATED_ALIASES};}
fn ActionMetadataCatalog? App.action_deprecation_messages(&self)
{return {self.all_action_names()!,ActionMetadataCatalogKind.DEPRECATION_MESSAGES};}
fn ActionMetadataCatalog? App.action_documentation(&self)
{return {self.all_action_names()!,ActionMetadataCatalogKind.DOCUMENTATION};}

fn bool action_metadata_included(ActionMetadataCatalogKind kind,ActionMetadata row) @private
{
    switch(kind)
    {
        case SCHEMAS:return true;
        case DEPRECATED_ALIASES:return row.is_alias;
        case DEPRECATION_MESSAGES:return !row.is_alias && row.has_deprecation_message;
        case DOCUMENTATION:return !row.is_alias && row.has_documentation;
    }
}
fn ActionMetadata? action_metadata_row(ActionMetadataCatalog catalog,usz index) @private
{
    usz count=0;
    foreach(row:action_snapshot(catalog.snapshot)!.rows)
    {if(action_metadata_included(catalog.kind,row)){if(count++==index)return row;}}
    return CAPACITY~;
}
fn usz? ActionMetadataCatalog.len(self)
{
    usz count=0;foreach(row:action_snapshot(self.snapshot)!.rows)
        if(action_metadata_included(self.kind,row))count++;
    return count;
}
fn ActionMetadataEntry? ActionMetadataCatalog.get(self,usz index)
{(void)action_metadata_row(self,index)!;return {self,index};}
fn ActionMetadataEntry? ActionMetadataCatalog.find(self,String name)
{
    usz index=0;foreach(row:action_snapshot(self.snapshot)!.rows)
    {
        if(!action_metadata_included(self.kind,row))continue;
        if(row.name==name)return {self,index};index++;
    }
    return ACTION_NOT_FOUND~;
}
fn ActionMetadataCatalog? ActionMetadataCatalog.clone(self)
{return {self.snapshot.clone()!,self.kind};}
fn ActionMetadataCatalog ActionMetadataCatalog.take(&self)
{ActionMetadataCatalog result=*self;*self={};return result;}
fn void? ActionMetadataCatalog.release(&self)
{self.snapshot.release()!;*self={};}

// No borrowed metadata string escapes these facade methods. Each call validates
// the originating lease, App identity/address/thread and catalog state.
fn String? ActionMetadataEntry.name_copy(self,Allocator allocator)
{return action_metadata_row(self.catalog,self.index)!.name.copy(allocator);}
fn String? ActionMetadataEntry.value_copy(self,Allocator allocator)
{
    ActionMetadata row=action_metadata_row(self.catalog,self.index)!;
    switch(self.catalog.kind)
    {
        case SCHEMAS:if(!row.has_schema)return ACTION_NOT_FOUND~;return row.schema_json.copy(allocator);
        case DEPRECATED_ALIASES:return row.canonical_name.copy(allocator);
        case DEPRECATION_MESSAGES:return row.deprecation_message.copy(allocator);
        case DOCUMENTATION:return row.documentation.copy(allocator);
    }
}
fn ActionSchemaKind? ActionMetadataEntry.schema_kind(self)
{
    ActionMetadata row=action_metadata_row(self.catalog,self.index)!;
    if(self.catalog.kind!=ActionMetadataCatalogKind.SCHEMAS)return ACTION_TYPE_MISMATCH~;
    return row.has_schema ? ActionSchemaKind.WITH_SCHEMA : ActionSchemaKind.WITHOUT_SCHEMA;
}
