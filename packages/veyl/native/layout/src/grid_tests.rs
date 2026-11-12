use super::*;
fn track(min:u32,a:f32,max:u32,b:f32)->Track{Track{min:Value{kind:min,value:a},max:Value{kind:max,value:b}}}
fn tracks(values:&[Track])->Tracks{let mut value:Tracks=unsafe{std::mem::zeroed()};value.entries[..values.len()].copy_from_slice(values);value.count=values.len() as u32;value}
fn base()->RichStyle{
    let mut s:RichStyle=unsafe{std::mem::zeroed()};
    let z=Value{kind:1,value:0.0};let edges=Edges{left:z,top:z,right:z,bottom:z};
    s.padding=edges;s.border=edges;s.gap_x=z;s.gap_y=z;s
}
#[test]
fn typed_grid_matches_independent_authored_taffy_geometry(){
    let mut packet=base();packet.display=1;packet.grid_enabled=1;
    packet.width=Value{kind:1,value:350.0};packet.height=Value{kind:1,value:100.0};
    packet.padding=Edges{left:Value{kind:1,value:10.0},top:Value{kind:1,value:10.0},right:Value{kind:1,value:10.0},bottom:Value{kind:1,value:10.0}};
    packet.gap_x=Value{kind:1,value:10.0};
    packet.grid_columns=tracks(&[track(3,40.0,3,40.0),track(3,80.0,6,1.0),track(3,0.0,6,2.0)]);
    packet.grid_rows=tracks(&[track(3,0.0,6,1.0)]);
    let authored=Style{display:Display::Grid,size:Size{width:length(350.0),height:length(100.0)},
        padding:Rect{left:length(10.0),top:length(10.0),right:length(10.0),bottom:length(10.0)},gap:Size{width:length(10.0),height:length(0.0)},
        grid_template_columns:vec![length(40.0),minmax(length(80.0),fr(1.0)),fr(2.0)],grid_template_rows:vec![fr(1.0)],..Default::default()};
    let converted=style(&packet).unwrap();let leaf=Style::default();let parents=[u32::MAX,0,0,0];let intrinsic=[Size::ZERO;4];
    let a=solve_tree(&parents,&[converted,leaf.clone(),leaf.clone(),leaf.clone()],&intrinsic,Size{width:AvailableSpace::MaxContent,height:AvailableSpace::MaxContent},None,std::ptr::null_mut()).unwrap();
    let b=solve_tree(&parents,&[authored,leaf.clone(),leaf.clone(),leaf],&intrinsic,Size{width:AvailableSpace::MaxContent,height:AvailableSpace::MaxContent},None,std::ptr::null_mut()).unwrap();
    for (x,y) in a.iter().zip(&b){assert_eq!((x.x,x.y,x.width,x.height),(y.x,y.y,y.width,y.height));}
    assert_eq!((a[1].x,a[1].width,a[2].width,a[3].width),(10.0,40.0,90.0,180.0));
}
#[test]
fn track_breadths_and_flow_admit_only_resolved_checked_values(){
    for kind in [0,1,2,3,4]{assert!(grid_min(Value{kind,value:if kind>=3{0.5}else{0.0}}).is_ok());}
    for kind in [0,1,2,3,4,6,7,8]{assert!(grid_max(Value{kind,value:if kind>=3{0.5}else{0.0}}).is_ok());}
    for kind in [5,6,7,8,9,99]{assert!(grid_min(Value{kind,value:1.0}).is_err());}
    for kind in [5,9,99]{assert!(grid_max(Value{kind,value:1.0}).is_err());}
    assert!(grid_max(Value{kind:6,value:f32::NAN}).is_err());
    let mut s=base();s.grid_columns.count=17;assert!(style(&s).is_err());s.grid_columns.count=0;
    for flow in 0..4{s.grid_flow=flow;assert!(style(&s).is_ok());}s.grid_flow=4;assert!(style(&s).is_err());
    s.grid_flow=0;s.justify_items=8;assert!(style(&s).is_err());
    s.justify_items=0;s.grid_enabled=1;s.columns=65;assert!(style(&s).is_err());
}
#[test]
fn private_v2_version_is_admitted_before_packet_pointers(){
    assert_eq!(gpui_c3_layout_abi(0),2);assert_eq!(gpui_c3_layout_abi(11),16);assert_eq!(gpui_c3_layout_abi(12),260);
    unsafe{assert_eq!(gpui_c3_layout_compute_v2(1,1usize as *const RichNode,u32::MAX,1usize as *const Space,None,1usize as *mut c_void,1usize as *mut Bounds,u32::MAX),1);}
}
