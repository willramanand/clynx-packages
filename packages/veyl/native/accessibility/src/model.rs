//! Copied projection onto the exact pinned AccessKit0.24.1/Consumer0.38.0 model.
//! AccessKit Authors (MIT OR Apache-2.0); C3 packet/identity adaptation is original.
use crate::packet as p;
use accesskit::{Action,Node,NodeId,Role,Tree,TreeId,TreeUpdate};
use std::collections::HashMap;
use std::sync::atomic::{AtomicU64,Ordering};
pub type Result<T>=std::result::Result<T,i32>;
static NEXT_NATIVE_ID:AtomicU64=AtomicU64::new(1);
#[derive(Clone,Copy,Debug,PartialEq,Eq,Hash)]
pub struct Key {pub tree:u64,pub id:u64,pub incarnation:u64}
#[derive(Clone)]
pub struct Projection {
    pub tree:u64,pub revision:u64,pub update:TreeUpdate,
    pub forward:HashMap<Key,NodeId>,pub reverse:HashMap<NodeId,p::Stamp>,pub actions:HashMap<u64,u32>,
}
fn require(value:bool)->Result<()> {if value {Ok(())}else{Err(p::INVALID)}}
fn allocate(count:u64)->Result<u64> {
    NEXT_NATIVE_ID.try_update(Ordering::Relaxed,Ordering::Relaxed,|old|old.checked_add(count).filter(|next|*next<u64::MAX)).map_err(|_|p::EXHAUSTED)
}
pub fn text<'a>(packet:&'a p::Snapshot,range:p::Range)->Result<Option<&'a str>> {
    require(range.present<=1)?;
    if range.present==0 {require(range.offset==0&&range.length==0)?;return Ok(None)}
    require(range.length<=4096)?;
    let end=(range.offset as usize).checked_add(range.length as usize).ok_or(p::INVALID)?;
    require(end<=packet.text_count as usize)?;
    std::str::from_utf8(&packet.text[range.offset as usize..end]).map(Some).map_err(|_|p::INVALID)
}
fn finite_rect(bounds:[f64;4])->bool {bounds.iter().all(|v|v.is_finite())&&bounds[2]>=0.&&bounds[3]>=0.&&(bounds[0]+bounds[2]).is_finite()&&(bounds[1]+bounds[3]).is_finite()}
fn index_by_id(packet:&p::Snapshot,id:u64)->Option<usize> {packet.nodes[..packet.node_count as usize].iter().position(|n|n.id==id)}
fn descendant(packet:&p::Snapshot,mut id:u64,parent:u64)->bool {
    for _ in 0..p::NODES {if id==parent{return true} if id==0{return false} let Some(i)=index_by_id(packet,id) else{return false};id=packet.nodes[i].parent;}false
}
fn selection(packet:&p::Snapshot,target:u64,anchor:u64,anchor_character:u32,focus:u64,focus_character:u32)->Result<()> {
    for (id,character) in [(anchor,anchor_character),(focus,focus_character)] {
        let index=index_by_id(packet,id).ok_or(p::INVALID)?;let node=&packet.nodes[index];
        require(node.role==1&&node.characters==1&&character<=node.character_count&&descendant(packet,id,target))?;
    }Ok(())
}
pub fn validate(packet:&p::Snapshot)->Result<()> {
    require(packet.abi==p::ABI&&packet.reserved==0&&packet.tree!=0&&packet.revision!=0&&packet.node_count>0&&packet.node_count as usize<=p::NODES&&
        packet.text_count as usize<=p::TEXT&&packet.character_count as usize<=p::CHARACTERS&&packet.relation_count as usize<=p::RELATIONS)?;
    let nodes=&packet.nodes[..packet.node_count as usize];
    require(nodes[0].id==0&&nodes[0].parent==0&&nodes[0].role==133)?;
    for (i,node) in nodes.iter().enumerate() {
        require(node.incarnation!=0&&Role::n(u8::try_from(node.role).map_err(|_|p::INVALID)?).is_some()&&node.actions&!0x3fffff==0&&node.flags&!0x3ffff==0&&
            node.number_mask&!0x7ff==0&&node.index_mask&!0x1ff==0&&node.geometry<=1&&node.characters<=1&&node.selection<=1)?;
        require(!nodes[..i].iter().any(|old|old.id==node.id))?;
        // TextRun is a leaf (consumer text traversal stops at an included run).
        if i>0 {let parent=index_by_id(packet,node.parent).ok_or(p::INVALID)?;require(parent<i&&nodes[parent].role!=1)?;}
        for (value,max) in node.states.into_iter().zip([1,1,2,1,2,3]) {require(value==p::ABSENT||value<=max)?;}
        for (j,value) in node.numbers.iter().enumerate() {require(value.is_finite()&&(node.number_mask&(1<<j)!=0||*value==0.))?;}
        for (j,value) in node.indices.iter().enumerate() {require(node.index_mask&(1<<j)!=0||*value==0)?;usize::try_from(*value).map_err(|_|p::INVALID)?;}
        for range in node.strings {text(packet,range)?;}
        require(if node.geometry==1 {finite_rect(node.bounds)}else{node.bounds==[0.;4]})?;
        // Consumer unwrap()s a TextRun value (sweep A); characters imply a value.
        require(node.role!=1||node.characters==1)?;
        if node.characters==1 {
            require(node.role==1)?;let value=text(packet,node.strings[2])?.ok_or(p::INVALID)?;
            let end=(node.character_offset as usize).checked_add(node.character_count as usize).ok_or(p::INVALID)?;
            require(end<=packet.character_count as usize)?;let mut offset=0;
            for length in &packet.characters[node.character_offset as usize..end] {
                require(*length>0)?;offset+=*length as usize;require(offset<=value.len()&&value.is_char_boundary(offset))?;
                require(!(offset>0&&offset<value.len()&&value.as_bytes()[offset-1]==b'\r'&&value.as_bytes()[offset]==b'\n'))?;
            }require(offset==value.len())?;
        }else{require(node.character_offset==0&&node.character_count==0)?;}
        if node.selection==1 {selection(packet,node.id,node.anchor,node.anchor_character,node.focus,node.focus_character)?;}
        else{require(node.anchor==0&&node.anchor_character==0&&node.focus==0&&node.focus_character==0)?;}
    }
    require(index_by_id(packet,packet.focus).is_some())?;
    empty_runs_last(packet)?;
    for relation in &packet.relations[..packet.relation_count as usize] {require(relation.kind<5&&index_by_id(packet,relation.source).is_some()&&index_by_id(packet,relation.target).is_some())?;}
    Ok(())
}
// Consumer 0.38 text-range roots: Node::supports_text_ranges (text.rs:1402),
// which accepts Label/Document/Terminal plus Node::is_text_input (node.rs:545).
// Mirrored by C3 projection text_root (semantics_editor_projection.c3).
fn text_root(role:u32)->bool {
    use Role::*;
    matches!(Role::n(role as u8),Some(Label|Document|Terminal|TextInput|MultilineTextInput|SearchInput|DateInput|DateTimeInput|WeekInput|MonthInput|
        TimeInput|EmailInput|NumberInput|PasswordInput|PhoneNumberInput|UrlInput|EditableComboBox|SpinButton))
}
// Sweep B: consumer navigation hangs or stores invalid indices around an empty
// TextRun followed by another run of the same text root. Allow an empty run only
// as the last run, in preorder, within every text-root ancestor. O(n*depth).
fn empty_runs_last(packet:&p::Snapshot)->Result<()> {
    let nodes=&packet.nodes[..packet.node_count as usize];let count=nodes.len();
    // validate: every parent is present and earlier, so index 0 roots one tree.
    let parent:Vec<usize>=nodes.iter().map(|node|if node.id==0{0}else{index_by_id(packet,node.parent).unwrap_or(0)}).collect();
    let mut children=vec![Vec::new();count];for i in 1..count {children[parent[i]].push(i);}
    let (mut order,mut stack)=(Vec::with_capacity(count),vec![0usize]);
    while let Some(i)=stack.pop() {order.push(i);stack.extend(children[i].iter().rev());}
    let mut pre=vec![0usize;count];for (k,&i) in order.iter().enumerate() {pre[i]=k;}
    let mut size=vec![1usize;count];for i in (1..count).rev() {size[parent[i]]+=size[i];}
    // next_run[k]: first preorder slot after k holding a TextRun (count if none).
    let mut next_run=vec![count;count+1];for k in (0..count).rev() {next_run[k]=if k+1<count&&nodes[order[k+1]].role==1 {k+1}else{next_run[k+1]};}
    for (i,node) in nodes.iter().enumerate() {
        if node.role!=1||node.character_count!=0 {continue}
        let mut ancestor=i;
        while ancestor!=0 {ancestor=parent[ancestor];if text_root(nodes[ancestor].role) {require(next_run[pre[i]]>=pre[ancestor]+size[ancestor])?;}}
    }Ok(())
}
fn source_key(packet:&p::Snapshot,node:&p::Node)->Key {Key{tree:packet.tree,id:node.id,incarnation:node.incarnation}}
fn set_strings(node:&mut Node,packet:&p::Snapshot,source:&p::Node)->Result<()> {
    for (i,range) in source.strings.iter().enumerate() {if let Some(value)=text(packet,*range)? {let value=value.to_owned();match i {
        0=>node.set_label(value),1=>node.set_description(value),2=>node.set_value(value),3=>node.set_access_key(value),4=>node.set_author_id(value),
        5=>node.set_class_name(value),6=>node.set_font_family(value),7=>node.set_html_tag(value),8=>node.set_inner_html(value),9=>node.set_keyboard_shortcut(value),
        10=>node.set_language(value),11=>node.set_placeholder(value),12=>node.set_role_description(value),13=>node.set_state_description(value),14=>node.set_tooltip(value),
        15=>node.set_url(value),16=>node.set_row_index_text(value),17=>node.set_column_index_text(value),18=>node.set_braille_label(value),19=>node.set_braille_role_description(value),_=>unreachable!(),
    }}}Ok(())
}
fn set_flags(node:&mut Node,flags:u32) {
    for bit in 0..18 {if flags&(1<<bit)==0{continue}match bit {
        0=>node.set_hidden(),1=>node.set_multiselectable(),2=>node.set_required(),3=>node.set_visited(),4=>node.set_busy(),5=>node.set_live_atomic(),6=>node.set_modal(),
        7=>node.set_touch_transparent(),8=>node.set_read_only(),9=>node.set_disabled(),10=>node.set_italic(),11=>node.set_clips_children(),12=>node.set_is_line_breaking_object(),
        13=>node.set_is_page_breaking_object(),14=>node.set_is_spelling_error(),15=>node.set_is_grammar_error(),16=>node.set_is_search_match(),17=>node.set_is_suggestion(),_=>unreachable!(),
    }}
}
fn set_numbers(node:&mut Node,source:&p::Node) {
    for (i,&value) in source.numbers.iter().enumerate(){if source.number_mask&(1<<i)==0{continue}match i {
        0=>node.set_scroll_x(value),1=>node.set_scroll_x_min(value),2=>node.set_scroll_x_max(value),3=>node.set_scroll_y(value),4=>node.set_scroll_y_min(value),5=>node.set_scroll_y_max(value),
        6=>node.set_numeric_value(value),7=>node.set_min_numeric_value(value),8=>node.set_max_numeric_value(value),9=>node.set_numeric_value_step(value),10=>node.set_numeric_value_jump(value),_=>unreachable!(),
    }}
    for (i,&value) in source.indices.iter().enumerate(){if source.index_mask&(1<<i)==0{continue}let value=value as usize;match i {
        0=>node.set_row_count(value),1=>node.set_column_count(value),2=>node.set_row_index(value),3=>node.set_column_index(value),4=>node.set_row_span(value),5=>node.set_column_span(value),
        6=>node.set_level(value),7=>node.set_size_of_set(value),8=>node.set_position_in_set(value),_=>unreachable!(),
    }}
}
pub fn project(packet:&p::Snapshot,previous:Option<&Projection>)->Result<Projection> {
    validate(packet)?;
    if let Some(old)=previous {if old.tree!=packet.tree||packet.revision<old.revision||!old.forward.contains_key(&source_key(packet,&packet.nodes[0])){return Err(p::STALE)}}
    let sources=&packet.nodes[..packet.node_count as usize];let mut forward=HashMap::new();let mut reverse=HashMap::new();let mut actions=HashMap::new();
    let fresh=sources.iter().filter(|node|previous.is_none_or(|old|!old.forward.contains_key(&source_key(packet,node)))).count() as u64;
    let mut next=allocate(fresh)?;
    for source in sources {
        let key=source_key(packet,source);
        let id=previous.and_then(|old|old.forward.get(&key).copied()).unwrap_or_else(||{let id=NodeId(next);next+=1;id});
        forward.insert(key,id);reverse.insert(id,p::Stamp{tree:packet.tree,revision:packet.revision,id:source.id,incarnation:source.incarnation});actions.insert(source.id,source.actions);
    }
    let id_for=|id:u64|{let index=index_by_id(packet,id).unwrap();forward[&source_key(packet,&sources[index])]};
    let mut nodes=Vec::with_capacity(sources.len());
    for source in sources {
        let mut node=Node::new(Role::n(source.role as u8).ok_or(p::INVALID)?);set_strings(&mut node,packet,source)?;set_flags(&mut node,source.flags);set_numbers(&mut node,source);
        for action in 0..22 {if source.actions&(1<<action)!=0{node.add_action(Action::n(action).ok_or(p::INVALID)?);}}
        for (i,value) in source.states.into_iter().enumerate() {if value==p::ABSENT{continue}match i {
            0=>node.set_selected(value!=0),1=>node.set_expanded(value!=0),2=>node.set_toggled(accesskit::Toggled::n(value as u8).ok_or(p::INVALID)?),
            3=>node.set_orientation(accesskit::Orientation::n(value as u8).ok_or(p::INVALID)?),4=>node.set_live(accesskit::Live::n(value as u8).ok_or(p::INVALID)?),
            5=>node.set_text_direction(accesskit::TextDirection::n(value as u8).ok_or(p::INVALID)?),_=>unreachable!(),
        }}
        if source.geometry==1 {let b=source.bounds;node.set_bounds(accesskit::Rect{x0:b[0],y0:b[1],x1:b[0]+b[2],y1:b[1]+b[3]});}
        if source.characters==1 {let start=source.character_offset as usize;node.set_character_lengths(packet.characters[start..start+source.character_count as usize].to_vec());}
        if source.selection==1 {node.set_text_selection(accesskit::TextSelection{anchor:accesskit::TextPosition{node:id_for(source.anchor),character_index:source.anchor_character as usize},focus:accesskit::TextPosition{node:id_for(source.focus),character_index:source.focus_character as usize}});}
        node.set_children(sources.iter().filter(|child|child.id!=0&&child.parent==source.id).map(|child|id_for(child.id)).collect::<Vec<_>>());
        for kind in 0..5 {let ids=packet.relations[..packet.relation_count as usize].iter().filter(|r|r.source==source.id&&r.kind==kind).map(|r|id_for(r.target)).collect::<Vec<_>>();
            if ids.is_empty(){continue}match kind {0=>node.set_controls(ids),1=>node.set_details(ids),2=>node.set_described_by(ids),3=>node.set_flow_to(ids),4=>node.set_labelled_by(ids),_=>unreachable!()}}
        nodes.push((id_for(source.id),node));
    }
    let update=TreeUpdate{nodes,tree:Some(Tree::new(id_for(0))),tree_id:TreeId::ROOT,focus:id_for(packet.focus)};
    // Consumer validates the actual pinned model independently before an active
    // native adapter sees it. No HWND/UIA calls occur in this preflight.
    let checked=std::panic::catch_unwind(std::panic::AssertUnwindSafe(||accesskit_consumer::Tree::new(update.clone(),false)));
    if checked.is_err(){return Err(p::INVALID)}
    if let Some(old)=previous {if packet.revision==old.revision&&update!=old.update{return Err(p::INVALID)}}
    Ok(Projection{tree:packet.tree,revision:packet.revision,update,forward,reverse,actions})
}
