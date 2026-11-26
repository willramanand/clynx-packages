// Dash measurement/split order follows pinned GPUI path_builder.rs (Zed
// Industries, Apache-2.0). Bounded input/work admission is original C3 policy.
use lyon_algorithms::measure::{PathMeasurements,SampleType};
use lyon_path::{iterator::PathIterator,Path};
pub fn valid(count:u32,values:&[f32;64])->bool {
    if count>64 || count%2!=0 { return false; }
    if count==0 { return true; }
    values[..count as usize].iter().all(|v|v.is_finite() && *v>=0.0 && *v<=1_000_000.0) &&
        values[..count as usize].iter().any(|v|*v>0.0)
}
pub fn path(source:&Path,pattern:&[f32])->Result<Path,u32> {
    // Pinned WithSvg inserts a coincident Line at ordinary arc starts.
    // Pinned measure::split_range can sample that zero-distance edge as NaN.
    // Omit only exact zero-length Lines for dash measurement; leave all curve,
    // contour and undashed degenerate-cap behavior untouched.
    let cleaned=without_zero_lines(source);
    let source=&cleaned;
    if source.iter().flattened(0.01).take(65537).count()>65536 { return Err(2); }
    let measurements=PathMeasurements::from_path(source,0.01);
    let mut sampler=measurements.create_sampler(source,SampleType::Normalized);
    let total=sampler.length();
    if !total.is_finite() || total<0.0 { return Err(1); }
    let mut builder=Path::builder();
    let mut pos=0.0; let mut index=0usize;
    while pos<total {
        if index==8192 { return Err(2); }
        let length=pattern[index%pattern.len()];
        let next=(pos+length).min(total);
        if length>0.0 && next<=pos { return Err(2); }
        if index%2==0 { sampler.split_range(pos/total..next/total,&mut builder); }
        pos=next; index+=1;
    }
    Ok(builder.build())
}
fn without_zero_lines(source:&Path)->Path {
    let mut builder=Path::builder();
    for event in source.iter() {
        if let lyon_path::Event::Line{from,to}=event {if from==to {continue;}}
        builder.path_event(event);
    }
    builder.build()
}
