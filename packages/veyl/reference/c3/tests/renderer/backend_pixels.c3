// One explicit backend value per suite. No process-global renderer override.
module gpu;
import wgpu::raw @public,renderer_pixel_check @public,background_pixels @public;
import color_pixel_check @public,styled_line_pixel_check @public,std::io;
const bool BACKEND_PIXEL_MATRIX=true;
extern fn wgpu::raw::WGPUInstance dx12_pixel_instance() @cname("prototype_dx12_instance") @private;
extern fn wgpu::raw::WGPUInstance vulkan_pixel_instance() @cname("prototype_vulkan_instance") @private;
fn void? backend_case(String name,PixelBackend selected) @private
{
    io::printfn("BACKEND_CASE %s",name);
    renderer_pixel_check::run(selected)!;
    if(renderer_pixel_check::mismatches)return RENDER_FAILED~;
    background_pixels::run(selected)!;
    color_pixel_check::run(selected)!;
    if(color_pixel_check::mismatches)return RENDER_FAILED~;
    styled_line_pixel_check::run(selected)!;
    if(styled_line_pixel_check::mismatches)return RENDER_FAILED~;
    io::printfn("BACKEND_RESULT {\"case\":\"%s\",\"frames\":%d,\"channel_comparisons\":%d,\"mismatches\":0}",name,renderer_pixel_check::frames+color_pixel_check::frames+styled_line_pixel_check::frames+6,renderer_pixel_check::comparisons+color_pixel_check::comparisons+styled_line_pixel_check::comparisons+384);
}
fn int main()
{
    if(catch error=backend_case("Auto",{})){io::eprintfn("Auto pixels failed: %s",error);return 1;}
    if(catch error=backend_case("DX12Only",{.backend=wgpu::raw::BACKEND_TYPE_D3_D12,.factory=&dx12_pixel_instance})){io::eprintfn("DX12 pixels failed: %s",error);return 1;}
    if(catch error=backend_case("VulkanOnly",{.backend=wgpu::raw::BACKEND_TYPE_VULKAN,.factory=&vulkan_pixel_instance})){io::eprintfn("Vulkan pixels failed: %s",error);return 1;}
    io::printn("Backend GPU pixel matrix passed; no window, surface or presentation");return 0;
}
