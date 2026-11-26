// Internal, opt-in GPU diagnostic. No window, surface or presentation.
// Native mapping follows pinned wgpu-native v29.0.1.1 src/lib.rs callbacks.
module gpu;
import image,wgpu::raw @public, platform,platform::windowing, render::color, std::atomic, std::io;
alias w = module wgpu::raw;

struct MapMailbox @private
{
    Atomic{uint} result; // 0 pending, 1 success, 2 failure; callback writes only this.
    MapMailbox* next;
}
struct Offscreen @private
{
    Offscreen* anchor;
    State* state;
    MapMailbox* mailboxes;
    uint thread, width, height, captures;
    uint unmaps; // successful mapped readouts released
    bool closed;
    bool fault_next_map; // test-only seam; production never sets it
}
struct PixelBackend @private {w::WGPUBackendType backend;InstanceFactory factory;bool disable_subpixel;uint non_sampler_bindings,descriptor_state_budget;}
fn void mapped_pixels(w::WGPUMapAsyncStatus status,w::WGPUStringView message,void* data,void* unused) @private
{
    MapMailbox* mailbox=data;
    (void)mailbox.result.add(status == w::MAP_ASYNC_STATUS_SUCCESS ? 1 : 2);
}
fn void? Offscreen.validate(&self)
{
    if (self.anchor != self || self.closed || !self.state) return INVALID_SCENE~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn void? Offscreen.open(&self,uint width,uint height)
{open_offscreen_backend(self,width,height)!;}
fn void? open_offscreen_backend(Offscreen* self,uint width,uint height,PixelBackend selected={}) @private
{open_offscreen_device(self,width,height,selected,false)!;}
fn void? open_offscreen_device(Offscreen* self,uint width,uint height,PixelBackend selected,bool share_device) @private
{
    if (self.anchor || !width || !height || width>512 || height>512) return INVALID_SCENE~;
    self.anchor=self; self.thread=platform::thread_id(); self.width=width; self.height=height;
    self.state=mem::new(State); self.state.thread=self.thread;self.state.force_no_subpixel=selected.disable_subpixel;
    self.state.non_sampler_bindings=selected.non_sampler_bindings;self.state.descriptor_state_budget=selected.descriptor_state_budget;
    defer catch { destroy(self.state); self.state=null; self.closed=true; }
    if(!share_device || !reuse_offscreen_device(self.state,selected.backend,selected.factory)!)
    {
        new_device_context(self.state,selected.backend,selected.factory)!;
        initialize_device(self.state,selected.backend)!;
    }
    w::WGPUAdapterInfo info=w::init_adapter_info();
    if (w::wgpuAdapterGetInfo(self.state.adapter,&info) != w::STATUS_SUCCESS) return INITIALIZATION_FAILED~;
    defer w::wgpuAdapterInfoFreeMembers(info);
    if(selected.backend!=w::BACKEND_TYPE_UNDEFINED && info.backendType!=selected.backend)return INITIALIZATION_FAILED~;
    if (info.device.length>4096 || info.description.length>4096) return INITIALIZATION_FAILED~;
    String device=info.device.data ? (String)info.device.data[:(sz)info.device.length] : "";
    String description=info.description.data ? (String)info.description.data[:(sz)info.description.length] : "";
    io::printfn("Offscreen adapter %s / %s, backend enum %d",device,description,(uint)info.backendType);
    self.state.config.format=w::TEXTURE_FORMAT_RGBA8_UNORM_SRGB;
    create_pipeline(self.state)!;
    if(share_device)publish_device_context(self.state.context);
}
fn bool? Offscreen.supports_subpixel(&self) {self.validate()!;return self.state.subpixel_enabled;}
fn void? Offscreen.close(&self)
{
    if (self.anchor != self) return INVALID_SCENE~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    if (self.closed) return;
    self.closed=true;
    // Retire every possible foreign callback before freeing its stable userdata.
    destroy(self.state); self.state=null;
    while (self.mailboxes)
    {
        MapMailbox* next=self.mailboxes.next;
        mem::free(self.mailboxes); self.mailboxes=next;
    }
}
// sRGB attachment bytes: RGB contains encoded premultiplied linear color when
// the clear alpha is zero. This is deliberately not a straight-alpha PNG API.
fn void? Offscreen.capture_background(&self,platform::windowing::BackgroundAppearance appearance,Quad[] quads,char[] output,char[] pixels={},char[] image_pixels={},image::Page[] image_pages={})
{self.capture(quads,output,pixels,image_pixels,appearance.clear_color()!,image_pages)!;}
fn void? Offscreen.capture(&self,Quad[] quads,char[] output,char[] pixels={},char[] image_pixels={},color::Linear clear={0,0,0,1},image::Page[] image_pages={})
{
    self.validate()!;
    if (output.len != (sz)self.width*self.height*4 || !clear.bounded() || self.captures==64) return INVALID_SCENE~;
    validate_scene(quads,pixels,image_pixels,image_pages)!;
    State* state=self.state;
    validate_subpixel_support(state,quads)!;
    // Earlier device errors are recorded, never latched; this capture proceeds.
    (void)take_uncaptured_errors(state);
    if (state.context.lost.load()) return RENDER_FAILED~;
    prepare_image_pages(state,image_pages)!;
    push_error_scopes(state);
    fault captured=@catch(capture_scoped(self,state,quads,output,pixels,image_pixels,clear,image_pages));
    uint failures=pop_error_scopes(state);
    w::wgpuInstanceProcessEvents(state.instance);
    (void)take_uncaptured_errors(state); // may include peer errors; recorded only
    if (failures || state.context.lost.load()) return RENDER_FAILED~;
    if (captured) return captured~;
}
fn void? capture_scoped(Offscreen* self,State* state,Quad[] quads,char[] output,char[] pixels,char[] image_pixels,color::Linear clear,image::Page[] image_pages) @private
{
    Frame frame;
    defer close_frame(&frame);
    w::WGPUTextureDescriptor target=w::init_texture_descriptor();
    target.size={self.width,self.height,1}; target.dimension=w::TEXTURE_DIMENSION_2_D;
    target.format=state.config.format;
    target.usage=w::TEXTURE_USAGE_RENDER_ATTACHMENT | w::TEXTURE_USAGE_COPY_SRC;
    frame.texture=w::wgpuDeviceCreateTexture(state.device,&target);
    if (!frame.texture) return RENDER_FAILED~;
    uint pitch=(self.width*4+255)/256*256;
    usz bytes=(usz)pitch*self.height;
    w::WGPUBufferDescriptor descriptor=w::init_buffer_descriptor();
    descriptor.size=bytes; descriptor.usage=w::BUFFER_USAGE_MAP_READ | w::BUFFER_USAGE_COPY_DST;
    w::WGPUBuffer buffer=w::wgpuDeviceCreateBuffer(state.device,&descriptor);
    if (!buffer) return RENDER_FAILED~;
    defer w::wgpuBufferRelease(buffer);
    upload_scene(state,self.width,self.height,quads,pixels,image_pixels,image_pages);
    encode_pass(state,&frame,quads,clear)!;
    w::WGPUTexelCopyTextureInfo source=w::init_texel_copy_texture_info(); source.texture=frame.texture;
    w::WGPUTexelCopyBufferInfo destination=w::init_texel_copy_buffer_info(); destination.buffer=buffer;
    destination.layout.bytesPerRow=pitch; destination.layout.rowsPerImage=self.height;
    w::WGPUExtent3D extent={self.width,self.height,1};
    w::wgpuCommandEncoderCopyTextureToBuffer(frame.encoder,&source,&destination,&extent);
    submit_frame(state,&frame)!;
    MapMailbox* mailbox=mem::new(MapMailbox);
    mailbox.next=self.mailboxes; self.mailboxes=mailbox; self.captures++;
    w::WGPUBufferMapCallbackInfo callback=w::init_buffer_map_callback_info();
    callback.mode=w::CALLBACK_MODE_ALLOW_PROCESS_EVENTS;
    callback.callback=&mapped_pixels; callback.userdata1=mailbox;
    // Test seam: a misaligned offset is a real MapAsync validation failure.
    usz map_offset=self.fault_next_map ? 4 : 0;
    self.fault_next_map=false;
    (void)w::wgpuBufferMapAsync(buffer,w::MAP_MODE_READ,map_offset,bytes-map_offset,callback);
    // Pinned native implementation drives mapping callbacks with device_poll;
    // its Future is NULL_FUTURE. InstanceWaitAny is an aborting stub, never used.
    (void)w::wgpuDevicePoll(state.device,1,null);
    w::wgpuInstanceProcessEvents(state.instance);
    // Unmap only a successful mapping; a failed or pending map was never mapped.
    if (mailbox.result.load() != 1) return RENDER_FAILED~;
    defer {w::wgpuBufferUnmap(buffer);self.unmaps++;}
    char* mapped=w::wgpuBufferGetConstMappedRange(buffer,0,bytes);
    if (!mapped) return RENDER_FAILED~;
    for (uint y=0;y<self.height;y++)
    {
        for (uint x=0;x<self.width*4;x++) output[y*self.width*4+x]=mapped[y*pitch+x];
    }
}
