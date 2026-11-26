module gpu;
import platform::desktop @public,platform::services @public,platform::window @public;
fn platform::desktop::Prompt? prompt_async(RendererOwner owner,services::PromptOptions options,services::PromptButton[] buttons)
{return platform::window::prompt_async(state_for(owner)!.window,options,buttons);}
