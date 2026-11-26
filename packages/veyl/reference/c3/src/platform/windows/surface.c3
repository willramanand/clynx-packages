// OS-specific wgpu surface construction. Renderer uses only this private seam.
module gpu::surface @private;
import platform::window @public, platform::windows::raw @public, wgpu::raw @public;
alias w = module wgpu::raw;
alias win = module platform::windows::raw;
excuse { SURFACE_FAILED }
fn w::WGPUSurface? create(w::WGPUInstance instance, window::Window window)
{
    win::WindowHandles handles;
    if (!win::handles(window.state, &handles)) return SURFACE_FAILED~;
    w::WGPUSurfaceSourceWindowsHWND source = w::init_surface_source_windows_hwnd();
    source.hinstance = handles.instance; source.hwnd = handles.window;
    w::WGPUSurfaceDescriptor descriptor = w::init_surface_descriptor();
    descriptor.nextInChain = &source.chain;
    w::WGPUSurface result = w::wgpuInstanceCreateSurface(instance, &descriptor);
    if (!result) return SURFACE_FAILED~;
    return result;
}
