// This test-only file joins gpu to inspect its private native format selection.
module gpu;
import wgpu::raw @public, std::io, libc;
fn void check_surface_color()
{
    wgpu::raw::WGPUTextureFormat[3] choices = {wgpu::raw::TEXTURE_FORMAT_RGBA8_UNORM,
        wgpu::raw::TEXTURE_FORMAT_BGRA8_UNORM_SRGB, wgpu::raw::TEXTURE_FORMAT_RGBA8_UNORM_SRGB};
    if (srgb_surface(choices[..])!! != wgpu::raw::TEXTURE_FORMAT_BGRA8_UNORM_SRGB) libc::exit(1);
    choices[1] = wgpu::raw::TEXTURE_FORMAT_RGBA8_UNORM;
    if (srgb_surface(choices[..])!! != wgpu::raw::TEXTURE_FORMAT_RGBA8_UNORM_SRGB) libc::exit(1);
    choices[2] = wgpu::raw::TEXTURE_FORMAT_RGBA8_UNORM;
    bool rejected = false;
    if (catch err = srgb_surface(choices[..])) rejected = err == INITIALIZATION_FAILED;
    if (!rejected) libc::exit(1);
    io::printn("Surface color checks passed: explicit supported sRGB preference, incompatible output rejection");
}
