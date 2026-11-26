module platform::a11y_native @private;
import accessibility @public, gpui;
alias a11y=module accessibility;
fn void? result(int status)
{
    switch(status) {
        case 0: return; case 2:return a11y::CAPACITY~;case 3:return a11y::STALE_PUBLICATION~;
        case 4:return gpui::WRONG_THREAD~;case 5:return a11y::CLOSED~;case 6:return a11y::PROVIDER_BUSY~;
        case 8:return a11y::PROVIDER_UNAVAILABLE~;case 9:return a11y::GENERATION_EXHAUSTED~;
        default:return a11y::PROVIDER_FAILED~;
    }
}
fn void? encode(a11y::Snapshot* source,Snapshot* output)
{
    if(!source || !output)return a11y::INVALID_OUTPUT~;
    if(!source.valid()!)return a11y::INVALID_SNAPSHOT~;
    *output={};output.abi=2;output.tree=source.tree;output.revision=source.revision;output.focus=(ulong)source.data.reported_focus;
    output.node_count=source.data.count;output.text_count=source.data.text_count;output.character_count=source.data.character_count;output.relation_count=source.data.relation_count;
    output.text=source.data.text;output.characters=source.data.characters;
    foreach(i,source_node:source.data.nodes[:source.data.count]) {
        Node* node=&output.nodes[i];node.id=(ulong)source_node.id;node.parent=(ulong)source_node.parent;node.incarnation=source_node.incarnation;
        node.role=(uint)source_node.role;node.flags=source_node.flags;node.actions=source_node.actions;
        node.states={(source_node.selected.present ? (uint)source_node.selected.value:uint::max),
            (source_node.expanded.present ? (uint)source_node.expanded.value:uint::max),
            (source_node.toggled.present ? (uint)source_node.toggled.value:uint::max),
            (source_node.orientation.present ? (uint)source_node.orientation.value:uint::max),
            (source_node.live.present ? (uint)source_node.live.value:uint::max),
            (source_node.direction.present ? (uint)source_node.direction.value:uint::max)};
        foreach(j,value:source_node.numbers)if(value.present){node.number_mask|=1U<<(uint)j;node.numbers[j]=value.value;}
        foreach(j,value:source_node.indices)if(value.present){node.index_mask|=1U<<(uint)j;node.indices[j]=value.value;}
        foreach(j,value:source_node.strings)if(value.present)node.strings[j]={value.offset,value.length,1};
        if(source_node.geometry.present){a11y::Rect bounds=source_node.geometry.device;node.geometry=1;node.bounds={bounds.x,bounds.y,bounds.width,bounds.height};}
        if(source_node.characters.present){node.characters=1;node.character_offset=source_node.characters.offset;node.character_count=source_node.characters.length;}
        if(source_node.has_selection){node.selection=1;node.anchor=(ulong)source_node.selection.anchor.node;node.anchor_character=source_node.selection.anchor.character;
            node.focus=(ulong)source_node.selection.focus.node;node.focus_character=source_node.selection.focus.character;}
    }
    foreach(i,relation:source.data.relations[:source.data.relation_count])output.relations[i]={(ulong)relation.source,(ulong)relation.target,(uint)relation.kind};
}
fn a11y::ProviderStatus? decode_status(Status status)
{
    if(status.flags&~7U)return a11y::PROVIDER_FAILED~;
    a11y::ProviderStatus value={(status.flags&1)!=0,(status.flags&2)!=0,(status.flags&4)!=0,status.generation,status.demand,status.tree,status.revision,
        status.pending,status.dropped,status.unsupported,status.failed_wakes};
    if(!value.valid())return a11y::PROVIDER_FAILED~;return value;
}
fn a11y::ActionRequest? decode_request(Request* source)
{
    if(!source.target.tree || !source.target.revision || !source.target.incarnation || source.action>21 || source.kind>8 || source.unit>1 || source.hint>5 || source.length>2048)return a11y::INVALID_REQUEST~;
    a11y::ActionRequest output={.target={source.target.tree,source.target.revision,(a11y::NodeId)source.target.id,source.target.incarnation},.action=(a11y::Action)source.action,
        .data={.kind=(a11y::DataKind)source.kind,.custom_id=source.custom_id,.number=source.number,.point={source.x,source.y},.unit=(a11y::ScrollUnit)source.unit,
            .hint=(a11y::ScrollHint)source.hint,.selection={{(a11y::NodeId)source.anchor,source.anchor_character},{(a11y::NodeId)source.focus,source.focus_character}},
            .length=source.length,.value=source.value}};
    if(!output.data.valid(output.action))return a11y::INVALID_REQUEST~;return output;
}
