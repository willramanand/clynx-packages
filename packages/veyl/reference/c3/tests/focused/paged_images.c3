module paged_image_focus;
import image_checks,paged_image_checks,gpu @public,wgpu::raw @public;
fn int main(String[] args)
{
    if(args.len>2)return 2;
    gpu::PixelBackend selected;
    if(args.len==2)
    {
        switch(args[1])
        {
            case "Auto":selected={};
            case "DX12":selected.backend=wgpu::raw::BACKEND_TYPE_D3_D12;
            case "Vulkan":selected.backend=wgpu::raw::BACKEND_TYPE_VULKAN;
            default:return 2;
        }
    }
    image_checks::run();paged_image_checks::run(selected);return 0;
}
