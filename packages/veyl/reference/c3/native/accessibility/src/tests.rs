use crate::{bridge::{Shared,normalize},model::{self,Key},packet as p};
use accesskit::{Action,ActionData,ActionRequest,NodeId,TreeId,TextPosition,TextSelection};
use std::sync::{Arc,atomic::{AtomicU64,Ordering}};
static WAKES:AtomicU64=AtomicU64::new(0);
unsafe extern "C" fn wake(_:usize,_:u64,_:u64,_:u32)->i32 {WAKES.fetch_add(1,Ordering::Relaxed);1}
fn packet()->Box<p::Snapshot> {
    let mut packet=p::Snapshot::empty_box();packet.tree=100;packet.revision=1;packet.node_count=2;packet.focus=1;
    packet.nodes[0]=p::Node{role:133,..Default::default()};
    packet.nodes[1]=p::Node{id:1,role:18,actions:0x3fffff,..Default::default()};packet
}
fn shared()->Arc<Shared> {Arc::new(Shared::new(p::Target{hwnd:1,identity:2,generation:3,demand:0,message:4,thread:5,focused:0,reserved:0,wake:Some(wake)},model::project(&packet(),None).unwrap()))}
fn request(shared:&Shared,action:Action,data:Option<ActionData>)->ActionRequest {
    let projection=shared.projection().unwrap().unwrap();let id=projection.forward[&Key{tree:100,id:1,incarnation:1}];
    ActionRequest{action,target_tree:TreeId::ROOT,target_node:id,data}
}
#[test]fn copied_properties_and_source_identities() {
    // Independent pinned AccessKit facts: Window133,TextRun1,Terminal181;
    // Click0,SetValue20,ShowContextMenu21. All setters below use source getters.
    assert_eq!(accesskit::Role::Window as u8,133);assert_eq!(accesskit::Role::TextRun as u8,1);
    assert_eq!(accesskit::Role::Terminal as u8,181);assert_eq!(Action::SetValue as u8,20);assert_eq!(Action::ShowContextMenu as u8,21);
    let mut packet=packet();
    packet.text[..5].copy_from_slice("café".as_bytes());packet.text_count=5;
    let node=&mut packet.nodes[1];node.strings.fill(p::Range{offset:0,length:5,present:1});node.flags=0x3ffff;
    node.states=[1,1,2,1,2,3];node.number_mask=0x7ff;node.numbers=[1.25;11];node.index_mask=0x1ff;node.indices=[7;9];
    node.geometry=1;node.bounds=[-20.,30.,100.,40.];
    packet.relation_count=5;for kind in 0..5 {packet.relations[kind]=p::Relation{source:1,target:0,kind:kind as u32};}
    let projected=model::project(&packet,None).unwrap();let node=&projected.update.nodes[1].1;
    assert_eq!(node.label(),Some("café"));assert_eq!(node.braille_role_description(),Some("café"));assert_eq!(node.numeric_value(),Some(1.25));
    assert_eq!(node.row_count(),Some(7));assert_eq!(node.position_in_set(),Some(7));assert!(node.is_hidden());assert!(node.is_suggestion());
    assert_eq!(node.toggled(),Some(accesskit::Toggled::Mixed));assert_eq!(node.text_direction(),Some(accesskit::TextDirection::BottomToTop));
    assert_eq!(node.bounds().unwrap().x0,-20.);assert_eq!(node.controls(),&[projected.update.nodes[0].0]);
    packet.text.fill(0);assert_eq!(projected.update.nodes[1].1.label(),Some("café"));
}
#[test]fn identity_revision_and_reintroduced_nodes() {
    let mut packet=packet();let first=model::project(&packet,None).unwrap();let id=first.update.nodes[1].0;
    assert_eq!(model::project(&packet,Some(&first)).unwrap().update,first.update);
    packet.nodes[1].role=19;assert_eq!(model::project(&packet,Some(&first)).err(),Some(p::INVALID));
    packet.revision=2;let second=model::project(&packet,Some(&first)).unwrap();assert_eq!(second.update.nodes[1].0,id);
    packet.revision=3;packet.node_count=1;packet.focus=0;let removed=model::project(&packet,Some(&second)).unwrap();
    packet.revision=4;packet.node_count=2;packet.focus=1;packet.nodes[1].incarnation=2;let reintroduced=model::project(&packet,Some(&removed)).unwrap();
    assert_ne!(reintroduced.update.nodes[1].0,id);assert!(!reintroduced.reverse.contains_key(&id));
    packet.revision=2;assert_eq!(model::project(&packet,Some(&reintroduced)).err(),Some(p::STALE));
    packet.revision=5;packet.tree=101;assert_eq!(model::project(&packet,Some(&reintroduced)).err(),Some(p::STALE));
    assert_ne!(model::project(&packet,None).unwrap().update.nodes[0].0,first.update.nodes[0].0);
}
#[test]fn late_failures_leave_previous_projection_unchanged() {
    let mut packet=packet();let first=model::project(&packet,None).unwrap();packet.revision=2;
    packet.nodes[1].numbers[10]=f64::NAN;assert_eq!(model::project(&packet,Some(&first)).err(),Some(p::INVALID));
    assert_eq!(first.revision,1);packet.nodes[1].numbers[10]=0.;packet.relation_count=1;packet.relations[0].target=999;
    assert_eq!(model::project(&packet,Some(&first)).err(),Some(p::INVALID));
    packet.relation_count=0;packet.nodes[1].strings[0]=p::Range{offset:u32::MAX,length:5,present:1};
    assert_eq!(model::project(&packet,Some(&first)).err(),Some(p::INVALID));
}
#[test]fn utf8_characters_and_selection_native_id_normalization() {
    let mut packet=packet();packet.node_count=3;packet.nodes[1].role=17;packet.nodes[1].selection=1;
    packet.nodes[1].anchor=2;packet.nodes[1].focus=2;packet.nodes[1].focus_character=2;
    packet.nodes[2]=p::Node{id:2,parent:1,role:1,characters:1,character_count:2,..Default::default()};
    let value="é\r\n";packet.text[..value.len()].copy_from_slice(value.as_bytes());packet.text_count=value.len() as u32;
    packet.nodes[2].strings[2]=p::Range{offset:0,length:value.len() as u32,present:1};packet.characters[..2].copy_from_slice(&[2,2]);packet.character_count=2;
    let projection=model::project(&packet,None).unwrap();let source=projection.update.nodes[1].0;let run=projection.update.nodes[2].0;
    let output=normalize(ActionRequest{action:Action::SetTextSelection,target_tree:TreeId::ROOT,target_node:source,
        data:Some(ActionData::SetTextSelection(TextSelection{anchor:TextPosition{node:run,character_index:0},focus:TextPosition{node:run,character_index:2}}))},&projection).unwrap();
    assert_eq!((output.anchor,output.focus,output.focus_character),(2,2,2));
    packet.characters[..2].copy_from_slice(&[3,1]);assert_eq!(model::project(&packet,None).err(),Some(p::INVALID));
}
#[test]fn demand_actions_foreign_queue_and_retirement() {
    let shared=shared();assert_eq!(shared.status().flags,1);assert!(shared.activate().is_some());assert_eq!(shared.status().demand,1);
    // Activation is event-driven; status reads do not create demand events.
    for _ in 0..20 {assert_eq!(shared.status().demand,1)}
    let worker=Arc::clone(&shared);std::thread::spawn(move||{for _ in 0..130 {worker.enqueue(request(&worker,Action::Click,None));}}).join().unwrap();
    assert_eq!(shared.status().pending,128);assert_eq!(shared.status().dropped,2);
    let mut output=vec![p::Request::default();7];assert_eq!(shared.drain(&mut output).unwrap(),7);assert_eq!(shared.status().pending,121);
    assert_eq!(output[0].target,p::Stamp{tree:100,revision:1,id:1,incarnation:1});
    let serial=shared.close();assert_eq!(serial,2);assert_eq!(shared.close(),2);assert_eq!(shared.status().pending,0);
    shared.enqueue(ActionRequest{action:Action::Click,target_tree:TreeId::ROOT,target_node:NodeId(0),data:None});
    assert_eq!(shared.status().pending,0);assert!(shared.activate().is_none());assert_eq!(shared.drain(&mut output).err(),Some(p::CLOSED));
}
#[test]fn payload_admission_and_bounded_values() {
    let shared=shared();shared.activate();
    for (action,data) in [(Action::CustomAction,ActionData::CustomAction(-4)),(Action::SetValue,ActionData::NumericValue(3.5)),
        (Action::SetValue,ActionData::Value("😀".into())),(Action::ScrollDown,ActionData::ScrollUnit(accesskit::ScrollUnit::Page)),
        (Action::ScrollIntoView,ActionData::ScrollHint(accesskit::ScrollHint::BottomEdge)),
        (Action::ScrollToPoint,ActionData::ScrollToPoint(accesskit::Point::new(4.,5.))),
        (Action::SetScrollOffset,ActionData::SetScrollOffset(accesskit::Point::new(6.,7.)))] {
        shared.enqueue(request(&shared,action,Some(data)));
    }
    assert_eq!(shared.status().pending,7);
    for data in [ActionData::Value("x".repeat(p::REQUEST_TEXT+1).into()),ActionData::NumericValue(f64::NAN),ActionData::CustomAction(1)] {
        shared.enqueue(request(&shared,Action::SetValue,Some(data)));
    }
    shared.enqueue(request(&shared,Action::Click,Some(ActionData::Value("bad".into()))));
    assert_eq!(shared.status().unsupported,4);assert_eq!(shared.drain(&mut []).err(),Some(p::CAPACITY));
}
#[test]fn packet_offsets_and_limits() {
    assert_eq!(p::fact(0),2);assert_eq!(p::fact(23),256);assert_eq!(p::fact(24),65536);assert_eq!(p::fact(28),128);
    assert_eq!(p::fact(29),u32::MAX);assert_eq!(p::fact(4) as usize,std::mem::size_of::<p::Request>());
}
#[test]fn queued_stamps_survive_later_publication_and_demand_continues() {
    let shared=shared();shared.activate();shared.enqueue(request(&shared,Action::Click,None));
    let old=shared.projection().unwrap().unwrap();let mut packet=packet();packet.revision=2;
    shared.install_projection(model::project(&packet,Some(&old)).unwrap()).unwrap();shared.enqueue(request(&shared,Action::Click,None));
    let mut output=vec![p::Request::default();2];assert_eq!(shared.drain(&mut output).unwrap(),2);
    assert_eq!(output[0].target.revision,1);assert_eq!(output[1].target.revision,2);
    let next=Shared::new(p::Target{hwnd:1,identity:2,generation:4,demand:8,message:4,thread:5,focused:0,reserved:0,wake:Some(wake)},model::project(&packet,None).unwrap());
    assert_eq!(next.status().demand,8);next.activate();assert_eq!(next.status().demand,9);assert_eq!(next.close(),10);
}
#[test]fn failed_wakes_are_counted_and_retired_before_later_posts() {
    static POSTS:AtomicU64=AtomicU64::new(0);
    unsafe extern "C" fn failed(_:usize,_:u64,_:u64,_:u32)->i32 {POSTS.fetch_add(1,Ordering::Relaxed);-1}
    let shared=Shared::new(p::Target{hwnd:1,identity:2,generation:4,demand:0,message:4,thread:5,focused:0,reserved:0,wake:Some(failed)},model::project(&packet(),None).unwrap());
    shared.activate();shared.enqueue(request(&shared,Action::Click,None));assert_eq!(shared.status().failed_wakes,2);
    shared.close();shared.fault();assert!(shared.activate().is_none());assert_eq!(POSTS.load(Ordering::Relaxed),2);
}
#[test]fn lazy_placeholder_first_full_publication_and_duplicate_demand() {
    let shared=Shared::new(p::Target{hwnd:1,identity:2,generation:3,demand:0,message:4,thread:5,focused:0,reserved:0,wake:Some(wake)},None);
    let status=shared.status();assert_eq!((status.flags,status.tree,status.revision,status.pending),(1,0,0,0));
    assert!(shared.activate().is_none());assert_eq!((shared.status().flags,shared.status().demand),(3,1));
    assert!(shared.activate().is_none());assert_eq!(shared.status().demand,1);
    shared.enqueue(ActionRequest{action:Action::Click,target_tree:TreeId::ROOT,target_node:NodeId(0),data:None});
    assert_eq!(shared.status().pending,0);assert_eq!(shared.status().unsupported,1);assert_eq!(shared.drain(&mut []).unwrap(),0);
    let mut packet=packet();packet.nodes[1].numbers[0]=f64::NAN;
    assert_eq!(model::project(&packet,None).err(),Some(p::INVALID));assert!(shared.projection().unwrap().is_none());
    packet.nodes[1].numbers[0]=0.;let first=model::project(&packet,None).unwrap();shared.install_projection(first).unwrap();
    assert_eq!((shared.status().tree,shared.status().revision),(100,1));
    // The exact pinned Adapter replaces its placeholder Consumer Tree with
    // Tree::new(first_full_update); no incremental tree is accepted here.
    let current=shared.projection().unwrap().unwrap();let consumer=accesskit_consumer::Tree::new(current.update.clone(),false);
    assert_eq!(u128::from(consumer.state().root_id())>>64,current.update.nodes[0].0.0 as u128);
    assert!(shared.activate().is_some());assert_eq!(shared.status().demand,1);
    packet.tree=101;assert_eq!(model::project(&packet,Some(&current)).err(),Some(p::STALE));
    shared.enqueue(request(&shared,Action::Click,None));assert_eq!(shared.status().pending,1);shared.close();
    assert_eq!(shared.status().pending,0);assert_eq!(shared.status().demand,2);assert!(shared.projection().is_err());
}
#[test]fn empty_close_reinstall_and_old_abi_fail_closed() {
    let target=p::Target{hwnd:1,identity:2,generation:10,demand:7,message:4,thread:5,focused:0,reserved:0,wake:Some(wake)};
    let old=Shared::new(target,None);assert_eq!(old.close(),8);assert!(old.activate().is_none());
    let replacement=Shared::new(p::Target{generation:11,demand:8,..target},None);replacement.activate();assert_eq!(replacement.status().demand,9);
    let mut packet=packet();packet.abi=1;assert_eq!(model::project(&packet,None).err(),Some(p::INVALID));
    assert_eq!(crate::ffi::ptah_accessibility_fact(0),2);
}
// Consumer sweep 2026-11-13 (docs/reviews/accesskit-consumer-sweep-2026-11-13.md):
// text shapes accesskit_consumer 0.38 cannot navigate are rejected before any UIA client sees them.
type Spec<'a>=(u64,u64,accesskit::Role,Option<&'a str>);
fn text_packet(spec:&[Spec])->Box<p::Snapshot> {
    let mut packet=p::Snapshot::empty_box();packet.tree=100;packet.revision=1;packet.node_count=spec.len() as u32+1;
    packet.nodes[0]=p::Node{role:133,..Default::default()};let (mut text,mut characters)=(0usize,0usize);
    for (i,&(id,parent,role,value)) in spec.iter().enumerate() {
        let mut node=p::Node{id,parent,role:role as u32,..Default::default()};
        if let Some(value)=value {
            packet.text[text..text+value.len()].copy_from_slice(value.as_bytes());node.strings[2]=p::Range{offset:text as u32,length:value.len() as u32,present:1};
            node.characters=1;node.character_offset=characters as u32;node.character_count=value.len() as u32;
            packet.characters[characters..characters+value.len()].fill(1);text+=value.len();characters+=value.len();
        }
        packet.nodes[i+1]=node;
    }
    packet.text_count=text as u32;packet.character_count=characters as u32;packet
}
fn within<T:Send+'static>(name:&str,f:impl FnOnce()->T+Send+'static)->T {
    let (sender,receiver)=std::sync::mpsc::channel();std::thread::spawn(move||{let _=sender.send(f());});
    match receiver.recv_timeout(std::time::Duration::from_secs(10)) {Ok(value)=>value,
        Err(std::sync::mpsc::RecvTimeoutError::Timeout)=>panic!("{name} hung for 10 s"),Err(_)=>panic!("{name} panicked")}
}
// Runs paragraph/character navigation over every text root; hangs (B1) or panics (A) on a bad shape.
fn navigate(update:accesskit::TreeUpdate)->usize {
    within("text navigation",move||{
        let tree=accesskit_consumer::Tree::new(update,false);let mut stack=vec![tree.state().root()];let mut roots=0;
        while let Some(node)=stack.pop() {
            stack.extend(node.children());if !node.supports_text_ranges(){continue}roots+=1;
            let _=node.document_range().text();let mut pos=node.document_end();
            for _ in 0..64 {let _=pos.backward_to_paragraph_start();if pos.is_document_start(){break}pos=pos.backward_to_character_start();}
        }roots
    })
}
fn rejected_or_navigable(packet:&p::Snapshot) {
    let result=model::project(packet,None);
    if let Ok(projection)=&result {navigate(projection.update.clone());}
    assert_eq!(result.err(),Some(p::INVALID));
}
#[test]fn text_run_requires_characters() {
    use accesskit::Role::{Document,TextRun};
    let mut packet=text_packet(&[(1,0,Document,None),(2,1,TextRun,Some("ab")),(3,1,TextRun,Some("x")),(4,1,TextRun,Some("cd"))]);
    assert!(model::project(&packet,None).is_ok());
    // Sweep A: a middle run without value or characters; GetText unwrap()s its value.
    let node=&mut packet.nodes[3];(node.characters,node.character_offset,node.character_count)=(0,0,0);node.strings[2]=p::Range::default();
    rejected_or_navigable(&packet);
}
#[test]fn empty_text_run_only_last_in_each_text_root() {
    use accesskit::Role::{Document,GenericContainer,Label,TextInput,TextRun};
    // Sole and trailing empty runs navigate (sweep E1/E4).
    for spec in [&[(1,0,Document,None),(2,1,TextRun,Some(""))][..],&[(1,0,Document,None),(2,1,TextRun,Some("ab\n")),(3,1,TextRun,Some(""))][..],
        &[(1,0,GenericContainer,None),(2,1,TextInput,None),(3,2,TextRun,Some("")),(4,1,TextInput,None),(5,4,TextRun,Some("cd"))][..]] {
        let projection=model::project(&text_packet(spec),None).unwrap();assert!(navigate(projection.update)>0);
    }
    // B1: an empty run before another run of the same text root hangs paragraph navigation.
    rejected_or_navigable(&text_packet(&[(1,0,Document,None),(2,1,TextRun,Some("ab")),(3,1,TextRun,Some("")),(4,1,TextRun,Some("cd"))]));
    rejected_or_navigable(&text_packet(&[(1,0,Document,None),(2,1,TextRun,Some("")),(3,1,TextRun,Some("cd"))]));
    // Preorder, not packet order: the trailing packet entry is the first run of the Label.
    rejected_or_navigable(&text_packet(&[(1,0,Label,None),(2,1,GenericContainer,None),(3,1,TextRun,Some("cd")),(4,2,TextRun,Some(""))]));
    // Every text-root ancestor: inputs are fine alone, not inside one Document.
    rejected_or_navigable(&text_packet(&[(1,0,Document,None),(2,1,TextInput,None),(3,2,TextRun,Some("")),(4,1,TextInput,None),(5,4,TextRun,Some("cd"))]));
}
// C3 projection (semantics_editor_projection.c3 plan_editor_runs) omits an empty editor
// run that another run follows in a shared text root; the shapes it then emits navigate.
#[test]fn c3_editor_shapes_without_omitted_runs_navigate() {
    use accesskit::Role::{Document,TextInput,TextRun};
    // Document with two editors, first empty (run omitted): Document + second editor have runs.
    // Nested editors, inner empty (run omitted): only the outer editor has a run.
    for (roots,spec) in [(2,&[(1,0,Document,None),(2,1,TextInput,None),(3,1,TextInput,None),(4,3,TextRun,Some("cd"))][..]),
        (1,&[(1,0,TextInput,None),(2,1,TextInput,None),(3,1,TextRun,Some("cd"))][..])] {
        let projection=model::project(&text_packet(spec),None).unwrap();assert_eq!(navigate(projection.update),roots);
    }
    // The unomitted forms remain rejected for producers other than the C3 projection.
    rejected_or_navigable(&text_packet(&[(1,0,TextInput,None),(2,1,TextInput,None),(3,2,TextRun,Some("")),(4,1,TextRun,Some("cd"))]));
}
#[test]fn text_run_is_a_leaf() {
    use accesskit::Role::{Document,TextRun};
    let packet=text_packet(&[(1,0,Document,None),(2,1,TextRun,Some("ab")),(3,2,TextRun,Some("cd"))]);
    assert_eq!(model::project(&packet,None).err(),Some(p::INVALID));
}
