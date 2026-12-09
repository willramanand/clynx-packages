import emoji_group_pixel_checks, gpu @public, wgpu::raw @public, std::io;
fn int main(String[] args)
{
    gpu::PixelBackend selected;
    if(args.len>2)return 2;
    if(args.len==2)
    {
        switch(args[1]){case "Auto":selected={};case "DX12":selected.backend=wgpu::raw::BACKEND_TYPE_D3_D12;case "Vulkan":selected.backend=wgpu::raw::BACKEND_TYPE_VULKAN;default:return 2;}
    }
    if(catch err=emoji_group_pixel_checks::run(selected)) { std::io::eprintfn("Emoji group GPU failed: %s",err); return 1; } return 0;
}
