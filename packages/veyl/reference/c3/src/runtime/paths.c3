module platform::desktop;
import platform::services @public,gpu @public;
fn PathDialog? choose_path_target(void* user,void* value,services::OpenOptions options) @private
{Target* target=value;return gpu::choose_path_async(target.renderer,options);}
fn PathDialog? save_path_target(void* user,void* value,services::SaveOptions options) @private
{Target* target=value;return gpu::save_path_async(target.renderer,options);}
fn PathsDialog? choose_paths_target(void* user,void* value,services::OpenOptions options) @private
{Target* target=value;return gpu::choose_paths_async(target.renderer,options);}
