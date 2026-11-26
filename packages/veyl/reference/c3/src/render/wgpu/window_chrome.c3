module gpu;
import platform::window @public,platform::windowing,platform::preferences @public;
alias client_chrome=module platform::window;
fn void? set_window_chrome(RendererOwner owner,windowing::ChromeLayout layout)=>client_chrome::set_chrome(state_for(owner)!.window,layout);
fn windowing::ChromeStatus? window_chrome(RendererOwner owner)=>client_chrome::chrome_status(state_for(owner)!.window);
fn windowing::FrameAccepted? set_frame_appearance(RendererOwner owner,windowing::FrameAppearance appearance)
{RendererOwner pin=owner.clone()!;defer pin.release()!!;State* state=state_for(pin)!;appearance=appearance.canonical()!;windowing::FrameAccepted accepted=preference_frame_api.set(state.window,appearance)!;state.frame_preferences.policy=platform::preferences::FollowPolicy.MANUAL;state.frame_preferences.manual=appearance;state.frame_preferences.dirty=false;return accepted;}
fn windowing::FrameAppearanceStatus? frame_appearance(RendererOwner owner)=>client_chrome::frame_appearance(state_for(owner)!.window);
