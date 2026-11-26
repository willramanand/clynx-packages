module gpu;
import platform::desktop @public,platform::services @public,platform::window @public;
fn platform::desktop::PathDialog? choose_path_async(RendererOwner owner,services::OpenOptions options)
{return platform::window::choose_path_async(state_for(owner)!.window,options);}
fn platform::desktop::PathDialog? save_path_async(RendererOwner owner,services::SaveOptions options)
{return platform::window::save_path_async(state_for(owner)!.window,options);}
fn platform::desktop::PathsDialog? choose_paths_async(RendererOwner owner,services::OpenOptions options)
{return platform::window::choose_paths_async(state_for(owner)!.window,options);}
