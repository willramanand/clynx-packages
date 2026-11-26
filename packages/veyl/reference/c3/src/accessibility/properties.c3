module accessibility;
import std::math, text::unicode;
fn bool rect_valid(Rect value) @private => math::is_finite(value.x) && math::is_finite(value.y) &&
    math::is_finite(value.width) && math::is_finite(value.height) && value.width>=0 && value.height>=0 &&
    math::is_finite(value.x+value.width) && math::is_finite(value.y+value.height);
fn uint find(Data* data,NodeId id) @private
{ foreach (i,node : data.nodes[:data.count]) if (node.id==id) return (uint)i+1; return 0; }
fn bool descendant(Data* data,NodeId node,NodeId ancestor,bool proper=false) @private
{
    if (proper && node==ancestor) return false;
    for (uint i=0;i<NODE_LIMIT;i++)
    {
        if (node==ancestor) return true;
        if (node==ROOT) return false;
        uint index=find(data,node); if (!index) return false; node=data.nodes[index-1].parent;
    }
    return false;
}
fn bool boundary(String value,uint position) @private => position<=value.len &&
    (position==value.len || (value[position]&0xc0)!=0x80);
fn bool characters_valid(Data* data,Node* node) @private
{
    ByteRef units=node.characters;
    if (!units.present) return !units.offset && !units.length;
    if (node.role!=Role.TEXT_RUN || units.offset>data.character_count || units.length>data.character_count-units.offset) return false;
    TextRef value=node.strings[(uint)StringProperty.VALUE]; if (!value.present) return false;
    String text=(String)data.text[value.offset:value.length]; uint offset=0;
    foreach (length : data.characters[units.offset:units.length])
    {
        uint count=(uint)length;
        if (!count || count>text.len-offset) return false;
        offset+=count;
        if (!boundary(text,offset)) return false;
        // AccessKit defines a CRLF hard break as one authored character.
        if (offset && offset<text.len && text[offset-1]=='\r' && text[offset]=='\n') return false;
    }
    return offset==text.len;
}
fn bool node_valid(Data* data,Node* node,bool assigned) @private
{
    if ((uint)node.role>181 || node.actions & ~0x003fffffU || node.flags & ~0x0003ffffU || (assigned && !node.incarnation)) return false;
    if ((!node.selected.present && node.selected.value) || (!node.expanded.present && node.expanded.value) ||
        (uint)node.toggled.value>2 || (!node.toggled.present && node.toggled.value!=Toggled.FALSE) ||
        (uint)node.orientation.value>1 || (!node.orientation.present && node.orientation.value!=Orientation.HORIZONTAL) ||
        (uint)node.live.value>2 || (!node.live.present && node.live.value!=Live.OFF) ||
        (uint)node.direction.value>3 || (!node.direction.present && node.direction.value!=TextDirection.LEFT_TO_RIGHT)) return false;
    foreach (number : node.numbers) if (!math::is_finite(number.value) || (!number.present && number.value!=0)) return false;
    foreach (number : node.indices) if (!number.present && number.value) return false;
    foreach (text : node.strings)
    {
        if (!text.present) { if (text.offset || text.length) return false; continue; }
        if (text.offset>data.text_count || text.length>data.text_count-text.offset || text.length>PROPERTY_TEXT_LIMIT ||
            !unicode::valid_utf8((String)data.text[text.offset:text.length])) return false;
    }
    Geometry geometry=node.geometry;
    if (geometry.present)
    {
        if (!rect_valid(geometry.logical) || !rect_valid(geometry.device) || !math::is_finite(geometry.scale) || geometry.scale<=0 ||
            geometry.device.x!=geometry.logical.x*geometry.scale || geometry.device.y!=geometry.logical.y*geometry.scale ||
            geometry.device.width!=geometry.logical.width*geometry.scale || geometry.device.height!=geometry.logical.height*geometry.scale) return false;
    }
    else if (geometry.scale || geometry.logical.x || geometry.logical.y || geometry.logical.width || geometry.logical.height ||
        geometry.device.x || geometry.device.y || geometry.device.width || geometry.device.height) return false;
    return characters_valid(data,node);
}
fn bool selection_valid(Data* data,NodeId target,TextSelection selected) @private
{
    TextPosition[2] positions={selected.anchor,selected.focus};
    foreach (position : positions)
    {
        uint index=find(data,position.node); if (!index) return false;
        Node* node=&data.nodes[index-1];
        if (node.role!=Role.TEXT_RUN || !node.characters.present || position.character>node.characters.length ||
            !descendant(data,position.node,target)) return false;
    }
    return true;
}
fn bool data_valid(Data* data,bool assigned=true) @private
{
    if (!data.count || data.count>NODE_LIMIT || data.text_count>TEXT_LIMIT || data.character_count>CHARACTER_LIMIT || data.relation_count>RELATION_LIMIT) return false;
    if (data.nodes[0].id!=ROOT || data.nodes[0].parent!=ROOT || data.nodes[0].role!=Role.WINDOW) return false;
    foreach (i,&node : data.nodes[:data.count])
    {
        if (!node_valid(data,node,assigned)) return false;
        // The native AccessKit bridge unwraps a TextRun value and stops text
        // traversal at a run: a TextRun carries characters and is a leaf.
        if (node.role==Role.TEXT_RUN && !node.characters.present) return false;
        for (uint j=0;j<i;j++) if (data.nodes[j].id==node.id) return false;
        if (i)
        {
            uint parent=find(data,node.parent); if (!parent || parent>(uint)i || data.nodes[parent-1].role==Role.TEXT_RUN) return false;
            uint depth=1; NodeId cursor=node.parent;
            while (cursor!=ROOT) { if (++depth>DEPTH_LIMIT) return false; uint index=find(data,cursor); if (!index) return false; cursor=data.nodes[index-1].parent; }
        }
        if (node.has_selection && !selection_valid(data,node.id,node.selection)) return false;
        if (!node.has_selection && (node.selection.anchor.node!=ROOT || node.selection.anchor.character || node.selection.focus.node!=ROOT || node.selection.focus.character)) return false;
    }
    foreach (relation : data.relations[:data.relation_count]) if ((uint)relation.kind>4 || !find(data,relation.source) || !find(data,relation.target)) return false;
    if (data.has_focus)
    {
        uint focus=find(data,data.real_focus); if (!focus || (data.real_focus!=ROOT && !(data.nodes[focus-1].actions&(1U<<(uint)Action.FOCUS)))) return false;
    }
    else if (data.real_focus!=ROOT) return false;
    if (data.has_active_descendant && (!data.has_focus || !find(data,data.active_descendant) || !descendant(data,data.active_descendant,data.real_focus,true))) return false;
    NodeId expected=data.has_active_descendant ? data.active_descendant : data.has_focus ? data.real_focus : ROOT;
    return data.reported_focus==expected;
}
fn uint? frame_node(Draft* draft,NodeId id) @private
{
    if (!draft.active) return poison(draft,INACTIVE)~;
    uint index=find(&draft.snapshot.data,id); if (!index) return poison(draft,INVALID_NODE)~; return index-1;
}
fn void? Frame.text(self,NodeId id,StringProperty property,String value)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)property>19 || value.len>PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(value)) return poison(draft,INVALID_PROPERTY)~;
    Data* data=&draft.snapshot.data;
    if (value.len>(sz)(TEXT_LIMIT-data.text_count)) return poison(draft,CAPACITY)~;
    TextRef text={data.text_count,(uint)value.len,true};
    foreach (i,byte : value) data.text[data.text_count+i]=byte;
    data.text_count+=(uint)value.len; data.nodes[index].strings[(uint)property]=text;
}
fn void? Frame.clear_text(self,NodeId id,StringProperty property)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)property>19) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].strings[(uint)property]={};
}
fn void? Frame.number(self,NodeId id,NumberProperty property,double value,bool present=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)property>10 || !math::is_finite(value)) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].numbers[(uint)property]={present,present ? value : 0};
}
fn void? Frame.index(self,NodeId id,IndexProperty property,ulong value,bool present=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)property>8) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].indices[(uint)property]={present,present ? value : 0};
}
fn void? Frame.flag(self,NodeId id,Flag flag,bool enabled=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)flag>17) return poison(draft,INVALID_PROPERTY)~;
    if (enabled) { draft.snapshot.data.nodes[index].flags|=1U<<(uint)flag; }
    else { draft.snapshot.data.nodes[index].flags&=~(1U<<(uint)flag); }
}
fn void? Frame.support(self,NodeId id,Action action,bool enabled=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)action>21) return poison(draft,INVALID_PROPERTY)~;
    if (enabled) { draft.snapshot.data.nodes[index].actions|=1U<<(uint)action; }
    else { draft.snapshot.data.nodes[index].actions&=~(1U<<(uint)action); }
}
fn void? Frame.selected(self,NodeId id,bool value,bool present=true)
{ Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!; draft.snapshot.data.nodes[index].selected={present,present && value}; }
fn void? Frame.expanded(self,NodeId id,bool value,bool present=true)
{ Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!; draft.snapshot.data.nodes[index].expanded={present,present && value}; }
fn void? Frame.toggled(self,NodeId id,Toggled value,bool present=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)value>2) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].toggled={present,present ? value : Toggled.FALSE};
}
fn void? Frame.orientation(self,NodeId id,Orientation value,bool present=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)value>1) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].orientation={present,present ? value : Orientation.HORIZONTAL};
}
fn void? Frame.live(self,NodeId id,Live value,bool present=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)value>2) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].live={present,present ? value : Live.OFF};
}
fn void? Frame.direction(self,NodeId id,TextDirection value,bool present=true)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if ((uint)value>3) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].direction={present,present ? value : TextDirection.LEFT_TO_RIGHT};
}
fn void? Frame.bounds(self,NodeId id,Rect logical,double scale=1)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!;
    if (!rect_valid(logical) || !math::is_finite(scale) || scale<=0) return poison(draft,INVALID_PROPERTY)~;
    Rect device={logical.x*scale,logical.y*scale,logical.width*scale,logical.height*scale};
    if (!rect_valid(device)) return poison(draft,INVALID_PROPERTY)~;
    draft.snapshot.data.nodes[index].geometry={true,logical,device,scale};
}
fn void? Frame.character_lengths(self,NodeId id,char[] lengths)
{
    Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!; Data* data=&draft.snapshot.data;
    if (lengths.len>(sz)(CHARACTER_LIMIT-data.character_count)) return poison(draft,CAPACITY)~;
    Node staged=data.nodes[index]; staged.characters={data.character_count,(uint)lengths.len,true};
    foreach (i,length : lengths) data.characters[data.character_count+i]=length;
    uint previous=data.character_count; data.character_count+=(uint)lengths.len;
    if (!characters_valid(data,&staged)) { data.character_count=previous; return poison(draft,INVALID_PROPERTY)~; }
    data.nodes[index].characters=staged.characters;
}
fn void? Frame.selection(self,NodeId id,TextSelection selection)
{ Draft* draft=frame_state(self)!; uint index=frame_node(draft,id)!; draft.snapshot.data.nodes[index].selection=selection; draft.snapshot.data.nodes[index].has_selection=true; }
fn void? Frame.relate(self,NodeId source,RelationKind kind,NodeId target)
{
    Draft* draft=frame_state(self)!; (void)frame_node(draft,source)!;
    if ((uint)kind>4) return poison(draft,INVALID_PROPERTY)~;
    Data* data=&draft.snapshot.data;
    if (data.relation_count==RELATION_LIMIT) return poison(draft,CAPACITY)~;
    data.relations[data.relation_count++]={source,target,kind};
}
