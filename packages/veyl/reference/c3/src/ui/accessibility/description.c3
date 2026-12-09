module ui::accessibility;
import accessibility @public,gpui @public,text::unicode,std::math,ui::elements;
alias a11y=module accessibility;
fn bool Semantics.empty(&self)
{
    if(self.has_role || self.active_descendant || self.string_mask || self.flags || self.builtin_actions || self.relation_count || self.handler_count || self.has_editor_text || self.selected.present || self.expanded.present || self.toggled.present || self.orientation.present || self.live.present || self.direction.present)return false;
    foreach(number:self.numbers)if(number.present || number.value)return false;
    foreach(index:self.indices)if(index.present || index.value)return false;
    return true;
}
fn bool Semantics.valid(&self)
{
    if((uint)self.role>181 || (!self.has_role && self.role!=a11y::Role.UNKNOWN) || self.string_mask & ~0xfffffU || self.flags & ~0x3ffffU || self.builtin_actions & ~7U || self.handler_count>HANDLER_LIMIT || self.relation_count>RELATION_LIMIT)return false;
    if((!self.selected.present && self.selected.value) || (!self.expanded.present && self.expanded.value) || (uint)self.toggled.value>2 || (!self.toggled.present && self.toggled.value!=a11y::Toggled.FALSE) || (uint)self.orientation.value>1 || (!self.orientation.present && self.orientation.value!=a11y::Orientation.HORIZONTAL) || (uint)self.live.value>2 || (!self.live.present && self.live.value!=a11y::Live.OFF) || (uint)self.direction.value>3 || (!self.direction.present && self.direction.value!=a11y::TextDirection.LEFT_TO_RIGHT))return false;
    foreach(number:self.numbers)if(!math::is_finite(number.value) || (!number.present && number.value!=0))return false;
    foreach(index:self.indices)if(!index.present && index.value)return false;
    foreach(index,value:self.strings)
    {if(value.len>a11y::PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(value) || (!(self.string_mask&(1U<<(uint)index)) && value.len))return false;}
    foreach(relation:self.relations[:self.relation_count])
    {
        if((uint)relation.kind>4 || !relation.target.depth || relation.target.depth>ui::elements::DEPTH)return false;
        foreach(key:relation.target.keys[:relation.target.depth])if(!key)return false;
    }
    if(self.has_editor_text)
    {
        if(!(self.string_mask&(1U<<(uint)a11y::StringProperty.VALUE)) || !valid_editor_text(self.strings[(uint)a11y::StringProperty.VALUE],self.editor_selection))return false;
    }
    else if(self.editor_selection.anchor || self.editor_selection.caret)return false;
    return true;
}
fn bool SemanticRef.empty(self)=>!self.source && !self.overrides && !self.handlers.len && !self.label.len && !self.author_id.len;
fn bool SemanticRef.valid(self)
{
    if(self.overrides & ~0x1ffU || (uint)self.role>181 || (!(self.overrides&1) && self.role!=a11y::Role.UNKNOWN) || self.handlers.len>HANDLER_LIMIT || (!(self.overrides&8) && self.handlers.len))return false;
    if(self.label.len>a11y::PROPERTY_TEXT_LIMIT || self.author_id.len>a11y::PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(self.label) || !unicode::valid_utf8(self.author_id) || (!(self.overrides&2) && self.label.len) || (!(self.overrides&4) && self.author_id.len))return false;
    return !self.source || self.source.valid();
}
fn Semantics resolve_description(SemanticRef reference) @private
{
    Semantics result;if(reference.source)result=*reference.source;
    uint mask=reference.overrides;
    if(mask&1){result.has_role=true;result.role=reference.role;}
    if(mask&2){result.strings[(uint)a11y::StringProperty.LABEL]=reference.label;result.string_mask|=1U<<(uint)a11y::StringProperty.LABEL;}
    if(mask&4){result.strings[(uint)a11y::StringProperty.AUTHOR_ID]=reference.author_id;result.string_mask|=1U<<(uint)a11y::StringProperty.AUTHOR_ID;}
    if(mask&8){result.handlers={};result.handler_count=(uint)reference.handlers.len;foreach(i,handler:reference.handlers)result.handlers[i]=handler;}
    if(mask&16)result.active_descendant=(bool)(mask&32);
    result.builtin_actions|=(mask>>6)&7;
    return result;
}
fn Owned*? copy_description(SemanticRef reference,gpui::App* app) @private
{
    if(!reference.valid())return INVALID_SEMANTICS~;
    if(reference.empty())return null;
    return copy_nonempty_description(reference,app);
}
// Keep optional rich tables out of ordinary Element/dynamic admission frames,
// including optimized inlining. Only opted-in descriptions pay this stack cost.
fn Owned*? copy_nonempty_description(SemanticRef reference,gpui::App* app) @private @noinline
{
    Semantics source=resolve_description(reference);
    if(source.empty())return null;
    uint bytes=0;foreach(value:source.strings){if(value.len>(sz)(a11y::TEXT_LIMIT-bytes))return a11y::CAPACITY~;bytes+=(uint)value.len;}
    Owned* result=mem::new(Owned);result.value=source;result.value.handlers={};result.value.handler_count=0;
    result.bytes=mem::new_array(char,bytes);defer catch drop_description(result);
    uint offset=0;
    foreach(index,value:source.strings)
    {
        foreach(i,byte:value)result.bytes[offset+i]=byte;
        result.value.strings[index]=(String)result.bytes[offset:value.len];offset+=(uint)value.len;
    }
    foreach(handler:source.handlers[:source.handler_count])
    {
        (void)handler.action()!;if(handler.registry.app!=app)return gpui::WRONG_APP~;
        result.value.handlers[result.value.handler_count++]=handler.clone()!;
    }
    return result;
}
fn void drop_description(Owned* description) @private
{
    if(!description)return;
    while(description.value.handler_count)description.value.handlers[--description.value.handler_count].dispose();
    mem::free(description.bytes);mem::free(description);
}
