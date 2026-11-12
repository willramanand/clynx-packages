use super::*;
use crate::Point;
fn options(scale:f32,x:f32,y:f32)->Options{Options{abi:ABI,scale,phase_x:x,phase_y:y,max_width:2048,max_height:1024}}
fn rectangle(x:f32,y:f32,w:f32,h:f32)->[Triangle;2]{
    let a=Point{x,y};let b=Point{x:x+w,y};let c=Point{x:x+w,y:y+h};let d=Point{x,y:y+h};
    [Triangle{a,b,c},Triangle{a,b:c,c:d}]
}
fn sample(mask:&Mask,x:i32,y:i32)->u8{
    let x=x-mask.info.x;let y=y-mask.info.y;
    if x<0 || y<0 || x>=mask.info.width as i32 || y>=mask.info.height as i32{0}else{mask.pixels[y as usize*mask.info.width as usize+x as usize]}
}
fn rect_area(x:i32,y:i32,left:f64,top:f64,right:f64,bottom:f64)->f64{
    ((x as f64+1.0).min(right)-(x as f64).max(left)).max(0.0)*((y as f64+1.0).min(bottom)-(y as f64).max(top)).max(0.0)
}
#[test] fn subpixel_rectangle_exact_union_and_no_internal_seam(){
    for scale in [1.0,1.5,2.0] {for phase in [(0.0,0.0),(0.25,0.75),(0.1,0.3),(0.99999,0.125)]{
        let triangles=rectangle(2.125,-1.25,10.5,10.0);
        let mask=build(&triangles,&options(scale,phase.0,phase.1)).unwrap();
        let left=2.125*scale as f64+phase.0 as f64;let top=-1.25*scale as f64+phase.1 as f64;
        let mut maximum=0;
        for y in mask.info.y..mask.info.y+mask.info.height as i32{for x in mask.info.x..mask.info.x+mask.info.width as i32{
            let expected=(rect_area(x,y,left,top,left+10.5*scale as f64,top+10.0*scale as f64)*255.0).round() as i32;
            maximum=maximum.max((sample(&mask,x,y) as i32-expected).abs());
            let budget=if phase==(0.1,0.3){16}else{2};
            assert!((sample(&mask,x,y) as i32-expected).abs()<=budget,"scale={scale},phase={phase:?},pixel={x},{y},actual={},expected={expected}",sample(&mask,x,y));
        }}
        eprintln!("analytic rectangle scale={scale} phase={phase:?} maximumA8delta={maximum}");
        let mut duplicate=triangles.to_vec();duplicate.extend(triangles);
        assert_eq!(mask.pixels,build(&duplicate,&options(scale,phase.0,phase.1)).unwrap().pixels,"Duplicate triangles are filled as one union, never blended twice");
    }}
    let mask=build(&rectangle(0.0,0.0,16.0,16.0),&options(1.0,0.0,0.0)).unwrap();
    for y in 0..16{for x in 0..16{assert_eq!(sample(&mask,x,y),255,"Interior/shared diagonal has full coverage");}}
}
#[test] fn analytic_hole_and_fractional_diagonal(){
    let mut ring=Vec::new();for (x,y,w,h) in [(0.0,0.0,12.0,4.0),(0.0,8.0,12.0,4.0),(0.0,4.0,4.0,4.0),(8.0,4.0,4.0,4.0)]{ring.extend(rectangle(x,y,w,h));}
    let mask=build(&ring,&options(1.5,0.25,0.75)).unwrap();
    for y in mask.info.y..mask.info.y+mask.info.height as i32{for x in mask.info.x..mask.info.x+mask.info.width as i32{
        let coverage=rect_area(x,y,0.25,0.75,18.25,18.75)-rect_area(x,y,6.25,6.75,12.25,12.75);
        assert!((sample(&mask,x,y) as i32-(coverage*255.0).round() as i32).abs()<=2);
    }}
    // A45degree half-pixel diagonal splits each diagonal cell exactly in half.
    let triangle=Triangle{a:Point{x:0.0,y:0.0},b:Point{x:12.0,y:0.0},c:Point{x:0.0,y:12.0}};
    let mask=build(&[triangle],&options(1.0,0.0,0.0)).unwrap();
    eprintln!("analytic diagonal half-cell actualA8={} continuousA8=128",sample(&mask,11,0));
    for y in 0..12{for x in 0..12{
        let expected=if x+y<11{255}else if x+y==11{128}else{0};
        assert!((sample(&mask,x,y) as i32-expected).abs()<=9,"Diagonal coverage {x},{y} actual{}",sample(&mask,x,y));
    }}
}
#[test] fn packets_capacity_and_atomic_copy(){
    use std::mem::{size_of,offset_of};
    assert_eq!(size_of::<Options>(),24);assert_eq!(size_of::<Info>(),24);assert_eq!(offset_of!(Options,max_width),16);
    let old=77u32;let sentinel=0x1234usize as *mut Mask;let mut out=sentinel;
    assert_eq!(unsafe{gpui_path_aa_build(ptr::null(),0,(&old as *const u32).cast(),&mut out)},1);assert_eq!(out,sentinel);
    let triangles=rectangle(0.0,0.0,20.0,10.0);let mut small=options(1.0,0.0,0.0);small.max_width=2;
    assert_eq!(unsafe{gpui_path_aa_build(triangles.as_ptr(),2,&small,&mut out)},2);assert_eq!(out,sentinel);
    let normal=options(1.0,0.25,0.75);
    assert_eq!(unsafe{gpui_path_aa_build(triangles.as_ptr(),2,&normal,&mut out)},0);
    let mut info=Info::default();assert_eq!(unsafe{gpui_path_aa_info(out,&mut info)},0);
    let mut bytes=vec![73u8;info.bytes as usize];assert_eq!(unsafe{gpui_path_aa_copy(out,bytes.as_mut_ptr(),info.bytes-1)},1);assert!(bytes.iter().all(|b|*b==73));
    assert_eq!(unsafe{gpui_path_aa_copy(out,bytes.as_mut_ptr(),info.bytes)},0);assert!(bytes.iter().any(|b|*b>0));
    unsafe{gpui_path_aa_free(out)};
}
#[test] #[ignore] fn observational_cold_mask_costs(){
    for (w,h) in [(16.0,16.0),(128.0,96.0),(512.0,384.0),(1024.0,768.0),(2045.5,1021.5)]{
        let triangles=rectangle(0.0,0.0,w,h);let mut times=Vec::new();let mut dimensions=(0,0);
        for _ in 0..3{
            let start=std::time::Instant::now();let mask=build(&triangles,&options(1.0,0.25,0.375)).unwrap();
            times.push(start.elapsed().as_secs_f64()*1000.0);dimensions=(mask.info.width,mask.info.height);std::hint::black_box(mask);
        }
        times.sort_by(|a,b|a.partial_cmp(b).unwrap());
        eprintln!("OBSERVATION only: cold two-triangle16x mask {}x{}, temporary{} bytes, median{:.3}ms, range{:.3}..{:.3}ms, no cache/upload; no broadperfqualification",dimensions.0,dimensions.1,dimensions.0 as u64*dimensions.1 as u64*16,times[1],times[0],times[2]);
    }
}
