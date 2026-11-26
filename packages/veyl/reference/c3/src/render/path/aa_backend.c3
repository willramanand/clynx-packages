module ui::path;
import render::path::raw @public;
fn void? stage_aa_native(Triangle[] triangles,AAKey key,AAMask* output) @private
{
    // Public Triangle and private packet are both three tightly packed f32 pairs.
    $assert Triangle::size==raw::Triangle::size;
    raw::AAOptions options={1,key.scale,key.phase_x,key.phase_y,2048,1024};
    void* native;
    status(raw::aa_backend.build((raw::Triangle*)triangles.ptr,(uint)triangles.len,&options,&native))!;
    defer raw::aa_backend.free(native);
    raw::AAInfo info;status(raw::aa_backend.info(native,&info))!;
    if(info.abi!=1 || info.width>2048 || info.height>1024 || info.bytes!=(usz)info.width*info.height || (!info.width)!=(!info.height))return ABI_MISMATCH~;
    char[] pixels=mem::new_array(char,info.bytes);defer catch mem::free(pixels);
    status(raw::aa_backend.copy(native,pixels.ptr,info.bytes))!;
    output.key=key;output.info={info.x,info.y,info.width,info.height};output.pixels=pixels;
}
