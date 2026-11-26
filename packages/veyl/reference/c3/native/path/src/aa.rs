// Opt-in whole-mesh coverage: one nonzero-winding tiny-skia fill, rather than
// alpha blending antialiased triangles separately. Binary Lyon output is intact.
use super::{Triangle,finite,area,TRIANGLE_LIMIT};
use std::{ptr,slice,panic::{catch_unwind,AssertUnwindSafe},sync::atomic::{AtomicUsize,Ordering}};
const ABI:u32=1;
// tiny-skia's AA scan converter samples4x4. Rendering at4x then resolving
//4x4 gives16x16 effective coverage without per-triangle alpha seams.
const QUALITY:u32=4;
static LIVE:AtomicUsize=AtomicUsize::new(0);
#[repr(C)] pub struct Options {abi:u32,scale:f32,phase_x:f32,phase_y:f32,max_width:u32,max_height:u32}
#[repr(C)] #[derive(Clone,Copy,Default,Debug)] pub struct Info {abi:u32,x:i32,y:i32,width:u32,height:u32,bytes:u32}
pub struct Mask {info:Info,pixels:Vec<u8>}
fn build(triangles:&[Triangle],options:&Options)->Result<Mask,u32>{
    if options.abi!=ABI || !options.scale.is_finite() || options.scale<=0.0 || options.scale>8.0 ||
        !options.phase_x.is_finite() || !options.phase_y.is_finite() || !(0.0..1.0).contains(&options.phase_x) || !(0.0..1.0).contains(&options.phase_y) ||
        options.max_width==0 || options.max_width>2048 || options.max_height==0 || options.max_height>1024 || triangles.len()>TRIANGLE_LIMIT {return Err(1);}
    if triangles.is_empty(){return Ok(Mask{info:Info{abi:ABI,..Info::default()},pixels:Vec::new()});}
    let scale=options.scale as f64;let phase=(options.phase_x as f64,options.phase_y as f64);
    let mut bounds=(f64::INFINITY,f64::INFINITY,f64::NEG_INFINITY,f64::NEG_INFINITY);
    for t in triangles {
        if !finite(t.a) || !finite(t.b) || !finite(t.c) || area(t.a,t.b,t.c)<=0.0{return Err(1);}
        for p in [t.a,t.b,t.c]{let x=p.x as f64*scale+phase.0;let y=p.y as f64*scale+phase.1;bounds.0=bounds.0.min(x);bounds.1=bounds.1.min(y);bounds.2=bounds.2.max(x);bounds.3=bounds.3.max(y);}
    }
    let left=bounds.0.floor()-1.0;let top=bounds.1.floor()-1.0;
    let width=bounds.2.ceil()+1.0-left;let height=bounds.3.ceil()+1.0-top;
    if width>options.max_width as f64 || height>options.max_height as f64 || width<1.0 || height<1.0 || width*height>2_097_152.0{return Err(2);}
    let width=width as u32;let height=height as u32;
    let mut path=tiny_skia::PathBuilder::new();
    for t in triangles {
        for (index,p) in [t.a,t.b,t.c].into_iter().enumerate(){
            let x=((p.x as f64*scale+phase.0-left)*QUALITY as f64) as f32;let y=((p.y as f64*scale+phase.1-top)*QUALITY as f64) as f32;
            if index==0{path.move_to(x,y);}else{path.line_to(x,y);}
        }
        path.close();
    }
    let path=path.finish().ok_or(3u32)?;
    // At the existing2MiB physical mask limit this temporary is at most32MiB.
    let mut mask=tiny_skia::Mask::new(width*QUALITY,height*QUALITY).ok_or(2u32)?;
    mask.fill_path(&path,tiny_skia::FillRule::Winding,true,tiny_skia::Transform::identity());
    let mut pixels=vec![0u8;(width*height) as usize];
    for y in 0..height{for x in 0..width{
        let mut total=0u32;
        for yy in 0..QUALITY{for xx in 0..QUALITY{total+=mask.data()[((y*QUALITY+yy)*width*QUALITY+x*QUALITY+xx) as usize] as u32;}}
        pixels[(y*width+x) as usize]=((total+QUALITY*QUALITY/2)/(QUALITY*QUALITY)) as u8;
    }}
    Ok(Mask{info:Info{abi:ABI,x:left as i32,y:top as i32,width,height,bytes:width*height},pixels})
}
#[no_mangle] pub unsafe extern "C" fn ptah_path_aa_build(triangles:*const Triangle,count:u32,options:*const Options,output:*mut *mut Mask)->u32{
    if options.is_null() || output.is_null() || count as usize>TRIANGLE_LIMIT || (count!=0 && triangles.is_null()){return 1;}
    if ptr::read(options.cast::<u32>())!=ABI{return 1;}
    match catch_unwind(AssertUnwindSafe(||build(if count==0{&[]}else{slice::from_raw_parts(triangles,count as usize)},&*options))){
        Ok(Ok(mask))=>{ptr::write(output,Box::into_raw(Box::new(mask)));LIVE.fetch_add(1,Ordering::Relaxed);0},Ok(Err(code))=>code,Err(_)=>4
    }
}
#[no_mangle] pub unsafe extern "C" fn ptah_path_aa_info(mask:*const Mask,output:*mut Info)->u32{
    if mask.is_null() || output.is_null(){return 1;}ptr::write(output,(*mask).info);0
}
#[no_mangle] pub unsafe extern "C" fn ptah_path_aa_copy(mask:*const Mask,output:*mut u8,length:u32)->u32{
    if mask.is_null() || length as usize!=(*mask).pixels.len() || (length!=0 && output.is_null()){return 1;}
    if length!=0{ptr::copy_nonoverlapping((*mask).pixels.as_ptr(),output,length as usize);}0
}
#[no_mangle] pub unsafe extern "C" fn ptah_path_aa_free(mask:*mut Mask){if !mask.is_null(){drop(Box::from_raw(mask));LIVE.fetch_sub(1,Ordering::Relaxed);}}
#[no_mangle] pub extern "C" fn ptah_path_aa_live()->usize{LIVE.load(Ordering::Relaxed)}
#[cfg(test)] #[path="aa_tests.rs"] mod tests;
