module platform::desktop;
import platform::services @public,gpu @public;
fn Prompt? prompt_target(void* user,void* value,services::PromptOptions options,services::PromptButton[] buttons) @private
{Target* target=value;return gpu::prompt_async(target.renderer,options,buttons);}
