use super::*;
use std::borrow::Cow;
fn gif_fixture()->Vec<u8> {
    let mut bytes=Vec::new();
    {
        let palette=[0,0,0,255,0,0,0,255,0,0,0,255];
        let mut encoder=gif::Encoder::new(&mut bytes,2,1,&palette).unwrap();
        for (left,pixels,dispose,delay) in [(0,vec![1,1],gif::DisposalMethod::Keep,2),
            (0,vec![2],gif::DisposalMethod::Previous,3),(1,vec![3],gif::DisposalMethod::Background,4),
            (0,vec![0],gif::DisposalMethod::Keep,5)] {
            let frame=gif::Frame{left,top:0,width:pixels.len() as u16,height:1,delay,dispose,transparent:Some(0),buffer:Cow::Owned(pixels),..Default::default()};
            encoder.write_frame(&frame).unwrap();
        }
    }
    bytes
}
fn lossless(pixels:&[u8],width:u32,height:u32)->Vec<u8> {
    let mut bytes=Vec::new();image_webp::WebPEncoder::new(&mut bytes).encode(pixels,width,height,image_webp::ColorType::Rgba8).unwrap();bytes
}
fn chunk(out:&mut Vec<u8>,name:&[u8;4],data:&[u8]) {
    out.extend_from_slice(name);out.extend_from_slice(&(data.len() as u32).to_le_bytes());out.extend_from_slice(data);if data.len()%2!=0{out.push(0);}
}
fn webp_fixture()->Vec<u8> {
    let mut chunks=Vec::new();let mut header=vec![0x12,0,0,0];header.extend_from_slice(&[1,0,0,0,0,0]);
    chunk(&mut chunks,b"VP8X",&header);chunk(&mut chunks,b"ANIM",&[0,0,0,0,0,0]);
    for (pixels,width,delay) in [(vec![255,0,0,255,255,0,0,255],2u32,20u32),(vec![0,255,0,255],1,30)] {
        let encoded=lossless(&pixels,width,1);let mut frame=vec![0;6];
        frame.extend_from_slice(&(width-1).to_le_bytes()[..3]);frame.extend_from_slice(&[0;3]);
        frame.extend_from_slice(&delay.to_le_bytes()[..3]);frame.push(2); // replace, retain after display
        frame.extend_from_slice(&encoded[12..]);chunk(&mut chunks,b"ANMF",&frame);
    }
    let mut out=b"RIFF".to_vec();out.extend_from_slice(&((chunks.len()+4) as u32).to_le_bytes());out.extend_from_slice(b"WEBP");out.extend_from_slice(&chunks);out
}
#[test]
fn gif_partial_frames_restore_previous_and_clear_background() {
    let decoded=super::gif(&gif_fixture()).unwrap();assert_eq!((decoded.width,decoded.height,decoded.frames.len()),(2,1,4));
    let expected=[[255,0,0,255,255,0,0,255],[0,255,0,255,255,0,0,255],[255,0,0,255,0,0,255,255],[255,0,0,255,0,0,0,0]];
    for (i,frame) in decoded.frames.iter().enumerate(){assert_eq!(frame.pixels,expected[i]);assert_eq!(frame.delay_ms,(i as u32+2)*10);}
}
#[test]
fn gif_interlaced_rows_are_restored_to_canvas_order() {
    let mut bytes=Vec::new();{
        let mut encoder=gif::Encoder::new(&mut bytes,1,8,&[0,0,0,255,0,0,0,255,0,0,0,255]).unwrap();
        let frame=gif::Frame{width:1,height:8,interlaced:true,buffer:Cow::Borrowed(&[1,2,3,1,2,1,3,2]),..Default::default()};
        encoder.write_frame(&frame).unwrap();
    }
    let decoded=super::gif(&bytes).unwrap();
    for (y,index) in [1usize,2,3,1,2,3,1,2].into_iter().enumerate(){
        let colors=[[0,0,0,255],[255,0,0,255],[0,255,0,255],[0,0,255,255]];
        assert_eq!(&decoded.frames[0].pixels[y*4..y*4+4],&colors[index]);
    }
}
#[test]
fn webp_animation_composes_partial_frames_and_static_rgb_is_opaque() {
    let decoded=super::webp(&webp_fixture()).unwrap();assert_eq!((decoded.width,decoded.height,decoded.frames.len()),(2,1,2));
    assert_eq!(decoded.frames[0].pixels,[255,0,0,255,255,0,0,255]);assert_eq!(decoded.frames[1].pixels,[0,255,0,255,255,0,0,255]);
    assert_eq!((decoded.frames[0].delay_ms,decoded.frames[1].delay_ms),(20,30));
    let decoded=super::webp(&lossless(&[1,2,3,255],1,1)).unwrap();assert_eq!(decoded.frames[0].pixels,[1,2,3,255]);
}
#[test]
fn private_version_capacity_and_malformed_publication_are_atomic() {
    unsafe {
        let dangling=1usize as *mut c_void;
        assert_eq!(gpui_c3_image_decode(0,dangling as _,1,dangling as _,dangling as _),1);
        assert_eq!(gpui_c3_image_frame(0,dangling,0,dangling as _,dangling as _,1),1);
        let bytes=gif_fixture();let mut handle=std::ptr::null_mut();let mut info=Info{width:99,height:99,frames:99};
        assert_eq!(gpui_c3_image_decode(1,bytes.as_ptr(),bytes.len() as u64,&mut handle,&mut info),0);
        assert_eq!((info.width,info.height,info.frames),(2,1,4));
        let mut pixels=[91;8];let mut details=FrameInfo{bytes:99,numerator_ms:99,denominator:99};
        assert_eq!(gpui_c3_image_frame(1,handle,0,&mut details,pixels.as_mut_ptr(),7),4);assert_eq!(pixels,[91;8]);assert_eq!(details.bytes,99);
        assert_eq!(gpui_c3_image_frame(1,handle,3,&mut details,pixels.as_mut_ptr(),8),0);assert_eq!(pixels,[255,0,0,255,0,0,0,0]);
        gpui_c3_image_close(handle);handle=dangling;
        assert_ne!(gpui_c3_image_decode(1,bytes.as_ptr(),(bytes.len()-4) as u64,&mut handle,&mut info),0);assert!(handle.is_null());
    }
}
#[test]
fn frame_count_and_extent_limits_precede_publication() {
    assert!(frame_bytes(4097,1).is_err());assert!(frame_bytes(0,1).is_err());
    let mut bytes=Vec::new();{
        let mut encoder=gif::Encoder::new(&mut bytes,1,1,&[0,0,0,255,0,0]).unwrap();
        let frame=gif::Frame{width:1,height:1,buffer:Cow::Borrowed(&[1]),..Default::default()};
        for _ in 0..257{encoder.write_frame(&frame).unwrap();}
    }
    assert!(matches!(super::gif(&bytes),Err(4)));
    let mut profile=Vec::new();let mut encoder=image_webp::WebPEncoder::new(&mut profile);encoder.set_icc_profile(vec![1,2,3]);
    encoder.encode(&[255,0,0,255],1,1,image_webp::ColorType::Rgba8).unwrap();
    assert!(matches!(super::webp(&profile),Err(5)));
}
#[test]
fn export_explicit_test_fixtures() {
    if let Some(path)=std::env::var_os("C3_IMAGE_FIXTURE_OUTPUT") {
        let path=std::path::Path::new(&path);assert!(path.is_absolute());std::fs::create_dir_all(path).unwrap();
        std::fs::write(path.join("disposal.gif"),gif_fixture()).unwrap();std::fs::write(path.join("partial.webp"),webp_fixture()).unwrap();
    }
}
