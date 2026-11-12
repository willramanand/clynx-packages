use super::*;
fn options()->Options {
    Options{abi:ABI,style:0,fill_rule:0,start_cap:0,end_cap:0,join:0,width:1.0,tolerance:0.01,miter_limit:4.0,transform:[1.0,0.0,0.0,1.0,0.0,0.0],dash_count:0,dashes:[0.0;64]}
}
#[test] fn packets_and_version_first() {
    use std::mem::{size_of,offset_of};
    assert_eq!(size_of::<Command>(),28);assert_eq!(size_of::<Options>(),320);
    assert_eq!(offset_of!(Options,dash_count),60);assert_eq!(offset_of!(Options,dashes),64);
    assert_eq!(size_of::<Triangle>(),24);assert_eq!(size_of::<Info>(),24);
    let old=1u32;let sentinel=0x1234usize as *mut Mesh;let mut output=sentinel;
    assert_eq!(unsafe{gpui_path_build(ptr::null(),0,(&old as *const u32).cast(),&mut output)},1);
    assert_eq!(output,sentinel);
    let mut o=options();o.dash_count=1;
    assert_eq!(unsafe{gpui_path_build(ptr::null(),0,&o,&mut output)},1);assert_eq!(output,sentinel);
    o.dash_count=2;o.dashes[0]=1.0;o.dashes[1]=f32::NAN;
    assert_eq!(unsafe{gpui_path_build(ptr::null(),0,&o,&mut output)},1);assert_eq!(output,sentinel);
}
fn reference(path:&Path)->Vec<Triangle> {
    let mut buffers:VertexBuffers<lyon_path::math::Point,u16>=VertexBuffers::new();
    FillTessellator::new().tessellate_path(path,&FillOptions::default().with_tolerance(0.01),&mut BuffersBuilder::new(&mut buffers,|v:FillVertex|v.position())).unwrap();
    buffers.indices.chunks_exact(3).filter_map(|i| {
        let p:[Point;3]=std::array::from_fn(|j|{let p=buffers.vertices[i[j] as usize];Point{x:p.x,y:p.y}});
        let signed=area(p[0],p[1],p[2]);if signed==0.0{return None;}
        Some(if signed>0.0{Triangle{a:p[0],b:p[1],c:p[2]}}else{Triangle{a:p[0],b:p[2],c:p[1]}})
    }).collect()
}
#[test] fn arcs_match_authored_pinned_lyon_calls() {
    for flags in 0..4 {
        for rotation in [0.0,37.5,90.0] {
            for sign in [-1.0,1.0] {
                let from=Point{x:10.0,y:5.0};let to=Point{x:77.0,y:38.0};let radii=Point{x:50.0*sign,y:23.0*sign};
                let commands=[Command{kind:0,a:from,b:Point::default(),c:Point::default()},Command{kind:5,a:to,b:radii,c:Point{x:rotation,y:flags as f32}},Command{kind:4,a:Point::default(),b:Point::default(),c:Point::default()}];
                let actual=build(&commands,&options()).unwrap();
                let mut authored=Path::builder().with_svg();authored.move_to(point(from.x,from.y));
                authored.arc_to(vector(radii.x,radii.y),Angle::degrees(rotation),ArcFlags{large_arc:flags&1!=0,sweep:flags&2!=0},point(to.x,to.y));authored.close();
                assert_eq!(actual.triangles,reference(&authored.build()),"flags={flags},rotation={rotation},sign={sign}");
            }
        }
    }
}
#[test] fn bounded_dash_expansion_and_no_progress() {
    let mut path=Path::builder();path.begin(point(0.0,0.0));path.line_to(point(30.0,0.0));path.end(false);let path=path.build();
    assert!(dashes::path(&path,&[0.0001,0.0001]).is_err());
    assert_eq!(dashes::path(&path,&[0.0,4.0]).unwrap().iter().count(),0);
    assert!(!dashes::valid(2,&[0.0;64]));
}
#[test] fn dashed_arc_regression() {
    let commands=[Command{kind:0,a:Point{x:20.0,y:0.0},b:Point::default(),c:Point::default()},Command{kind:5,a:Point{x:-20.0,y:0.0},b:Point{x:20.0,y:20.0},c:Point{x:0.0,y:2.0}}];
    let mut o=options();o.style=1;o.width=2.0;o.dash_count=2;o.dashes[0]=5.0;o.dashes[1]=3.0;
    let mut source=Path::builder().with_svg();source.move_to(point(20.0,0.0));source.arc_to(vector(20.0,20.0),Angle::degrees(0.0),ArcFlags{large_arc:false,sweep:true},point(-20.0,0.0));
    let source=source.build();
    // Independent unmodified pinned APIs reproduce the upstream defect.
    let measurement=lyon_algorithms::measure::PathMeasurements::from_path(&source,0.01);
    let mut sampler=measurement.create_sampler(&source,lyon_algorithms::measure::SampleType::Normalized);
    let length=sampler.length();let mut raw=Path::builder();sampler.split_range(0.0..5.0/length,&mut raw);
    let raw=raw.build();assert!(matches!(raw.iter().next(),Some(lyon_path::Event::Begin{at}) if !at.x.is_finite() && !at.y.is_finite()));
    let repaired=dashes::path(&source,&[5.0,3.0]).unwrap();
    assert!(matches!(repaired.iter().next(),Some(lyon_path::Event::Begin{at}) if at.x==20.0 && at.y==0.0));
    assert!(build(&commands,&o).unwrap().info.triangles>0);
}
