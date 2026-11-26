module gpu;
alias w = module wgpu::raw;
alias win = module platform::window;
import wgpu::raw @public, platform::window @public, gpu::surface @public, platform;
import ownership::lease @public;
import platform::wake @public;
import platform::windowing;
import accessibility,gpui::desktop,platform::preferences @public;
import std::atomic, std::io, std::math, libc, input, text, render::color, image;
import gpu::backend @public;

const char[*] SUBPIXEL_SHADER = $embed("shaders/subpixel.wgsl");
const char[*] SHADER = $embed("shaders/quad.wgsl");
fn w::WGPUCompositeAlphaMode? surface_alpha(w::WGPUCompositeAlphaMode[] modes) @private
{if(!modes.len)return INITIALIZATION_FAILED~;foreach(mode:modes)if(mode==w::COMPOSITE_ALPHA_MODE_PREMULTIPLIED)return mode;return modes[0];}
fn w::WGPUTextureFormat? srgb_surface(w::WGPUTextureFormat[] formats) @private
{
    foreach (format : formats)
    {
        if (format == w::TEXTURE_FORMAT_BGRA8_UNORM_SRGB || format == w::TEXTURE_FORMAT_RGBA8_UNORM_SRGB) return format;
    }
    return INITIALIZATION_FAILED~;
}

// State owns only its window resources and one explicit device-context reference.
// Persistent foreign callback userdata belongs to that shared context.
struct State @private
{
    win::Window window;
    uint thread;
    DeviceContext* context;
    w::WGPUInstance instance;
    w::WGPUSurface surface;
    w::WGPUAdapter adapter;
    w::WGPUDevice device;
    w::WGPUQueue queue;
    w::WGPURenderPipeline pipeline, subpixel_pipeline;
    bool subpixel_enabled, force_no_subpixel;
    uint non_sampler_bindings; // test seam: 0 = engine bound (descriptor_budget.c3)
    uint descriptor_state_budget; // test seam: 0 = DESCRIPTOR_STATE_BUDGET States per device
    w::WGPUBuffer buffer;
    w::WGPUTexture atlas;
    w::WGPUTextureView atlas_view;
    w::WGPUTexture image_atlas;
    w::WGPUTextureView image_view, coverage_view;
    w::WGPUBindGroup atlas_group;
    w::WGPUBindGroupLayout atlas_layout;
    ExtraImagePage[image::EXTRA_PAGE_LIMIT] extra_images;
    w::WGPUSurfaceConfiguration config;
    bool configured,modal_polling;platform::preferences::FrameBinding frame_preferences;
    windowing::BackgroundStatus background;
    uint retries; // consecutive failed frames; reset by a presented frame
    uint error_baseline; // shared context.errors value already recorded here
    RendererDiagnostics diagnostics;
    // Test-only fault seams; null in production. Replaced by recovery.
    FrameObserver frame_observer;
    AcquireObserver acquire_observer;
    FrameObserver page_observer; // called inside image-page construction scopes
    bool adapter_callback_seen;
    bool device_callback_seen;
    input::Size input;
    // CPU upload conversion scratch grows only with the admitted scene's high
    // water count. Owning slice: whole-State recovery takes it by copy+clear.
    Quad[] staging;
}
alias FrameObserver @private = fn void(State* state, w::WGPUCommandEncoder encoder);
alias AcquireObserver @private = fn w::WGPUSurfaceGetCurrentTextureStatus(State* state, w::WGPUSurfaceGetCurrentTextureStatus status);
struct Renderer { State* state; }
alias RendererRegistry = lease::Registry{Renderer};
alias RendererOwner = lease::Owner{Renderer};

struct Frame @private
{
    w::WGPUTexture texture;
    w::WGPUTextureView view;
    w::WGPUCommandEncoder encoder;
    w::WGPURenderPassEncoder pass;
    w::WGPUCommandBuffer commands;
    bool pass_open;
}

fn void close_frame(Frame* frame) @private
{
    if (frame.commands) w::wgpuCommandBufferRelease(frame.commands);
    if (frame.pass)
    {
        if (frame.pass_open) w::wgpuRenderPassEncoderEnd(frame.pass);
        w::wgpuRenderPassEncoderRelease(frame.pass);
    }
    if (frame.encoder) w::wgpuCommandEncoderRelease(frame.encoder);
    if (frame.view) w::wgpuTextureViewRelease(frame.view);
    if (frame.texture) w::wgpuTextureRelease(frame.texture);
    *frame = {};
}

fn void destroy(State* state) @private
{
    if (!state) return;
    // Explicit main-thread precondition; this is not cross-thread smart ownership.
    if (platform::thread_id() != state.thread) libc::abort();
    if (state.device) (void)w::wgpuDevicePoll(state.device, 1, null);
    if (state.buffer) w::wgpuBufferRelease(state.buffer);
    if (state.pipeline) w::wgpuRenderPipelineRelease(state.pipeline);
    if (state.subpixel_pipeline) w::wgpuRenderPipelineRelease(state.subpixel_pipeline);
    foreach (&page : state.extra_images) close_image_page(page);
    if (state.atlas_group) w::wgpuBindGroupRelease(state.atlas_group);
    if (state.atlas_layout) w::wgpuBindGroupLayoutRelease(state.atlas_layout);
    if (state.coverage_view) w::wgpuTextureViewRelease(state.coverage_view);
    if (state.image_view) w::wgpuTextureViewRelease(state.image_view);
    if (state.image_atlas) w::wgpuTextureRelease(state.image_atlas);
    if (state.atlas_view) w::wgpuTextureViewRelease(state.atlas_view);
    if (state.atlas) w::wgpuTextureRelease(state.atlas);
    if (state.surface)
    {
        if (state.configured) w::wgpuSurfaceUnconfigure(state.surface);
        w::wgpuSurfaceRelease(state.surface);
    }
    release_device_context(state.context);
    win::close(&state.window);
    mem::free(state.staging);
    mem::free(state);
}

fn void Renderer.dispose(&self) { destroy(self.state); self.state = null; }

fn State*? state_for(RendererOwner owner) @private
{
    Renderer renderer = lease::inspect{Renderer}(owner)!;
    if (!renderer.state) return INITIALIZATION_FAILED~;
    if (platform::thread_id() != renderer.state.thread) return WRONG_THREAD~;
    return renderer.state;
}

fn w::WGPUStringView string_view(String text) @private => { text.ptr, (usz)text.len };

fn void adapter_ready(w::WGPURequestAdapterStatus status, w::WGPUAdapter adapter,
                      w::WGPUStringView message, void* data, void* unused) @private
{
    State* state = data;
    state.adapter_callback_seen = true;
    if (status == w::REQUEST_ADAPTER_STATUS_SUCCESS)
    {
        state.adapter = adapter;
        state.context.adapter=adapter;
        return;
    }
    io::eprintfn("Adapter request failed: %d", (uint)status);
}

fn void device_ready(w::WGPURequestDeviceStatus status, w::WGPUDevice device,
                     w::WGPUStringView message, void* data, void* unused) @private
{
    State* state = data;
    state.device_callback_seen = true;
    if (status == w::REQUEST_DEVICE_STATUS_SUCCESS)
    {
        state.device = device;
        state.context.device=device;
        return;
    }
    io::eprintfn("Device request failed: %d", (uint)status);
}

fn void gpu_error(w::WGPUDevice* device, w::WGPUErrorType type, w::WGPUStringView message,
                  void* data, void* unused) @private
{
    DeviceContext* context = data;
    // May run on a backend thread. Never re-enter wgpu here.
    (void)context.errors.add(1);
}

fn void device_lost(w::WGPUDevice* device, w::WGPUDeviceLostReason reason, w::WGPUStringView message,
                    void* data, void* unused) @private
{
    DeviceContext* context = data;
    (void)context.lost.add(1);
    (void)context.errors.add(1);
}

fn void? create_pipeline(State* state) @private
{
    w::WGPUShaderSourceWGSL source = w::init_shader_source_wgsl();
    source.code = string_view((String)SHADER);
    w::WGPUShaderModuleDescriptor shader_desc = w::init_shader_module_descriptor();
    shader_desc.nextInChain = &source.chain;
    w::WGPUShaderModule shader = w::wgpuDeviceCreateShaderModule(state.device, &shader_desc);
    if (!shader) return INITIALIZATION_FAILED~;
    defer w::wgpuShaderModuleRelease(shader);

    w::WGPUVertexAttribute[8] attributes;
    foreach (index, &attribute : attributes)
    {
        *attribute = w::init_vertex_attribute();
        attribute.format = w::VERTEX_FORMAT_FLOAT32X4;
        attribute.offset = (ulong)index * 16;
        attribute.shaderLocation = (uint)index;
    }
    w::WGPUVertexBufferLayout layout = w::init_vertex_buffer_layout();
    layout.arrayStride = Quad::size;
    layout.stepMode = w::VERTEX_STEP_MODE_INSTANCE;
    layout.attributeCount = 8;
    layout.attributes = &attributes[0];
    w::WGPUBlendState blend = w::init_blend_state();
    blend.color.srcFactor = w::BLEND_FACTOR_SRC_ALPHA;
    blend.color.dstFactor = w::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
    blend.alpha.srcFactor = w::BLEND_FACTOR_ONE;
    blend.alpha.dstFactor = w::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
    w::WGPUColorTargetState target = w::init_color_target_state();
    target.format = state.config.format;
    target.blend = &blend;
    w::WGPUFragmentState fragment = w::init_fragment_state();
    fragment.module_ = shader;
    fragment.entryPoint = string_view("fs");
    fragment.targetCount = 1;
    fragment.targets = &target;
    w::WGPURenderPipelineDescriptor desc = w::init_render_pipeline_descriptor();
    desc.vertex.module_ = shader;
    desc.vertex.entryPoint = string_view("vs");
    desc.vertex.bufferCount = 1;
    desc.vertex.buffers = &layout;
    desc.fragment = &fragment;

    w::WGPUTextureDescriptor texture_desc = w::init_texture_descriptor();
    texture_desc.size = {text::WIDTH, text::HEIGHT, 1};
    texture_desc.dimension = w::TEXTURE_DIMENSION_2_D;
    texture_desc.format = w::TEXTURE_FORMAT_R8_UNORM;
    texture_desc.usage = w::TEXTURE_USAGE_TEXTURE_BINDING | w::TEXTURE_USAGE_COPY_DST;
    state.atlas = w::wgpuDeviceCreateTexture(state.device, &texture_desc);
    if (!state.atlas) return INITIALIZATION_FAILED~;
    state.atlas_view = w::wgpuTextureCreateView(state.atlas, null);
    if (!state.atlas_view) return INITIALIZATION_FAILED~;
    texture_desc.size = {image::WIDTH, image::HEIGHT, 1};
    texture_desc.format = w::TEXTURE_FORMAT_RGBA8_UNORM_SRGB;
    w::WGPUTextureFormat linear_format=w::TEXTURE_FORMAT_RGBA8_UNORM;
    texture_desc.viewFormatCount=1; texture_desc.viewFormats=&linear_format;
    state.image_atlas = w::wgpuDeviceCreateTexture(state.device, &texture_desc);
    if (!state.image_atlas) return INITIALIZATION_FAILED~;
    state.image_view = w::wgpuTextureCreateView(state.image_atlas, null);
    if (!state.image_view) return INITIALIZATION_FAILED~;
    w::WGPUTextureViewDescriptor coverage_desc=w::init_texture_view_descriptor();
    coverage_desc.format=w::TEXTURE_FORMAT_RGBA8_UNORM;
    state.coverage_view=w::wgpuTextureCreateView(state.image_atlas,&coverage_desc);
    if (!state.coverage_view) return INITIALIZATION_FAILED~;
    w::WGPUBindGroupLayoutEntry[DESCRIPTORS_PER_GROUP] entries;
    foreach (index, &entry : entries)
    {
        *entry = w::init_bind_group_layout_entry();
        entry.binding = (uint)index;
        entry.visibility = w::SHADER_STAGE_FRAGMENT;
        entry.texture.sampleType = w::TEXTURE_SAMPLE_TYPE_FLOAT;
        entry.texture.viewDimension = w::TEXTURE_VIEW_DIMENSION_2_D;
    }
    w::WGPUBindGroupLayoutDescriptor group_desc = w::init_bind_group_layout_descriptor();
    group_desc.entryCount = DESCRIPTORS_PER_GROUP; group_desc.entries = &entries[0];
    w::WGPUBindGroupLayout group = w::wgpuDeviceCreateBindGroupLayout(state.device, &group_desc);
    if (!group) return INITIALIZATION_FAILED~;
    state.atlas_layout=group;
    w::WGPUPipelineLayoutDescriptor pipeline_layout_desc = w::init_pipeline_layout_descriptor();
    pipeline_layout_desc.bindGroupLayoutCount = 1;
    pipeline_layout_desc.bindGroupLayouts = &group;
    w::WGPUPipelineLayout pipeline_layout = w::wgpuDeviceCreatePipelineLayout(state.device, &pipeline_layout_desc);
    if (!pipeline_layout) return INITIALIZATION_FAILED~;
    defer w::wgpuPipelineLayoutRelease(pipeline_layout);
    desc.layout = pipeline_layout;
    w::WGPUBindGroupEntry[DESCRIPTORS_PER_GROUP] bindings;
    foreach (index, &binding : bindings)
    {
        *binding = w::init_bind_group_entry();
        binding.binding = (uint)index;
        binding.textureView = index==2 ? state.coverage_view : (index ? state.image_view : state.atlas_view);
    }
    w::WGPUBindGroupDescriptor binding_desc = w::init_bind_group_descriptor();
    binding_desc.layout = group; binding_desc.entryCount = DESCRIPTORS_PER_GROUP; binding_desc.entries = &bindings[0];
    state.atlas_group = w::wgpuDeviceCreateBindGroup(state.device, &binding_desc);
    if (!state.atlas_group) return INITIALIZATION_FAILED~;
    state.pipeline = w::wgpuDeviceCreateRenderPipeline(state.device, &desc);
    if (!state.pipeline || state.context.errors.load()) return INITIALIZATION_FAILED~;
    if (state.subpixel_enabled)
    {
        // Separate shader: unsupported devices never parse dual-source WGSL.
        source.code=string_view((String)SUBPIXEL_SHADER);
        w::WGPUShaderModule subpixel_shader=w::wgpuDeviceCreateShaderModule(state.device,&shader_desc);
        if (!subpixel_shader) return INITIALIZATION_FAILED~;
        defer w::wgpuShaderModuleRelease(subpixel_shader);
        desc.vertex.module_=subpixel_shader; fragment.module_=subpixel_shader;
        blend.color.srcFactor=w::BLEND_FACTOR_SRC1;
        blend.color.dstFactor=w::BLEND_FACTOR_ONE_MINUS_SRC1;
        target.writeMask=w::COLOR_WRITE_MASK_RED | w::COLOR_WRITE_MASK_GREEN | w::COLOR_WRITE_MASK_BLUE;
        state.subpixel_pipeline=w::wgpuDeviceCreateRenderPipeline(state.device,&desc);
        if (!state.subpixel_pipeline || state.context.errors.load()) return INITIALIZATION_FAILED~;
    }

    w::WGPUBufferDescriptor buffer = w::init_buffer_descriptor();
    buffer.usage = w::BUFFER_USAGE_VERTEX | w::BUFFER_USAGE_COPY_DST;
    buffer.size = Quad::size * QUAD_CAPACITY;
    state.buffer = w::wgpuDeviceCreateBuffer(state.device, &buffer);
    if (!state.buffer || state.context.errors.load()) return INITIALIZATION_FAILED~;
}

alias InitObserver @private=fn void?(String stage);
alias InstanceFactory @private=fn w::WGPUInstance();
fn void? observe_init(InitObserver observer,String name) @private{if(observer)observer(name)!;}
fn void? initialize_device(State* state,w::WGPUBackendType backend=w::BACKEND_TYPE_UNDEFINED,InitObserver observer=null) @private
{
    w::WGPURequestAdapterOptions options = w::init_request_adapter_options();
    options.compatibleSurface = state.surface;
    options.backendType=backend;
    w::WGPURequestAdapterCallbackInfo adapter_cb = w::init_request_adapter_callback_info();
    adapter_cb.mode = w::CALLBACK_MODE_ALLOW_PROCESS_EVENTS;
    adapter_cb.callback = &adapter_ready;
    adapter_cb.userdata1 = state;
    // Pinned source invokes these callbacks before returning NULL_FUTURE.
    // WaitAny is an aborting stub in this release and is deliberately not bound.
    (void)w::wgpuInstanceRequestAdapter(state.instance, &options, adapter_cb);
    if (!state.adapter_callback_seen || !state.adapter) return INITIALIZATION_FAILED~;
    observe_init(observer,"adapter_selected")!;

    w::WGPUDeviceDescriptor device = w::init_device_descriptor();
    w::WGPUFeatureName dual_source=w::FEATURE_NAME_DUAL_SOURCE_BLENDING;
    state.subpixel_enabled=!state.force_no_subpixel && w::wgpuAdapterHasFeature(state.adapter,dual_source)!=0;
    if (state.subpixel_enabled) { device.requiredFeatureCount=1; device.requiredFeatures=&dual_source; }
    w::WGPULimits limits; w::WGPUNativeLimits native_limits;
    device.requiredLimits = required_limits(&limits, &native_limits, state.non_sampler_bindings);
    device.uncapturedErrorCallbackInfo.callback = &gpu_error;
    device.uncapturedErrorCallbackInfo.userdata1 = state.context;
    device.deviceLostCallbackInfo.callback = &device_lost;
    device.deviceLostCallbackInfo.mode = w::CALLBACK_MODE_ALLOW_PROCESS_EVENTS;
    device.deviceLostCallbackInfo.userdata1 = state.context;
    w::WGPURequestDeviceCallbackInfo device_cb = w::init_request_device_callback_info();
    device_cb.mode = w::CALLBACK_MODE_ALLOW_PROCESS_EVENTS;
    device_cb.callback = &device_ready;
    device_cb.userdata1 = state;
    (void)w::wgpuAdapterRequestDevice(state.adapter, &device, device_cb);
    if (!state.device_callback_seen || !state.device) return INITIALIZATION_FAILED~;
    state.queue = w::wgpuDeviceGetQueue(state.device);
    if (!state.queue) return INITIALIZATION_FAILED~;
    state.context.queue=state.queue;state.context.subpixel_enabled=state.subpixel_enabled;
    observe_init(observer,"device_created")!;

}

fn void? initialize(State* state, windowing::Options options,w::WGPUBackendType backend=w::BACKEND_TYPE_UNDEFINED,InstanceFactory factory=null,InitObserver observer=null,bool share_device=true) @private
{
    state.window = win::open_options(options)!;
    observe_init(observer,"native_window_created")!;
    windowing::State window=win::query(state.window)!;
    uint width=window.bounds.width; uint height=window.bounds.height;
    state.input={width,height};
    initialize_window_gpu(state,width,height,backend,factory,observer,share_device)!;
    io::printn("C3 wgpu-native ready: generated ABI, device, sRGB surface and instanced quad pipeline");
}
fn void? initialize_window_gpu(State* state,uint width,uint height,w::WGPUBackendType backend,InstanceFactory factory,InitObserver observer,bool share_device) @private
{
    if(share_device && reuse_window_device(state,backend,factory)!)
    {
        // This enclosing stage includes surface creation and compatibility
        // validation; it does not claim a new adapter/device was allocated.
        observe_init(observer,"shared_device_attached")!;
    }
    else
    {
        new_device_context(state,backend,factory)!;
        observe_init(observer,"instance_created")!;
        state.surface = surface::create(state.instance, state.window)!;
        observe_init(observer,"surface_created")!;
        initialize_device(state,backend,observer)!;
    }

    w::WGPUSurfaceCapabilities caps = w::init_surface_capabilities();
    defer w::wgpuSurfaceCapabilitiesFreeMembers(caps);
    if (w::wgpuSurfaceGetCapabilities(state.surface, state.adapter, &caps) != w::STATUS_SUCCESS)
    {
        return INITIALIZATION_FAILED~;
    }
    if (!caps.formatCount || caps.formatCount > 256 || !caps.formats || !caps.alphaModeCount || !caps.alphaModes) return INITIALIZATION_FAILED~;
    state.config = w::init_surface_configuration();
    state.config.device = state.device;
    state.config.format = srgb_surface(caps.formats[:(sz)caps.formatCount])!;
    state.config.alphaMode = surface_alpha(caps.alphaModes[:(sz)caps.alphaModeCount])!;
    state.background=win::background_appearance(state.window)!;
    state.background.surface=state.config.alphaMode==w::COMPOSITE_ALPHA_MODE_PREMULTIPLIED?windowing::SurfaceTransparency.PREMULTIPLIED:windowing::SurfaceTransparency.UNSUPPORTED;
    state.config.width = width;
    state.config.height = height;
    state.config.presentMode = w::PRESENT_MODE_FIFO;
    w::wgpuSurfaceConfigure(state.surface, &state.config);
    state.configured = true;
    observe_init(observer,"surface_configured")!;
    create_pipeline(state)!;
    observe_init(observer,"pipeline_created")!;
    state.error_baseline=state.context.errors.load();
    if(share_device)publish_device_context(state.context);
}

fn RendererOwner? open(RendererRegistry* registry, uint width = 960, uint height = 640) @nodiscard
    => open_named(registry,"Ptah | direct C3 wgpu | ESC to close",width,height);
fn RendererOwner? open_named(RendererRegistry* registry, String title, uint width = 960, uint height = 640) @nodiscard
    => open_with_options(registry,windowing::options(title,width,height)!);
fn RendererOwner? open_with_options(RendererRegistry* registry,windowing::Options options,BackendPreference preference=BackendPreference.AUTO) @nodiscard
    => open_preferred_with_options(registry,options,preference);
fn RendererOwner? open_preferred_with_options(RendererRegistry* registry,windowing::Options options,BackendPreference preference,InitObserver observer=null,InitObserver preferred_observer=null,bool share_device=true) @private
{
    options=options.canonical()!;
    if(preference==BackendPreference.AUTO)return open_backend_with_options(registry,options,w::BACKEND_TYPE_UNDEFINED,null,observer,share_device);
    if(preference!=BackendPreference.WINDOWS_D3D12_FIRST)return INVALID_SCENE~;
    RendererOwner? preferred=open_backend_with_options(registry,options,w::BACKEND_TYPE_D3_D12,&backend::preferred_instance,preferred_observer?preferred_observer:observer,share_device);
    if(catch error=preferred)
    {
        // Retry only GPU construction failures. Invalid window options, native
        // window failures, ownership admission and observer faults propagate.
        if(error!=INITIALIZATION_FAILED && error!=surface::SURFACE_FAILED)return error~;
        // The failed opener's defer-catch has retired its entire State/window.
        // Auto opens a fresh State/window under ordinary instance policy. It
        // may share a healthy ordinary context, never the failed restricted one.
        observe_init(observer,"preferred_attempt_released")!;
        return open_backend_with_options(registry,options,w::BACKEND_TYPE_UNDEFINED,null,observer,share_device);
    }
    return preferred;
}
// Private diagnostic selection; public opening retains automatic selection.
fn RendererOwner? open_backend_with_options(RendererRegistry* registry,windowing::Options options,w::WGPUBackendType backend,InstanceFactory factory=null,InitObserver observer=null,bool share_device=true) @private
{
    options=options.canonical()!;
    State* state = mem::new(State);
    state.thread = platform::thread_id();
    defer catch destroy(state);
    initialize(state,options,backend,factory,observer,share_device)!;
    return registry.new({state});
}
// Checked policy: per-channel text requires enabled hardware support and an opaque window.
fn bool? supports_subpixel(RendererOwner owner)
{
    State* state=state_for(owner)!;
    return state.subpixel_enabled && background_appearance(owner)!.requested==windowing::BackgroundAppearance.OPAQUE;
}
fn void? validate_subpixel_support(State* state,Quad[] quads,bool opaque=true) @private
{
    foreach (quad:quads) if (quad.image_mode==7 && (!state.subpixel_enabled || !opaque)) return INVALID_SCENE~;
}
fn windowing::State? window_state(RendererOwner owner) => win::query(state_for(owner)!.window);
fn windowing::WindowBounds? window_bounds(RendererOwner owner) => win::window_bounds(state_for(owner)!.window);
fn accessibility::ProviderStatus? install_accessibility(RendererOwner owner) => win::install_accessibility(state_for(owner)!.window);
fn accessibility::ProviderStatus? publish_accessibility(RendererOwner owner,accessibility::Snapshot* snapshot) => win::publish_accessibility(state_for(owner)!.window,snapshot);
fn accessibility::ProviderStatus? accessibility_status(RendererOwner owner) => win::accessibility_status(state_for(owner)!.window);
fn void? clear_accessibility(RendererOwner owner) => win::clear_accessibility(state_for(owner)!.window);
fn uint? drain_accessibility_actions(RendererOwner owner,accessibility::ActionRequest[] output) => win::drain_accessibility_actions(state_for(owner)!.window,output);
fn void? set_cursor(RendererOwner owner,windowing::CursorStyle style) => win::set_cursor(state_for(owner)!.window,style);
fn windowing::CursorStyle? cursor_style(RendererOwner owner) => win::cursor_style(state_for(owner)!.window);
fn void? window_command(RendererOwner owner,windowing::Command command) => win::command(state_for(owner)!.window,command);
fn void? set_window_title(RendererOwner owner,String title) => win::set_title(state_for(owner)!.window,title);
fn void? resize_window(RendererOwner owner,uint width,uint height) => win::resize(state_for(owner)!.window,width,height);
fn void? decide_window_close(RendererOwner owner,windowing::CloseRequest request,bool accept) => win::decide_close(state_for(owner)!.window,request,accept);

fn bool? poll(RendererOwner owner, Input* input, bool wait = true, uint timeout_ms = uint::max) @nodiscard
{
    State* state = state_for(owner)!;
    if (!input) return INVALID_SCENE~;
    if(state.modal_polling)return gpui::desktop::MODAL_BUSY~;
    bool alive = win::poll(state.window, input, wait, timeout_ms)!;
    state.input = input.size;mark_preferences(state,input);
    return alive;
}
fn void? key_decision(RendererOwner owner, input::KeyTicket ticket, bool consumed)
{
    State* state = state_for(owner)!;
    win::key_decision(state.window, ticket, consumed)!;
}
fn bool? poll_signal(RendererOwner owner, Input* input, bool wait, uint timeout_ms, wake::Signal signal) @private
{
    State* state = state_for(owner)!;
    if (!input) return INVALID_SCENE~;
    if(state.modal_polling)return gpui::desktop::MODAL_BUSY~;
    bool alive = win::poll_signal(state.window, input, wait, timeout_ms, signal)!;
    state.input = input.size;mark_preferences(state,input); return alive;
}

// Shared production path for surface drawing and explicit offscreen diagnostics.
// Caller validates scene and nonzero dimensions before any native upload.
fn void stage_scene(State* state,uint width,uint height,Quad[] quads) @private
{
    if (quads.len > state.staging.len)
    {
        sz capacity=state.staging.len ? state.staging.len : 64;
        while (capacity<quads.len) capacity*=2;
        // Validation admits at most QUAD_CAPACITY quads. Allocate before
        // retiring old storage; every live entry below is overwritten, so no
        // previous scratch bytes need copying during growth.
        Quad[] replacement=mem::new_array(Quad,capacity);
        mem::free(state.staging); state.staging=replacement;
    }
    foreach (index, quad : quads)
    {
        state.staging[index] = quad;
        state.staging[index].x = quad.x * 2.0f / (float)width - 1.0f;
        state.staging[index].y = 1.0f - quad.y * 2.0f / (float)height;
        state.staging[index].width = quad.width * 2.0f / (float)width;
        state.staging[index].height = -quad.height * 2.0f / (float)height;
        if(quad.paint_mode==3 || quad.paint_mode==5)
        {
            // Actual affine vertices use the same clip conversion as rect;
            // corner4 remains the unchanged client-pixel fragment clip.
            state.staging[index].shape_x=quad.shape_x*2.0f/(float)width-1;
            state.staging[index].shape_y=1-quad.shape_y*2.0f/(float)height;
            state.staging[index].shape_width=quad.shape_width*2.0f/(float)width;
            state.staging[index].shape_height=-quad.shape_height*2.0f/(float)height;
            state.staging[index].radius=quad.radius*2.0f/(float)width;
            state.staging[index].stroke=-quad.stroke*2.0f/(float)height;
        }
    }
}
fn void upload_scene(State* state,uint width,uint height,Quad[] quads,char[] pixels,char[] image_pixels,image::Page[] image_pages={}) @private
{
    w::WGPUTexelCopyTextureInfo destination = w::init_texel_copy_texture_info();
    destination.texture = state.atlas;
    w::WGPUTexelCopyBufferLayout copy_layout = w::init_texel_copy_buffer_layout();
    copy_layout.bytesPerRow = pixels.len ? text::WIDTH : 1;
    copy_layout.rowsPerImage = pixels.len ? text::HEIGHT : 1;
    w::WGPUExtent3D copy_size = {pixels.len ? text::WIDTH : 1, pixels.len ? text::HEIGHT : 1, 1};
    char white = 255;
    w::wgpuQueueWriteTexture(state.queue, &destination, pixels.len ? pixels.ptr : &white,
        pixels.len ? (usz)pixels.len : 1, &copy_layout, &copy_size);
    destination.texture = state.image_atlas;
    copy_layout.bytesPerRow = image_pixels.len ? image::WIDTH * image::CHANNELS : image::CHANNELS;
    copy_layout.rowsPerImage = image_pixels.len ? image::HEIGHT : 1;
    copy_size = {image_pixels.len ? image::WIDTH : 1, image_pixels.len ? image::HEIGHT : 1, 1};
    char[4] white_rgba = {255, 255, 255, 255};
    w::wgpuQueueWriteTexture(state.queue, &destination, image_pixels.len ? image_pixels.ptr : &white_rgba[0],
        image_pixels.len ? (usz)image_pixels.len : 4, &copy_layout, &copy_size);
    upload_image_pages(state,image_pages);
    stage_scene(state,width,height,quads);
    if (quads.len) w::wgpuQueueWriteBuffer(state.queue, state.buffer, 0, &state.staging[0], (usz)quads.len * Quad::size);
}
fn void? encode_pass(State* state,Frame* frame,Quad[] quads,render::color::Linear background) @private
{
    frame.view = w::wgpuTextureCreateView(frame.texture, null);
    if (!frame.view) return RENDER_FAILED~;
    frame.encoder = w::wgpuDeviceCreateCommandEncoder(state.device, null);
    if (!frame.encoder) return RENDER_FAILED~;
    w::WGPURenderPassColorAttachment color = w::init_render_pass_color_attachment();
    color.view = frame.view;
    color.loadOp = w::LOAD_OP_CLEAR;
    color.storeOp = w::STORE_OP_STORE;
    color.clearValue = {background.r, background.g, background.b, background.a};
    w::WGPURenderPassDescriptor pass = w::init_render_pass_descriptor();
    pass.colorAttachmentCount = 1;
    pass.colorAttachments = &color;
    frame.pass = w::wgpuCommandEncoderBeginRenderPass(frame.encoder, &pass);
    if (!frame.pass) return RENDER_FAILED~;
    frame.pass_open = true;
    w::wgpuRenderPassEncoderSetPipeline(frame.pass, state.pipeline);
    w::wgpuRenderPassEncoderSetBindGroup(frame.pass, 0, state.atlas_group, 0, null);
    w::wgpuRenderPassEncoderSetVertexBuffer(frame.pass, 0, state.buffer, 0, (ulong)(quads.len ? quads.len : 1) * Quad::size);
    // Preserve authored order while switching only at contiguous batch boundaries.
    uint first=0;
    while (first<(uint)quads.len)
    {
        bool subpixel=quads[first].image_mode==7;
        uint page=quads[first].image_page;
        uint end=first+1;
        while (end<(uint)quads.len && (quads[end].image_mode==7)==subpixel && quads[end].image_page==page) end++;
        w::wgpuRenderPassEncoderSetBindGroup(frame.pass,0,page ? state.extra_images[page-1].group : state.atlas_group,0,null);
        w::wgpuRenderPassEncoderSetPipeline(frame.pass,subpixel ? state.subpixel_pipeline : state.pipeline);
        w::wgpuRenderPassEncoderDraw(frame.pass,6,end-first,0,first);
        first=end;
    }
    w::wgpuRenderPassEncoderEnd(frame.pass);
    frame.pass_open = false;
}
fn void? submit_frame(State* state,Frame* frame) @private
{
    frame.commands = w::wgpuCommandEncoderFinish(frame.encoder, null);
    if (!frame.commands) return RENDER_FAILED~;
    // wgpu-native aborts the process when a submit fails. A device lost since
    // the frame began (e.g. a full descriptor heap, which wgpu-core treats as
    // out of memory and loses the device) reports its callback by Finish.
    if (state.context.lost.load()) return RENDER_FAILED~;
    w::wgpuQueueSubmit(state.queue, 1, &frame.commands);
}

fn bool? draw(RendererOwner owner, Quad[] quads, char[] pixels = {}, char[] image_pixels = {},image::Page[] image_pages={}) @nodiscard
{
    State* state = state_for(owner)!;
    validate_scene(quads, pixels, image_pixels,image_pages)!;
    input::Size actual=refresh_surface_extent(state)!;
    if (!actual.width || !actual.height) return false;
    if(!state.context)return INITIALIZATION_FAILED~;
    if(recover_lost_device(state)!) {win::invalidate(state.window);return false;}
    bool? drawn=draw_current_device(owner,state,actual,quads,pixels,image_pixels,image_pages);
    if(catch failure=drawn)
    {
        // Loss may be delivered during surface acquisition/submission. Keep
        // the retained scene pending; recovery starts at the next draw boundary.
        if(failure==RENDER_FAILED && state.context.lost.load()) {win::invalidate(state.window);return false;}
        return failure~;
    }
    return drawn;
}
fn bool? draw_current_device(RendererOwner owner,State* state,input::Size actual,Quad[] quads,char[] pixels,char[] image_pixels,image::Page[] image_pages) @private
{
    validate_subpixel_support(state,quads,state.background.requested==windowing::BackgroundAppearance.OPAQUE)!;
    // Errors reported since the last frame are recorded, never latched.
    (void)take_uncaptured_errors(state);
    // A rejected page (its own error scopes) drops this frame; the page is
    // rebuilt by the next frame. Loss still propagates to draw()'s recovery.
    if(catch failure=prepare_image_pages(state,image_pages))
    {
        if(failure!=RENDER_FAILED || state.context.lost.load())return failure~;
        drop_frame(state);return false;
    }
    RendererOwner preference_pin;
    if(state.frame_preferences.policy==platform::preferences::FollowPolicy.FOLLOW_SYSTEM&&state.frame_preferences.dirty)preference_pin=owner.clone()!;
    defer if(preference_pin.registry)preference_pin.release()!!;
    refresh_frame_preferences(state)!;
    push_error_scopes(state);
    bool? presented=draw_scoped_frame(state,actual.width,actual.height,quads,pixels,image_pixels,image_pages);
    uint captured=pop_error_scopes(state);
    w::wgpuInstanceProcessEvents(state.instance);
    // Only this frame's scopes decide a drop; uncaptured errors may be a peer's.
    (void)take_uncaptured_errors(state);
    // Loss keeps its own path: draw() retains the scene and recovers next draw.
    if(state.context.lost.load())return RENDER_FAILED~;
    if(captured){drop_frame(state);return false;}
    bool shown=presented!;
    if(shown)state.retries=0;
    return shown;
}
// Runs inside the frame's validation/out-of-memory error scopes.
fn bool? draw_scoped_frame(State* state,uint width,uint height,Quad[] quads,char[] pixels,char[] image_pixels,image::Page[] image_pages) @private
{
    // The pinned native surface-acquire entry treats core device errors as
    // fatal. Queue uploads report loss through the checked error callback,
    // so perform them before any surface reconfigure/acquire on that device.
    upload_scene(state,width,height,quads,pixels,image_pixels,image_pages);
    if(state.context.lost.load())return RENDER_FAILED~;
    if (state.config.width != width || state.config.height != height)
    {
        state.config.width = width;
        state.config.height = height;
        w::wgpuSurfaceConfigure(state.surface, &state.config);
        state.configured = true;
    }

    w::WGPUSurfaceTexture acquired = w::init_surface_texture();
    w::wgpuSurfaceGetCurrentTexture(state.surface, &acquired);
    Frame frame = { .texture = acquired.texture };
    defer close_frame(&frame);
    w::WGPUSurfaceGetCurrentTextureStatus status=acquired.status;
    if(state.acquire_observer)status=state.acquire_observer(state,status);
    if (status != w::SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_OPTIMAL &&
        status != w::SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_SUBOPTIMAL)
    {
        if ((uint)status == (uint)w::SURFACE_GET_CURRENT_TEXTURE_STATUS_OCCLUDED) return false;
        if (status == w::SURFACE_GET_CURRENT_TEXTURE_STATUS_TIMEOUT ||
            status == w::SURFACE_GET_CURRENT_TEXTURE_STATUS_OUTDATED ||
            status == w::SURFACE_GET_CURRENT_TEXTURE_STATUS_LOST)
        {
            // Retire any surface texture before touching the configuration.
            close_frame(&frame);
            reconfigure_surface(state);
            return false;
        }
        return RENDER_FAILED~;
    }
    render::color::Linear clear=background_clear(state)!;
    encode_pass(state,&frame,quads,clear)!;
    if(state.frame_observer)state.frame_observer(state,frame.encoder);
    submit_frame(state,&frame)!;
    if (w::wgpuSurfacePresent(state.surface) != w::STATUS_SUCCESS) return RENDER_FAILED~;
    return true;
}
// Failed acquisition: reconfigure and retry with a bounded self-scheduled
// redraw (drop_frame). Repeated failures fully unconfigure first. No latch:
// every later draw attempts acquisition again.
fn void reconfigure_surface(State* state) @private
{
    state.diagnostics.acquire_failures++;
    if(state.retries>=3 && state.configured)w::wgpuSurfaceUnconfigure(state.surface);
    w::wgpuSurfaceConfigure(state.surface,&state.config);
    state.configured=true;
    state.diagnostics.surface_reconfigures++;
    drop_frame(state);
}
fn bool? text_input(RendererOwner owner, input::TextInput settings) @nodiscard
{
    State* state = state_for(owner)!;
    return win::text_input(state.window, settings);
}

// Uncaptured device errors on the (possibly shared) context plus errors this
// renderer's own frame scopes captured. Diagnostic only; never gates drawing.
fn uint? errors(RendererOwner owner) @nodiscard
{
    State* state=state_for(owner)!;
    return state.context.errors.load()+state.diagnostics.validation_errors+state.diagnostics.out_of_memory_errors;
}
fn ulong ticks() => platform::ticks();

// Diagnostic only: validates the real pipeline without a window/surface/present.
fn void? validate_pipeline_headless()
{
    State* state=mem::new(State); state.thread=platform::thread_id(); defer destroy(state);
    new_device_context(state,w::BACKEND_TYPE_UNDEFINED)!;
    initialize_device(state)!;
    state.config.format=w::TEXTURE_FORMAT_BGRA8_UNORM_SRGB;
    create_pipeline(state)!;
    (void)w::wgpuDevicePoll(state.device,1,null);
    if (state.context.errors.load()) return RENDER_FAILED~;
}
