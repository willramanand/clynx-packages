module gpu;
import platform::window @public,platform::windowing;
alias client_chrome=module platform::window;
fn void? set_window_chrome(RendererOwner owner,windowing::ChromeLayout layout)=>client_chrome::set_chrome(state_for(owner)!.window,layout);
fn windowing::ChromeStatus? window_chrome(RendererOwner owner)=>client_chrome::chrome_status(state_for(owner)!.window);
fn windowing::FrameAccepted? set_frame_appearance(RendererOwner owner,windowing::FrameAppearance appearance)=>client_chrome::set_frame_appearance(state_for(owner)!.window,appearance);
fn windowing::FrameAppearanceStatus? frame_appearance(RendererOwner owner)=>client_chrome::frame_appearance(state_for(owner)!.window);
