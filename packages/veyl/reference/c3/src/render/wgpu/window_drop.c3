module gpu;
import platform::window @public,platform::windowing;
fn windowing::FileDropStatus? enable_file_drops(RendererOwner owner,bool enabled)=>platform::window::enable_file_drops(state_for(owner)!.window,enabled);
fn windowing::FileDropStatus? file_drop_status(RendererOwner owner)=>platform::window::file_drop_status(state_for(owner)!.window);
