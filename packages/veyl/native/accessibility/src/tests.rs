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
    assert_eq!(crate::ffi::gc_a11y_fact(0),2);
}
