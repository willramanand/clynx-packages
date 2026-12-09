// Renderer-private lazy textures. Binding zero and RGB coverage always keep the
// original shared pages; only sRGB image binding one varies in painter order.
module gpu;
import image,wgpu::raw @public;
alias w=module wgpu::raw;
struct ExtraImagePage @private {w::WGPUTexture texture;w::WGPUTextureView view;w::WGPUBindGroup group;uint width,height;}
fn void close_image_page(ExtraImagePage* page) @private
{
    if(page.group)w::wgpuBindGroupRelease(page.group);
    if(page.view)w::wgpuTextureViewRelease(page.view);
    if(page.texture)w::wgpuTextureRelease(page.texture);
    *page={};
}
// Construction runs in its own error scopes: a rejected page is retried by a
// later frame instead of poisoning the shared device error counter.
fn ExtraImagePage? create_image_page(State* state,image::Page source) @private
{
    push_error_scopes(state);
    ExtraImagePage? page=create_image_page_scoped(state,source);
    if(!pop_error_scopes(state))return page;
    if(try created=page)close_image_page(&created);
    return RENDER_FAILED~;
}
fn ExtraImagePage? create_image_page_scoped(State* state,image::Page source) @private
{
    ExtraImagePage result;defer catch close_image_page(&result);
    w::WGPUTextureDescriptor descriptor=w::init_texture_descriptor();
    descriptor.size={source.width,source.height,1};descriptor.dimension=w::TEXTURE_DIMENSION_2_D;
    descriptor.format=w::TEXTURE_FORMAT_RGBA8_UNORM_SRGB;
    descriptor.usage=w::TEXTURE_USAGE_TEXTURE_BINDING|w::TEXTURE_USAGE_COPY_DST;
    result.texture=w::wgpuDeviceCreateTexture(state.device,&descriptor);
    if(!result.texture)return RENDER_FAILED~;
    result.view=w::wgpuTextureCreateView(result.texture,null);
    if(!result.view)return RENDER_FAILED~;
    w::WGPUBindGroupEntry[DESCRIPTORS_PER_GROUP] bindings;
    foreach(index,&binding:bindings)
    {
        *binding=w::init_bind_group_entry();binding.binding=(uint)index;
        binding.textureView=index==0 ? state.atlas_view : (index==1 ? result.view : state.coverage_view);
    }
    w::WGPUBindGroupDescriptor group=w::init_bind_group_descriptor();
    group.layout=state.atlas_layout;group.entryCount=DESCRIPTORS_PER_GROUP;group.entries=&bindings[0];
    result.group=w::wgpuDeviceCreateBindGroup(state.device,&group);
    if(state.page_observer)state.page_observer(state,{});
    if(!result.group||state.context.lost.load())return RENDER_FAILED~;
    result.width=source.width;result.height=source.height;return result;
}
fn void? prepare_image_pages(State* state,image::Page[] sources) @private
{
    ExtraImagePage[image::EXTRA_PAGE_LIMIT] candidates;
    defer {foreach(&page:candidates)close_image_page(page);}
    foreach(index,source:sources)
    {
        ExtraImagePage* existing=&state.extra_images[index];
        if(existing.texture&&existing.width==source.width&&existing.height==source.height)continue;
        candidates[index]=create_image_page(state,source)!;
    }
    // Construction failures leave all previously usable native pages intact.
    foreach(index,&page:state.extra_images)
    {
        if(index>=sources.len){close_image_page(page);continue;}
        if(candidates[index].texture){close_image_page(page);*page=candidates[index];candidates[index]={};}
    }
}
fn void upload_image_pages(State* state,image::Page[] sources) @private
{
    foreach(index,source:sources)
    {
        w::WGPUTexelCopyTextureInfo target=w::init_texel_copy_texture_info();target.texture=state.extra_images[index].texture;
        w::WGPUTexelCopyBufferLayout layout=w::init_texel_copy_buffer_layout();layout.bytesPerRow=source.width*4;layout.rowsPerImage=source.height;
        w::WGPUExtent3D size={source.width,source.height,1};
        w::wgpuQueueWriteTexture(state.queue,&target,source.pixels.ptr,(usz)source.pixels.len,&layout,&size);
    }
}
