// Private scoped tessellation ABI. No upstream Rust implementation copied.
// Package versions/checksums match the pinned GPUI path_builder.rs dependency.
use lyon_path::{math::{point, vector, Transform}, traits::SvgPathBuilder, ArcFlags, Path};
use lyon_geom::Angle;
use lyon_tessellation::{BuffersBuilder, FillOptions, FillRule, FillTessellator,
    FillVertex, LineCap, LineJoin, StrokeOptions, StrokeTessellator, StrokeVertex, VertexBuffers};
use std::{panic::{catch_unwind, AssertUnwindSafe}, ptr, slice};

const ABI: u32 = 2;
mod dashes;
mod aa;
const COMMAND_LIMIT: usize = 256;
const TRIANGLE_LIMIT: usize = 8192;
#[repr(C)]
#[derive(Clone, Copy, Default,Debug,PartialEq)]
pub struct Point { x: f32, y: f32 }
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Command { kind: u32, a: Point, b: Point, c: Point }
#[repr(C)]
pub struct Options {
    abi: u32, style: u32, fill_rule: u32, start_cap: u32, end_cap: u32, join: u32,
    width: f32, tolerance: f32, miter_limit: f32, transform: [f32; 6],
    dash_count: u32, dashes: [f32; 64],
}
#[repr(C)]
#[derive(Clone, Copy,Debug,PartialEq)]
pub struct Triangle { a: Point, b: Point, c: Point }
#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct Info { abi: u32, triangles: u32, x: f32, y: f32, width: f32, height: f32 }
pub struct Mesh { triangles: Vec<Triangle>, info: Info }
fn finite(p: Point) -> bool { p.x.is_finite() && p.y.is_finite() && p.x.abs()<=1_000_000.0 && p.y.abs()<=1_000_000.0 }
fn area(a: Point, b: Point, c: Point) -> f64 {
    (b.x as f64-a.x as f64)*(c.y as f64-a.y as f64)-(b.y as f64-a.y as f64)*(c.x as f64-a.x as f64)
}
fn cap(value: u32) -> LineCap { match value { 1=>LineCap::Square, 2=>LineCap::Round, _=>LineCap::Butt } }
fn build(commands: &[Command], options: &Options) -> Result<Mesh,u32> {
    if options.abi != ABI || commands.len() > COMMAND_LIMIT || options.style > 1 || options.fill_rule > 1 ||
        options.start_cap > 2 || options.end_cap > 2 || options.join > 3 ||
        !options.width.is_finite() || options.width <= 0.0 || options.width>1_000_000.0 || !options.tolerance.is_finite() ||
        options.tolerance < 0.001 || options.tolerance>10000.0 || !options.miter_limit.is_finite() || options.miter_limit < 1.0 || options.miter_limit>1000.0 ||
        options.transform.iter().any(|v| !v.is_finite()) || !dashes::valid(options.dash_count,&options.dashes) { return Err(1); }
    let mut builder = Path::builder().with_svg();
    let mut active = false;
    for c in commands {
        if c.kind > 5 || !finite(c.a) || !finite(c.b) || !finite(c.c) { return Err(1); }
        match c.kind {
            0 => { builder.move_to(point(c.a.x,c.a.y)); active=true; }
            1 => { if !active { return Err(1); } builder.line_to(point(c.a.x,c.a.y)); }
            2 => { if !active { return Err(1); } builder.quadratic_bezier_to(point(c.b.x,c.b.y),point(c.a.x,c.a.y)); }
            3 => { if !active { return Err(1); } builder.cubic_bezier_to(point(c.b.x,c.b.y),point(c.c.x,c.c.y),point(c.a.x,c.a.y)); }
            4 => { if !active { return Err(1); } builder.close(); active=false; }
            5 => {
                if !active || c.c.y<0.0 || c.c.y>3.0 || c.c.y.fract()!=0.0 { return Err(1); }
                let flags=c.c.y as u32;
                builder.arc_to(vector(c.b.x,c.b.y),Angle::degrees(c.c.x),ArcFlags{large_arc:flags&1!=0,sweep:flags&2!=0},point(c.a.x,c.a.y));
            }
            _ => return Err(1),
        }
    }
    let t=options.transform;
    let path=builder.build().transformed(&Transform::new(t[0],t[1],t[2],t[3],t[4],t[5]));
    // Bounds and finite transformed control points are checked before Lyon.
    for event in path.iter() {
        let valid=match event {
            lyon_path::Event::Begin { at }=>finite(Point{x:at.x,y:at.y}),
            lyon_path::Event::Line { from, to }=>[from.x,from.y,to.x,to.y].iter().all(|v|v.is_finite() && v.abs()<=1_000_000.0),
            lyon_path::Event::Quadratic { from, ctrl, to }=>[from.x,from.y,ctrl.x,ctrl.y,to.x,to.y].iter().all(|v|v.is_finite() && v.abs()<=1_000_000.0),
            lyon_path::Event::Cubic { from, ctrl1, ctrl2, to }=>[from.x,from.y,ctrl1.x,ctrl1.y,ctrl2.x,ctrl2.y,to.x,to.y].iter().all(|v|v.is_finite() && v.abs()<=1_000_000.0),
            lyon_path::Event::End { .. }=>true,
        };
        if !valid { return Err(1); }
    }
    let mut buffers: VertexBuffers<lyon_path::math::Point,u16> = VertexBuffers::new();
    if options.style == 0 {
        FillTessellator::new().tessellate_path(&path,
            &FillOptions::default().with_tolerance(options.tolerance).with_fill_rule(if options.fill_rule==0 { FillRule::EvenOdd } else { FillRule::NonZero }),
            &mut BuffersBuilder::new(&mut buffers,|v:FillVertex|v.position())).map_err(|_|3u32)?;
    } else {
        let dashed;
        let path=if options.dash_count!=0 {
            dashed=dashes::path(&path,&options.dashes[..options.dash_count as usize])?;
            &dashed
        } else { &path };
        let join=match options.join { 1=>LineJoin::MiterClip,2=>LineJoin::Round,3=>LineJoin::Bevel,_=>LineJoin::Miter };
        StrokeTessellator::new().tessellate_path(path,
            &StrokeOptions::default().with_line_width(options.width).with_tolerance(options.tolerance)
                .with_start_cap(cap(options.start_cap)).with_end_cap(cap(options.end_cap))
                .with_line_join(join).with_miter_limit(options.miter_limit),
            &mut BuffersBuilder::new(&mut buffers,|v:StrokeVertex|v.position())).map_err(|_|3u32)?;
    }
    if buffers.indices.len()/3 > TRIANGLE_LIMIT { return Err(2); }
    let mut triangles=Vec::with_capacity(buffers.indices.len()/3);
    let mut bounds=(f32::INFINITY,f32::INFINITY,f32::NEG_INFINITY,f32::NEG_INFINITY);
    for indices in buffers.indices.chunks_exact(3) {
        let p:[Point;3]=std::array::from_fn(|j|{let p=buffers.vertices[indices[j] as usize];Point{x:p.x,y:p.y}});
        if p.iter().any(|&v|!finite(v)) { return Err(1); }
        let signed=area(p[0],p[1],p[2]);
        if signed == 0.0 { continue; }
        let triangle=if signed>0.0 { Triangle{a:p[0],b:p[1],c:p[2]} } else { Triangle{a:p[0],b:p[2],c:p[1]} };
        for p in [triangle.a,triangle.b,triangle.c] {
            bounds.0=bounds.0.min(p.x); bounds.1=bounds.1.min(p.y); bounds.2=bounds.2.max(p.x); bounds.3=bounds.3.max(p.y);
        }
        triangles.push(triangle);
    }
    let mut info=Info{abi:ABI,triangles:triangles.len() as u32,..Info::default()};
    if !triangles.is_empty() {
        info.x=bounds.0; info.y=bounds.1; info.width=bounds.2-bounds.0; info.height=bounds.3-bounds.1;
        if !info.width.is_finite() || !info.height.is_finite() { return Err(1); }
    }
    Ok(Mesh{triangles,info})
}
#[no_mangle]
pub unsafe extern "C" fn ptah_path_build(commands:*const Command,count:u32,options:*const Options,output:*mut *mut Mesh) -> u32 {
    if options.is_null() || output.is_null() || count as usize>COMMAND_LIMIT || (count!=0 && commands.is_null()) { return 1; }
    // Reject an old/short packet before creating a reference to ABI2 storage.
    if ptr::read(options.cast::<u32>())!=ABI { return 1; }
    match catch_unwind(AssertUnwindSafe(||build(if count==0 {&[]} else {slice::from_raw_parts(commands,count as usize)},&*options))) {
        Ok(Ok(mesh))=>{ptr::write(output,Box::into_raw(Box::new(mesh)));0},Ok(Err(code))=>code,Err(_)=>4,
    }
}
#[no_mangle]
pub unsafe extern "C" fn ptah_path_info(mesh:*const Mesh,output:*mut Info) -> u32 {
    if mesh.is_null() || output.is_null() { return 1; } ptr::write(output,(*mesh).info);0
}
#[no_mangle]
pub unsafe extern "C" fn ptah_path_copy(mesh:*const Mesh,output:*mut Triangle,count:u32) -> u32 {
    if mesh.is_null() || count as usize!=(*mesh).triangles.len() || (count!=0 && output.is_null()) { return 1; }
    if count!=0 {ptr::copy_nonoverlapping((*mesh).triangles.as_ptr(),output,count as usize);} 0
}
#[no_mangle]
pub unsafe extern "C" fn ptah_path_free(mesh:*mut Mesh) { if !mesh.is_null() {drop(Box::from_raw(mesh));} }
#[cfg(test)] mod tests;
