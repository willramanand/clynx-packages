//! Private bounded GIF/WebP adapter. Original compositor follows image-rs GIF
//! disposal semantics; codec crates retain their MIT/Apache notices in third_party/image.
use std::{ffi::c_void,io::Cursor,num::NonZeroU64,panic::{catch_unwind,AssertUnwindSafe}};
const MAX_DIM:u32=4096;
const MAX_FRAMES:usize=256;
const MAX_BYTES:usize=64*1024*1024;
const MAX_INPUT:usize=80*1024*1024;
struct Frame { pixels:Vec<u8>,delay_ms:u32 }
struct Decoded { width:u32,height:u32,frames:Vec<Frame> }
fn frame_bytes(width:u32,height:u32)->Result<usize,i32> {
    if width==0||height==0||width>MAX_DIM||height>MAX_DIM{return Err(1);}
    Ok(width as usize*height as usize*4)
}
fn gif(bytes:&[u8])->Result<Decoded,i32> {
    let mut options=gif::DecodeOptions::new();options.set_color_output(gif::ColorOutput::RGBA);
    options.set_memory_limit(gif::MemoryLimit::Bytes(NonZeroU64::new(MAX_BYTES as u64).unwrap()));
    options.check_frame_consistency(true);
    let mut decoder=options.read_info(bytes).map_err(|_|2)?;
    let width=u32::from(decoder.width());let height=u32::from(decoder.height());let size=frame_bytes(width,height)?;
    let mut canvas=vec![0;size];let mut restore=Vec::new();let mut prior=gif::DisposalMethod::Any;
    let mut rect=(0usize,0usize,0usize,0usize);let mut frames=Vec::new();
    while let Some(frame)=decoder.read_next_frame().map_err(|_|2)? {
        if frames.len()==MAX_FRAMES || size>MAX_BYTES/(frames.len()+1){return Err(4);}
        match prior {
            gif::DisposalMethod::Background=>{
                for y in rect.1..rect.1+rect.3 {for x in rect.0..rect.0+rect.2 {canvas[(y*width as usize+x)*4..(y*width as usize+x)*4+4].fill(0);}}
            }
            gif::DisposalMethod::Previous=>canvas.copy_from_slice(&restore),_=>{}
        }
        if frame.dispose==gif::DisposalMethod::Previous{restore=canvas.clone();}else{restore.clear();}
        let left=usize::from(frame.left);let top=usize::from(frame.top);
        let fw=usize::from(frame.width);let fh=usize::from(frame.height);
        if left+fw>width as usize||top+fh>height as usize||frame.buffer.len()!=fw*fh*4{return Err(1);}
        for y in 0..fh {for x in 0..fw {
            let source=(y*fw+x)*4;let target=((top+y)*width as usize+left+x)*4;
            if frame.buffer[source+3]!=0{canvas[target..target+4].copy_from_slice(&frame.buffer[source..source+4]);}
        }}
        prior=frame.dispose;rect=(left,top,fw,fh);
        frames.push(Frame{pixels:canvas.clone(),delay_ms:u32::from(frame.delay)*10});
    }
    if frames.is_empty(){return Err(1);}
    if decoder.icc_profile().is_some(){return Err(5);} // No unimplemented color conversion advertised.
    Ok(Decoded{width,height,frames})
}
fn webp(bytes:&[u8])->Result<Decoded,i32> {
    let mut decoder=image_webp::WebPDecoder::new(Cursor::new(bytes)).map_err(|_|2)?;
    decoder.set_memory_limit(MAX_BYTES);
    if decoder.icc_profile().map_err(|_|2)?.is_some(){return Err(5);}
    let (width,height)=decoder.dimensions();let size=frame_bytes(width,height)?;
    let count=if decoder.is_animated(){decoder.num_frames() as usize}else{1};
    if count==0||count>MAX_FRAMES||size>MAX_BYTES/count{return Err(4);}
    let alpha=decoder.has_alpha();let buffer_size=decoder.output_buffer_size().ok_or(1)?;
    if buffer_size!=width as usize*height as usize*if alpha{4}else{3}{return Err(1);}
    let mut frames=Vec::with_capacity(count);
    for _ in 0..count {
        let mut data=vec![0;buffer_size];
        let delay_ms=if decoder.is_animated(){decoder.read_frame(&mut data).map_err(|_|2)?}else{decoder.read_image(&mut data).map_err(|_|2)?;100};
        let pixels=if alpha{data}else{let mut rgba=Vec::with_capacity(size);for rgb in data.chunks_exact(3){rgba.extend_from_slice(rgb);rgba.push(255);}rgba};
        frames.push(Frame{pixels,delay_ms});
    }
    Ok(Decoded{width,height,frames})
}
#[repr(C)]
pub struct Info { width:u32,height:u32,frames:u32 }
#[repr(C)]
pub struct FrameInfo { bytes:u64,numerator_ms:u32,denominator:u32 }
#[no_mangle]
pub extern "C" fn gpui_c3_image_abi(field:u32)->u32 {
    match field {0=>1,1=>std::mem::size_of::<Info>() as u32,2=>std::mem::size_of::<FrameInfo>() as u32,
        3=>std::mem::align_of::<FrameInfo>() as u32,4=>std::mem::offset_of!(FrameInfo,numerator_ms) as u32,_=>0}
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_image_decode(version:u32,bytes:*const u8,length:u64,output:*mut *mut c_void,info:*mut Info)->i32 {
    if version!=1{return 1;}
    if output.is_null()||info.is_null(){return 1;}*output=std::ptr::null_mut();
    if bytes.is_null()||length<4||length>MAX_INPUT as u64{return 1;}
    let data=std::slice::from_raw_parts(bytes,length as usize);
    match catch_unwind(AssertUnwindSafe(||{
        if data.starts_with(b"GIF87a")||data.starts_with(b"GIF89a"){gif(data)}
        else if data.len()>=12 && &data[..4]==b"RIFF" && &data[8..12]==b"WEBP"{webp(data)}else{Err(5)}
    })) {
        Ok(Ok(decoded))=>{*info=Info{width:decoded.width,height:decoded.height,frames:decoded.frames.len() as u32};*output=Box::into_raw(Box::new(decoded)) as *mut c_void;0},
        Ok(Err(error))=>error,Err(_)=>3
    }
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_image_frame(version:u32,value:*mut c_void,index:u32,info:*mut FrameInfo,output:*mut u8,capacity:u64)->i32 {
    if version!=1{return 1;}
    if value.is_null()||info.is_null(){return 1;}
    let image=&*(value as *const Decoded);let Some(frame)=image.frames.get(index as usize)else{return 1;};
    if output.is_null(){if capacity!=0{return 1;}}else if capacity<frame.pixels.len() as u64{return 4;}
    *info=FrameInfo{bytes:frame.pixels.len() as u64,numerator_ms:frame.delay_ms,denominator:1};
    if !output.is_null(){std::ptr::copy_nonoverlapping(frame.pixels.as_ptr(),output,frame.pixels.len());}0
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_image_close(value:*mut c_void) {if !value.is_null(){drop(Box::from_raw(value as *mut Decoded));}}

#[cfg(test)]
#[path="../tests/frames.rs"]
mod tests;
