// Actual renderer ownership for desktop Host. Native/wgpu values stay private.
module platform::desktop;
import gpui::desktop;
import gpu @public, input, platform::wake @public;
import platform::windowing;
import accessibility,image,gpui;
// L4a: the descriptor heap is sized for DESCRIPTOR_STATE_BUDGET States per
// device; an App may open CURRENT_WINDOW_LIMIT windows on one device.
$assert gpu::DESCRIPTOR_STATE_BUDGET>=gpui::CURRENT_WINDOW_LIMIT : "Descriptor State budget below the App window limit";
struct Target @private { gpu::RendererRegistry registry; gpu::RendererOwner renderer; }
fn void*? open_target(void* user, String title, uint width, uint height) @private
{
    Target* target=mem::new(Target); defer catch mem::free(target);
    target.renderer=gpu::open_named(&target.registry,title,width,height)!;
    return target;
}
fn void*? open_preferred_target(void* user,String title,uint width,uint height) @private
{return open_preferred_options_target(user,windowing::options(title,width,height)!);}
fn void close_target(void* user, void* value) @private
{
    Target* target=value; target.renderer.release()!!; target.registry.close()!!; mem::free(target);
}
fn bool? poll_target(void* user, void* value, input::Batch* output, bool wait, uint timeout, wake::Signal signal) @private
{
    Target* target=value; return gpu::poll_signal(target.renderer,output,wait,timeout,signal);
}
fn bool? draw_target(void* user, void* value, gpu::Quad[] quads, char[] text, char[] images) @private
{
    Target* target=value; return gpu::draw(target.renderer,quads,text,images);
}
fn bool? draw_pages_target(void* user,void* value,gpu::Quad[] quads,char[] text,char[] images,image::Page[] pages) @private
{Target* target=value;return gpu::draw(target.renderer,quads,text,images,pages);}
fn void? key_target(void* user, void* value, input::KeyTicket ticket, bool consumed) @private
{
    Target* target=value; gpu::key_decision(target.renderer,ticket,consumed)!;
}
fn bool? text_target(void* user, void* value, input::TextInput settings) @private
{
    Target* target=value; return gpu::text_input(target.renderer,settings);
}
fn gpui::desktop::ModalResult? poll_repaint_target(void* user,void* value,input::Batch* output,bool wait,uint timeout,wake::Signal signal,ModalRepaintFn repaint,void* context) @private
{Target* target=value;return gpu::poll_modal_signal(target.renderer,output,wait,timeout,signal,repaint,context);}
fn Driver system_driver(gpu::BackendPreference preference=gpu::BackendPreference.AUTO) => {.open=preference==gpu::BackendPreference.WINDOWS_D3D12_FIRST?&open_preferred_target:&open_target,.close=&close_target,.poll=&poll_target,.draw=&draw_target,.key=&key_target,.text=&text_target,.poll_repaint=&poll_repaint_target,.draw_pages=&draw_pages_target};
fn void*? open_options_target(void* user,windowing::Options options) @private
{
    Target* target=mem::new(Target); defer catch mem::free(target);
    target.renderer=gpu::open_with_options(&target.registry,options)!; return target;
}
fn void*? open_preferred_options_target(void* user,windowing::Options options) @private
{
    Target* target=mem::new(Target);defer catch mem::free(target);
    target.renderer=gpu::open_with_options(&target.registry,options,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!;return target;
}
fn windowing::State? query_target(void* user,void* value) @private
{ Target* target=value; return gpu::window_state(target.renderer); }
fn void? command_target(void* user,void* value,windowing::Command command) @private
{ Target* target=value; gpu::window_command(target.renderer,command)!; }
fn void? title_target(void* user,void* value,String title) @private
{ Target* target=value; gpu::set_window_title(target.renderer,title)!; }
fn void? resize_target(void* user,void* value,uint width,uint height) @private
{ Target* target=value; gpu::resize_window(target.renderer,width,height)!; }
fn void? close_decision_target(void* user,void* value,windowing::CloseRequest request,bool accept) @private
{ Target* target=value; gpu::decide_window_close(target.renderer,request,accept)!; }
fn void? cursor_target(void* user,void* value,windowing::CursorStyle style) @private
{ Target* target=value; gpu::set_cursor(target.renderer,style)!; }
fn windowing::CursorStyle? cursor_query_target(void* user,void* value) @private
{ Target* target=value; return gpu::cursor_style(target.renderer); }
fn accessibility::ProviderStatus? a11y_publish_target(void* user,void* value,accessibility::Snapshot* snapshot) @private
{Target* target=value;return gpu::publish_accessibility(target.renderer,snapshot);}
fn accessibility::ProviderStatus? a11y_status_target(void* user,void* value) @private
{Target* target=value;return gpu::accessibility_status(target.renderer);}
fn accessibility::ProviderStatus? a11y_install_target(void* user,void* value) @private
{Target* target=value;return gpu::install_accessibility(target.renderer);}
fn void? a11y_clear_target(void* user,void* value) @private
{Target* target=value;gpu::clear_accessibility(target.renderer)!;}
fn uint? a11y_drain_target(void* user,void* value,accessibility::ActionRequest[] output) @private
{Target* target=value;return gpu::drain_accessibility_actions(target.renderer,output);}
fn void? chrome_set_target(void* user,void* value,windowing::ChromeLayout layout) @private
{Target* target=value;gpu::set_window_chrome(target.renderer,layout)!;}
fn windowing::ChromeStatus? chrome_query_target(void* user,void* value) @private
{Target* target=value;return gpu::window_chrome(target.renderer);}
fn windowing::FrameAccepted? frame_set_target(void* user,void* value,windowing::FrameAppearance appearance) @private
{Target* target=value;return gpu::set_frame_appearance(target.renderer,appearance);}
fn windowing::FrameAppearanceStatus? frame_query_target(void* user,void* value) @private
{Target* target=value;return gpu::frame_appearance(target.renderer);}
fn windowing::FileDropStatus? file_drop_target(void* user,void* value,bool enabled) @private
{Target* target=value;return gpu::enable_file_drops(target.renderer,enabled);}
fn windowing::FileDropStatus? file_drop_query_target(void* user,void* value) @private
{Target* target=value;return gpu::file_drop_status(target.renderer);}
fn windowing::BackgroundStatus? background_set_target(void* user,void* value,windowing::BackgroundAppearance appearance) @private
{Target* target=value;return gpu::set_background_appearance(target.renderer,appearance);}
fn windowing::BackgroundStatus? background_query_target(void* user,void* value) @private
{Target* target=value;return gpu::background_appearance(target.renderer);}
fn TextRenderingCapabilities? text_rendering_target(void* user,void* value) @private
{Target* target=value;return {gpu::supports_subpixel(target.renderer)!,gpu::background_appearance(target.renderer)!.requested==windowing::BackgroundAppearance.OPAQUE};}
fn WindowServices system_window_services(gpu::BackendPreference preference=gpu::BackendPreference.AUTO) => {preference==gpu::BackendPreference.WINDOWS_D3D12_FIRST?&open_preferred_options_target:&open_options_target,&query_target,&command_target,&title_target,&resize_target,&close_decision_target,&cursor_target,&cursor_query_target,
    &a11y_publish_target,&a11y_status_target,&a11y_clear_target,&a11y_drain_target,&a11y_install_target,&chrome_set_target,&chrome_query_target,&frame_set_target,&frame_query_target,&file_drop_target,&file_drop_query_target,&background_set_target,&background_query_target,&text_rendering_target,&prompt_target,&choose_path_target,&save_path_target,&choose_paths_target};
