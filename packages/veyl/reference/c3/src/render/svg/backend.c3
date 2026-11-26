module svg::backend @private;
import render::svg::raw @public, std::math, image;
alias raw=module render::svg::raw;
struct Vector { void* native; float width,height; uint nodes; }
fn void? status(uint code) @private
{
    switch (code)
    {
        case 0: return;
        case 1: return svg::INVALID_SVG~;
        case 2: return svg::CAPACITY~;
        case 3: return svg::UNSUPPORTED_SVG~;
        default: return svg::RASTER_FAILED~;
    }
}
fn void Vector.close(&self) { if (self.native) raw::free(self.native); *self={}; }
fn void? Vector.open(&self,String bytes)
{
    if (self.native || !bytes.len || bytes.len>1048576) return svg::INVALID_SVG~;
    if (raw::abi() != ((1UL<<32)|raw::Info::size)) return svg::ABI_MISMATCH~;
    Vector candidate;
    defer catch candidate.close();
    status(raw::parse(bytes.ptr,(usz)bytes.len,&candidate.native))!;
    raw::Info info; status(raw::info(candidate.native,&info))!;
    if (info.abi != 1 || !math::is_finite(info.width) || !math::is_finite(info.height) || info.width<=0 || info.height<=0 || info.width>1000000 || info.height>1000000 || info.nodes>16384) return svg::ABI_MISMATCH~;
    candidate.width=info.width; candidate.height=info.height; candidate.nodes=info.nodes;
    *self=candidate;
}
fn char[]? Vector.raster(self,uint width,uint height,uint mode)
{
    if (!self.native || !width || !height || width>image::MAX_DIMENSION || height>image::MAX_DIMENSION || mode>1) return svg::INVALID_SVG~;
    char[] pixels=mem::new_array(char,(sz)width*height*4);
    defer catch mem::free(pixels);
    status(raw::raster(self.native,width,height,mode,pixels.ptr,(usz)pixels.len))!;
    return pixels;
}
