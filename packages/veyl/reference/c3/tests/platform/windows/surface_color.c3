// This test-only file joins gpu to inspect its private native format selection.
module gpu;
import wgpu::raw @public, std::io, libc,platform,platform::window @public,platform::windowing,ownership,ownership::lease;
alias background_values=module platform::windowing;
background_values::BackgroundStatus test_background;
RendererOwner* background_original;bool background_drop;uint background_calls;
fn background_values::BackgroundStatus? background_test_set(platform::window::Window window,background_values::BackgroundAppearance appearance)
{background_calls++;test_background={.requested=appearance,.configured=true,.available=true,.accepted=true};if(background_drop){background_drop=false;background_original.release()!;}return test_background;}
fn background_values::BackgroundStatus? background_test_query(platform::window::Window window)=>test_background;
fn void check_background_bridge() @private
{
    BackgroundApi saved=background_api;defer background_api=saved;background_api={&background_test_set,&background_test_query};
    RendererRegistry registry;State* state=mem::new(State);state.thread=platform::thread_id();state.background.surface=background_values::SurfaceTransparency.PREMULTIPLIED;
    if(background_clear(state)!!.r!=1||background_clear(state)!!.a!=1){io::eprintn("V259 default opaque clear must follow source white policy");libc::exit(1);}
    RendererOwner owner=registry.new({state})!!;background_original=&owner;background_calls=0;
    background_values::BackgroundStatus value=set_background_appearance(owner,background_values::BackgroundAppearance.MICA)!!;
    if(!value.accepted||value.surface!=background_values::SurfaceTransparency.PREMULTIPLIED||state.background.requested!=background_values::BackgroundAppearance.MICA)libc::exit(1);
    if(background_appearance(owner)!!.surface!=background_values::SurfaceTransparency.PREMULTIPLIED)libc::exit(1);
    bool rejected=false;if(catch error=set_background_appearance(owner,bitcast(99U,background_values::BackgroundAppearance)))rejected=error==background_values::INVALID_OPTIONS;
    if(!rejected||background_calls!=1)libc::exit(1);
    test_background.available=false;rejected=false;if(catch error=background_appearance(owner))rejected=error==background_values::INVALID_STATE;if(!rejected)libc::exit(1);
    uint thread=state.thread;state.thread++;rejected=false;if(catch error=background_appearance(owner))rejected=error==WRONG_THREAD;state.thread=thread;if(!rejected)libc::exit(1);
    RendererOwner borrowed=owner;ownership::lease::Weak{Renderer} weak=owner.downgrade()!!;background_drop=true;
    value=set_background_appearance(owner,background_values::BackgroundAppearance.TRANSPARENT)!!;
    rejected=false;if(catch error=weak.upgrade())rejected=error==ownership::STALE_HANDLE;if(!rejected||!value.accepted)libc::exit(1);
    rejected=false;if(catch error=background_appearance(borrowed))rejected=error==ownership::STALE_HANDLE;if(!rejected)libc::exit(1);registry.close()!!;
}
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
    check_background_bridge();
    wgpu::raw::WGPUCompositeAlphaMode[2] alpha={wgpu::raw::COMPOSITE_ALPHA_MODE_OPAQUE,wgpu::raw::COMPOSITE_ALPHA_MODE_PREMULTIPLIED};
    if(surface_alpha(alpha[..])!!!=wgpu::raw::COMPOSITE_ALPHA_MODE_PREMULTIPLIED||surface_alpha(alpha[:1])!!!=wgpu::raw::COMPOSITE_ALPHA_MODE_OPAQUE)libc::exit(1);
    rejected=false;if(catch err=surface_alpha(alpha[:0]))rejected=err==INITIALIZATION_FAILED;if(!rejected)libc::exit(1);
    io::printn("Surface color checks passed: explicit supported sRGB preference, incompatible output rejection");
}
