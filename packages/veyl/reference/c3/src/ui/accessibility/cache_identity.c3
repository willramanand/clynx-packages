// Compare owned authored semantics by meaningful copied content and live
// handler resource identity. Never compare cloned lease/backing addresses or
// copy committed semantic bank indexes into a future frame. Selected GPUI view
// reuse, Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module ui::accessibility;
import ui::elements @public;
fn bool? same_cache_semantics(Owned* a,Owned* b) @private @noinline
{
    if(!a||!b)return a==b;
    Semantics* x=&a.value;Semantics* y=&b.value;
    if(x.has_editor_text!=y.has_editor_text || x.editor_selection.anchor!=y.editor_selection.anchor || x.editor_selection.caret!=y.editor_selection.caret)return false;
    if(x.has_role!=y.has_role || x.role!=y.role || x.active_descendant!=y.active_descendant || x.string_mask!=y.string_mask || x.flags!=y.flags || x.builtin_actions!=y.builtin_actions || x.relation_count!=y.relation_count || x.handler_count!=y.handler_count)return false;
    for(uint i=0;i<x.strings.len;i++)if(x.strings[i]!=y.strings[i])return false;
    for(uint i=0;i<x.numbers.len;i++)if(x.numbers[i].present!=y.numbers[i].present || x.numbers[i].value!=y.numbers[i].value)return false;
    for(uint i=0;i<x.indices.len;i++)if(x.indices[i].present!=y.indices[i].present || x.indices[i].value!=y.indices[i].value)return false;
    if(x.selected.present!=y.selected.present || x.selected.value!=y.selected.value || x.expanded.present!=y.expanded.present || x.expanded.value!=y.expanded.value || x.toggled.present!=y.toggled.present || x.toggled.value!=y.toggled.value || x.orientation.present!=y.orientation.present || x.orientation.value!=y.orientation.value || x.live.present!=y.live.present || x.live.value!=y.live.value || x.direction.present!=y.direction.present || x.direction.value!=y.direction.value)return false;
    for(uint i=0;i<x.relation_count;i++)if(x.relations[i].kind!=y.relations[i].kind || !ui::elements::path_equals(&x.relations[i].target,&y.relations[i].target))return false;
    for(uint i=0;i<x.handler_count;i++)if(handler_data(x.handlers[i])! != handler_data(y.handlers[i])!)return false;
    return true;
}
