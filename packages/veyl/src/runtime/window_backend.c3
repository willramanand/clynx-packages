// Actual renderer ownership for desktop Host. Native/wgpu values stay private.
module platform::desktop;
import gpu @public, input, platform::wake @public;
struct Target @private { gpu::RendererRegistry registry; gpu::RendererOwner renderer; }
fn void*? open_target(void* user, String title, uint width, uint height) @private
{
    Target* target=mem::new(Target); defer catch mem::free(target);
    target.renderer=gpu::open_named(&target.registry,title,width,height)!;
    return target;
}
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
fn void? key_target(void* user, void* value, input::KeyTicket ticket, bool consumed) @private
{
    Target* target=value; gpu::key_decision(target.renderer,ticket,consumed)!;
}
fn bool? text_target(void* user, void* value, input::TextInput settings) @private
{
    Target* target=value; return gpu::text_input(target.renderer,settings);
}
fn Driver system_driver() => {.open=&open_target,.close=&close_target,.poll=&poll_target,.draw=&draw_target,.key=&key_target,.text=&text_target};
