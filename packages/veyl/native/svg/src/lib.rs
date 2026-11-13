// Original private SVG ABI; raster sizing follows pinned GPUI svg_renderer.rs.
// Copyright Zed Industries, Apache-2.0 for that adapted sizing pattern.
// Renderer/parser: resvg/usvg 0.46.0 (Apache-2.0 OR MIT).
use resvg::{tiny_skia::{Pixmap, Transform}, usvg};
use std::{panic::{catch_unwind, AssertUnwindSafe}, ptr, slice};
use std::sync::atomic::{AtomicUsize, Ordering};
const ABI: u32 = 1;
const MAX_BYTES: usize = 1_048_576;
const MAX_NODES: u32 = 16_384;
// Match the bounded image resource dimensions; raster storage remains lazy.
const MAX_RASTER_DIMENSION: u32 = 4096;
static LIVE: AtomicUsize = AtomicUsize::new(0);
#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct Info { abi: u32, width: f32, height: f32, nodes: u32 }
pub struct Document { tree: usvg::Tree, info: Info }
fn parse(bytes: &[u8]) -> Result<Document,u32> {
    if bytes.is_empty() || bytes.len()>MAX_BYTES { return Err(2); }
    let xml=std::str::from_utf8(bytes).map_err(|_|1u32)?;
    let parsed=roxmltree::Document::parse_with_options(xml,roxmltree::ParsingOptions {
        allow_dtd: false, nodes_limit: MAX_NODES, ..Default::default()
    }).map_err(|_|1u32)?;
    let mut nodes=0;
    for node in parsed.descendants().filter(|n|n.is_element()) {
        nodes+=1;
        if node.ancestors().count()>128 { return Err(2); }
        if matches!(node.tag_name().name(),"text"|"tspan"|"textPath"|"image"|"feImage"|"foreignObject"|"script"|"filter"|"animate"|"animateTransform"|"animateMotion"|"set"|"audio"|"video") { return Err(3); }
        for attribute in node.attributes() {
            if attribute.name()=="href" && !attribute.value().starts_with('#') { return Err(3); }
        }
    }
    let mut options=usvg::Options::default();
    options.image_href_resolver=usvg::ImageHrefResolver {
        resolve_data: Box::new(|_,_,_|None), resolve_string: Box::new(|_,_|None)
    };
    let tree=usvg::Tree::from_data(bytes,&options).map_err(|_|1u32)?;
    let size=tree.size();
    if size.width()>1_000_000.0 || size.height()>1_000_000.0 { return Err(2); }
    Ok(Document { info: Info { abi: ABI, width:size.width(), height:size.height(), nodes }, tree })
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_svg_parse(bytes:*const u8,len:usize,out:*mut *mut Document)->u32 {
    if bytes.is_null() || out.is_null() || len==0 || len>MAX_BYTES { return 1; }
    match catch_unwind(AssertUnwindSafe(||parse(slice::from_raw_parts(bytes,len)))) {
        Ok(Ok(document))=>{ let document=Box::into_raw(Box::new(document)); LIVE.fetch_add(1,Ordering::Relaxed); ptr::write(out,document); 0 },
        Ok(Err(status))=>status, Err(_)=>4
    }
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_svg_info(document:*const Document,out:*mut Info)->u32 {
    if document.is_null() || out.is_null() { return 1; }
    ptr::write(out,(*document).info); 0
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_svg_raster(document:*const Document,width:u32,height:u32,mode:u32,out:*mut u8,len:usize)->u32 {
    if document.is_null() || out.is_null() || width==0 || height==0 || width>MAX_RASTER_DIMENSION || height>MAX_RASTER_DIMENSION || mode>1 || len!=width as usize*height as usize*4 { return 2; }
    let result=catch_unwind(AssertUnwindSafe(|| {
        let document=&*document;
        let size=document.tree.size();
        let sx=width as f32/size.width(); let sy=height as f32/size.height();
        if !sx.is_finite() || !sy.is_finite() { return Err(2); }
        let mut pixmap=Pixmap::new(width,height).ok_or(2u32)?;
        let transform=Transform::from_scale(sx,sy);
        resvg::render(&document.tree,transform,&mut pixmap.as_mut());
        let pixels=pixmap.pixels();
        // Publish only after all fallible rendering. tiny-skia stores premultiplied
        // sRGB; the C3 image contract is straight sRGB RGBA, with linear alpha.
        let output=slice::from_raw_parts_mut(out,len);
        for (source,target) in pixels.iter().zip(output.chunks_exact_mut(4)) {
            let a=source.alpha() as u32;
            target[3]=a as u8;
            if mode==1 { target[..3].fill(255); }
            else if a==0 { target[..3].fill(0); }
            else {
                target[0]=((source.red() as u32*255+a/2)/a).min(255) as u8;
                target[1]=((source.green() as u32*255+a/2)/a).min(255) as u8;
                target[2]=((source.blue() as u32*255+a/2)/a).min(255) as u8;
            }
        }
        Ok::<(),u32>(())
    }));
    match result { Ok(Ok(()))=>0,Ok(Err(status))=>status,Err(_)=>4 }
}
#[no_mangle]
pub unsafe extern "C" fn gpui_c3_svg_free(document:*mut Document) {
    if !document.is_null() { let _=catch_unwind(AssertUnwindSafe(|| { drop(Box::from_raw(document)); LIVE.fetch_sub(1,Ordering::Relaxed); })); }
}
#[no_mangle]
pub extern "C" fn gpui_c3_svg_abi()->u64 { ((ABI as u64)<<32)|std::mem::size_of::<Info>() as u64 }
#[no_mangle]
pub extern "C" fn gpui_c3_svg_live()->usize { LIVE.load(Ordering::Relaxed) }
