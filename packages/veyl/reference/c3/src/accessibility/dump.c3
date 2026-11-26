// Deterministic text / JSON dump of a copied accessibility Snapshot (`a11y-dump/1`).
// Design: docs/architecture/accessibility.md (Diagnostics / inspector, Format bumps).
// Field selection follows the shape of GPUI window/a11y/debug.rs at f0d896f2 (Zed Industries, Apache-2.0);
// the format, ordering and escaping are original. Output order is depth-first preorder: nesting from the parent
// links, siblings in array order (data_valid: parent before child), so two dumps of equal snapshots are byte-equal. Geometry is opt-in because logical
// and device bounds change with window size and scale, which would make tree goldens brittle.
// Text mode: one node per line, indent = depth. JSON mode: one node object per line. Every u64 (ids, incarnations,
// indices) is its exact decimal; JSON consumers that parse numbers as doubles lose precision above 2^53.
module accessibility;
import std::io;

enum DumpMode : uint { TEXT, JSON }
const String DUMP_FORMAT="a11y-dump/1";

struct DumpWriter @private { char[] out; usz len; }
// Always counts; copies only while the whole piece still fits, so a too-small buffer is detected by len>out.len.
fn void DumpWriter.put(&self,String text)
{
    if (text.len && self.len<=self.out.len && text.len<=self.out.len-self.len) mem::copy(self.out.ptr+self.len,text.ptr,text.len);
    self.len+=text.len;
}
fn void DumpWriter.ch(&self,char value) { char[1] one={value}; self.put((String)one[..]); }
fn void DumpWriter.dec(&self,ulong value)
{
    char[20] digits; uint start=20;
    do { digits[--start]=(char)('0'+value%10); value/=10; } while (value);
    self.put((String)digits[start..]);
}
fn void DumpWriter.num(&self,double value)
{
    if (value==0) value=0; // canonical zero: -0 prints as 0
    char[40] buffer; String text;
    String[3] formats={"%.15g","%.16g","%.17g"};
    // Shortest of 15..17 significant digits that round-trips, so 0.1 stays 0.1 and no value loses precision.
    foreach (format : formats)
    {
        text=(String)io::bprintf(buffer[..],format,value)!!;
        double? back=text.to_double();
        if (try back && back==value) break;
    }
    self.put(text);
}
fn void DumpWriter.lower(&self,String name)
{ foreach (c : name) self.ch(c>='A'&&c<='Z' ? (char)(c+32) : c); }
fn void DumpWriter.quoted(&self,String text)
{
    String hex="0123456789abcdef";
    self.ch('"');
    foreach (c : text)
    {
        switch
        {
            case c=='"': self.put("\\\"");
            case c=='\\': self.put("\\\\");
            case c=='\n': self.put("\\n");
            case c=='\r': self.put("\\r");
            case c=='\t': self.put("\\t");
            case c<0x20 || c==0x7f: self.put("\\u00"); self.ch(hex[c>>4]); self.ch(hex[c&15]);
            default: self.ch(c);
        }
    }
    self.ch('"');
}
fn void DumpWriter.key(&self,StringProperty property)
{ if (property==StringProperty.LABEL) { self.put("name"); } else { self.lower(nm(property)); } }
fn void DumpWriter.sep(&self,bool* first,String separator)
{ if (!*first) self.put(separator); *first=false; }
macro uint enum_count($Type) @private { typeid type=$Type; return (uint)type.names.len; }
macro String nm(value) @private { typeid type=$Typeof(value); return type.names[(uint)value]; }
fn String node_text(Snapshot* snapshot,TextRef text) @private => (String)snapshot.data.text[text.offset:text.length];
fn bool has_states(Node* node) @private => node.selected.present || node.expanded.present || node.toggled.present ||
    node.orientation.present || node.live.present || node.direction.present || node.flags;
fn uint count_present(NumberValue[] values) @private { uint count; foreach (v : values) if (v.present) count++; return count; }
fn uint count_indices(IndexValue[] values) @private { uint count; foreach (v : values) if (v.present) count++; return count; }
fn uint count_relations(Snapshot* snapshot,NodeId id,RelationKind kind) @private
{
    uint count;
    foreach (relation : snapshot.data.relations[:snapshot.data.relation_count]) if (relation.source==id && relation.kind==kind) count++;
    return count;
}
fn void DumpWriter.bool_text(&self,bool value) { self.put(value ? "true" : "false"); }
fn void DumpWriter.rect(&self,Rect rect,String separator)
{
    self.num(rect.x); self.put(separator); self.num(rect.y); self.put(separator);
    self.num(rect.width); self.put(separator); self.num(rect.height);
}
fn void text_node(DumpWriter* w,Snapshot* snapshot,Node* node,uint depth,bool geometry) @private
{
    for (uint i=0;i<depth*2;i++) w.ch(' ');
    w.put(nm(node.role)); w.put(" #"); w.dec((ulong)node.id); w.ch('.'); w.dec(node.incarnation);
    if (node.synthetic) w.put(" synthetic");
    for (uint property_o=0;property_o<enum_count(StringProperty);property_o++)
    {
        StringProperty property=(StringProperty)property_o;
        TextRef text=node.strings[(uint)property]; if (!text.present) continue;
        w.ch(' '); w.key(property); w.ch('='); w.quoted(node_text(snapshot,text));
    }
    if (has_states(node))
    {
        bool first=true; w.put(" states=[");
        if (node.selected.present) { w.sep(&first," "); w.put("selected="); w.bool_text(node.selected.value); }
        if (node.expanded.present) { w.sep(&first," "); w.put("expanded="); w.bool_text(node.expanded.value); }
        if (node.toggled.present) { w.sep(&first," "); w.put("toggled="); w.lower(nm(node.toggled.value)); }
        if (node.orientation.present) { w.sep(&first," "); w.put("orientation="); w.lower(nm(node.orientation.value)); }
        if (node.live.present) { w.sep(&first," "); w.put("live="); w.lower(nm(node.live.value)); }
        if (node.direction.present) { w.sep(&first," "); w.put("direction="); w.lower(nm(node.direction.value)); }
        for (uint flag_o=0;flag_o<enum_count(Flag);flag_o++) { Flag flag=(Flag)flag_o; if (node.flags&(1U<<(uint)flag)) { w.sep(&first," "); w.lower(nm(flag)); } }
        w.ch(']');
    }
    if (node.actions)
    {
        bool first=true; w.put(" actions=[");
        for (uint action_o=0;action_o<enum_count(Action);action_o++) { Action action=(Action)action_o; if (node.actions&(1U<<(uint)action)) { w.sep(&first," "); w.lower(nm(action)); } }
        w.ch(']');
    }
    if (count_present(node.numbers[..]))
    {
        bool first=true; w.put(" numbers=[");
        for (uint property_o=0;property_o<enum_count(NumberProperty);property_o++)
        {
            NumberProperty property=(NumberProperty)property_o;
            NumberValue number=node.numbers[(uint)property]; if (!number.present) continue;
            w.sep(&first," "); w.lower(nm(property)); w.ch('='); w.num(number.value);
        }
        w.ch(']');
    }
    if (count_indices(node.indices[..]))
    {
        bool first=true; w.put(" indices=[");
        for (uint property_o=0;property_o<enum_count(IndexProperty);property_o++)
        {
            IndexProperty property=(IndexProperty)property_o;
            IndexValue index=node.indices[(uint)property]; if (!index.present) continue;
            w.sep(&first," "); w.lower(nm(property)); w.ch('='); w.dec(index.value);
        }
        w.ch(']');
    }
    if (node.characters.present)
    {
        bool first=true; w.put(" chars=[");
        foreach (length : snapshot.data.characters[node.characters.offset:node.characters.length]) { w.sep(&first,","); w.dec(length); }
        w.ch(']');
    }
    if (node.has_selection)
    {
        w.put(" selection=#"); w.dec((ulong)node.selection.anchor.node); w.ch(':'); w.dec(node.selection.anchor.character);
        w.put("..#"); w.dec((ulong)node.selection.focus.node); w.ch(':'); w.dec(node.selection.focus.character);
    }
    bool related=false;
    for (uint kind_o=0;kind_o<enum_count(RelationKind);kind_o++) { RelationKind kind=(RelationKind)kind_o; if (count_relations(snapshot,node.id,kind)) related=true; }
    if (related)
    {
        bool first=true; w.put(" relations=[");
        for (uint kind_o=0;kind_o<enum_count(RelationKind);kind_o++) { RelationKind kind=(RelationKind)kind_o;
            foreach (relation : snapshot.data.relations[:snapshot.data.relation_count])
                if (relation.source==node.id && relation.kind==kind) { w.sep(&first," "); w.lower(nm(kind)); w.put("=#"); w.dec((ulong)relation.target); }
        }
        w.ch(']');
    }
    if (geometry && node.geometry.present)
    {
        w.put(" bounds="); w.rect(node.geometry.logical,",");
        w.put(" device="); w.rect(node.geometry.device,",");
        w.put(" scale="); w.num(node.geometry.scale);
    }
    w.ch('\n');
}
fn void json_node(DumpWriter* w,Snapshot* snapshot,Node* node,uint depth,bool geometry) @private
{
    w.put("    {\"id\": "); w.dec((ulong)node.id); w.put(", \"incarnation\": "); w.dec(node.incarnation);
    w.put(", \"parent\": "); w.dec((ulong)node.parent); w.put(", \"depth\": "); w.dec(depth);
    w.put(", \"role\": \""); w.put(nm(node.role)); w.put("\", \"synthetic\": "); w.bool_text(node.synthetic);
    bool first=true; w.put(", \"strings\": {");
    for (uint property_o=0;property_o<enum_count(StringProperty);property_o++)
    {
        StringProperty property=(StringProperty)property_o;
        TextRef text=node.strings[(uint)property]; if (!text.present) continue;
        w.sep(&first,", "); w.ch('"'); w.key(property); w.put("\": "); w.quoted(node_text(snapshot,text));
    }
    first=true; w.put("}, \"state\": {");
    if (node.selected.present) { w.sep(&first,", "); w.put("\"selected\": "); w.bool_text(node.selected.value); }
    if (node.expanded.present) { w.sep(&first,", "); w.put("\"expanded\": "); w.bool_text(node.expanded.value); }
    if (node.toggled.present) { w.sep(&first,", "); w.put("\"toggled\": \""); w.lower(nm(node.toggled.value)); w.ch('"'); }
    if (node.orientation.present) { w.sep(&first,", "); w.put("\"orientation\": \""); w.lower(nm(node.orientation.value)); w.ch('"'); }
    if (node.live.present) { w.sep(&first,", "); w.put("\"live\": \""); w.lower(nm(node.live.value)); w.ch('"'); }
    if (node.direction.present) { w.sep(&first,", "); w.put("\"direction\": \""); w.lower(nm(node.direction.value)); w.ch('"'); }
    first=true; w.put("}, \"flags\": [");
    for (uint flag_o=0;flag_o<enum_count(Flag);flag_o++) { Flag flag=(Flag)flag_o; if (node.flags&(1U<<(uint)flag)) { w.sep(&first,", "); w.ch('"'); w.lower(nm(flag)); w.ch('"'); } }
    first=true; w.put("], \"actions\": [");
    for (uint action_o=0;action_o<enum_count(Action);action_o++) { Action action=(Action)action_o; if (node.actions&(1U<<(uint)action)) { w.sep(&first,", "); w.ch('"'); w.lower(nm(action)); w.ch('"'); } }
    first=true; w.put("], \"numbers\": {");
    for (uint property_o=0;property_o<enum_count(NumberProperty);property_o++)
    {
        NumberProperty property=(NumberProperty)property_o;
        NumberValue number=node.numbers[(uint)property]; if (!number.present) continue;
        w.sep(&first,", "); w.ch('"'); w.lower(nm(property)); w.put("\": "); w.num(number.value);
    }
    first=true; w.put("}, \"indices\": {");
    for (uint property_o=0;property_o<enum_count(IndexProperty);property_o++)
    {
        IndexProperty property=(IndexProperty)property_o;
        IndexValue index=node.indices[(uint)property]; if (!index.present) continue;
        w.sep(&first,", "); w.ch('"'); w.lower(nm(property)); w.put("\": "); w.dec(index.value);
    }
    first=true; w.put("}, \"relations\": {");
    for (uint kind_o=0;kind_o<enum_count(RelationKind);kind_o++)
    {
        RelationKind kind=(RelationKind)kind_o;
        if (!count_relations(snapshot,node.id,kind)) continue;
        bool inner=true; w.sep(&first,", "); w.ch('"'); w.lower(nm(kind)); w.put("\": [");
        foreach (relation : snapshot.data.relations[:snapshot.data.relation_count])
            if (relation.source==node.id && relation.kind==kind) { w.sep(&inner,", "); w.dec((ulong)relation.target); }
        w.ch(']');
    }
    w.ch('}');
    if (node.characters.present)
    {
        first=true; w.put(", \"chars\": [");
        foreach (length : snapshot.data.characters[node.characters.offset:node.characters.length]) { w.sep(&first,", "); w.dec(length); }
        w.ch(']');
    }
    if (node.has_selection)
    {
        w.put(", \"selection\": {\"anchor\": {\"node\": "); w.dec((ulong)node.selection.anchor.node); w.put(", \"character\": "); w.dec(node.selection.anchor.character);
        w.put("}, \"focus\": {\"node\": "); w.dec((ulong)node.selection.focus.node); w.put(", \"character\": "); w.dec(node.selection.focus.character); w.put("}}");
    }
    if (geometry && node.geometry.present)
    {
        w.put(", \"bounds\": ["); w.rect(node.geometry.logical,", ");
        w.put("], \"device\": ["); w.rect(node.geometry.device,", ");
        w.put("], \"scale\": "); w.num(node.geometry.scale);
    }
    w.ch('}');
}
fn void dump_focus(DumpWriter* w,Data* data,bool json) @private
{
    if (json)
    {
        w.put("  \"focus\": "); if (data.has_focus) { w.dec((ulong)data.reported_focus); } else { w.put("null"); }
        w.put(",\n  \"real_focus\": "); if (data.has_focus) { w.dec((ulong)data.real_focus); } else { w.put("null"); }
        w.put(",\n");
    }
    else
    {
        w.put(" focus="); if (data.has_focus) { w.ch('#'); w.dec((ulong)data.reported_focus); } else { w.put("none"); }
        w.put(" real_focus="); if (data.has_focus) { w.ch('#'); w.dec((ulong)data.real_focus); } else { w.put("none"); }
        w.ch('\n');
    }
}
fn usz? dump_run(Snapshot* snapshot,DumpMode mode,char[] output,bool geometry) @private
{
    if ((uint)mode>=enum_count(DumpMode)) return INVALID_REQUEST~;
    // Same gate as every other reader: structure, text/character/relation refs and focus are checked before any
    // index below is trusted. Bad refs would otherwise read outside the snapshot text pool.
    if (!snapshot || !snapshot.valid()!) return INVALID_SNAPSHOT~;
    Data* data=&snapshot.data; bool json=mode==DumpMode.JSON;
    DumpWriter writer={output,0}; DumpWriter* w=&writer;
    if (json)
    {
        w.put("{\n  \"format\": \""); w.put(DUMP_FORMAT); w.put("\",\n  \"revision\": "); w.dec(snapshot.revision);
        w.put(",\n  \"node_count\": "); w.dec(data.count); w.put(",\n"); dump_focus(w,data,true); w.put("  \"nodes\": [\n");
    }
    else
    {
        w.put(DUMP_FORMAT); w.put("\nrevision="); w.dec(snapshot.revision); w.put(" nodes="); w.dec(data.count);
        dump_focus(w,data,false);
    }
    // Iterative preorder: DEPTH_LIMIT bounds the stack (data_valid rejects deeper trees).
    uint[DEPTH_LIMIT+1] stack; uint[DEPTH_LIMIT+1] cursor; uint top=0; stack[0]=0; cursor[0]=1;
    if (json) { json_node(w,snapshot,&data.nodes[0],0,geometry); } else { text_node(w,snapshot,&data.nodes[0],0,geometry); }
    while (true)
    {
        NodeId parent=data.nodes[stack[top]].id; uint next=cursor[top];
        while (next<data.count && data.nodes[next].parent!=parent) next++;
        if (next>=data.count) { if (!top) break; top--; continue; }
        cursor[top]=next+1; top++; stack[top]=next; cursor[top]=next+1;
        if (json) { w.put(",\n"); json_node(w,snapshot,&data.nodes[next],top,geometry); } else { text_node(w,snapshot,&data.nodes[next],top,geometry); }
    }
    if (json) w.put("\n  ]\n}\n");
    return writer.len;
}
// Exact byte size dump() needs for these arguments; a counting pass with no output buffer.
fn usz? dump_size(Snapshot* snapshot,DumpMode mode,bool geometry=false) => dump_run(snapshot,mode,{},geometry);
// Writes the dump into output and returns the written prefix. CAPACITY when output is too small (size via
// dump_size); INVALID_SNAPSHOT for a null or structurally invalid snapshot; INVALID_REQUEST for an unknown mode;
// gpui::WRONG_THREAD off the owner thread.
fn String? dump(Snapshot* snapshot,DumpMode mode,char[] output,bool geometry=false)
{
    usz size=dump_run(snapshot,mode,output,geometry)!;
    if (size>output.len) return CAPACITY~;
    return (String)output[:size];
}
