// Private desktop driver boundary. Public apps use Host and checked window IDs.
module platform::desktop @private;
import image,gpu, input, platform::wake @public;
excuse { UNAVAILABLE }
alias OpenFn=fn void*?(void* user, String title, uint width, uint height);
alias CloseFn=fn void(void* user, void* target);
alias PollFn=fn bool?(void* user, void* target, input::Batch* output, bool wait, uint timeout, wake::Signal signal);
alias DrawFn=fn bool?(void* user, void* target, gpu::Quad[] quads, char[] text, char[] images);
alias DrawPagesFn=fn bool?(void* user,void* target,gpu::Quad[] quads,char[] text,char[] images,image::Page[] pages);
alias KeyFn=fn void?(void* user, void* target, input::KeyTicket ticket, bool consumed);
alias TextFn=fn bool?(void* user, void* target, input::TextInput settings);
struct Driver { void* user; OpenFn open; CloseFn close; PollFn poll; DrawFn draw; KeyFn key; TextFn text; PollRepaintFn poll_repaint; DrawPagesFn draw_pages; }
struct Attachment { Driver driver; void* target; input::KeyTicket pending; bool needs_present,decision_ready,decision_consumed,provider_input; }

// Explicit private prompt ownership. Public callers retain a typed Task only.
import platform::services;
alias PromptPollFn=fn bool?(void* state,services::PromptSelection* output);
alias PromptReleaseFn=fn void(void* state);
struct Prompt { void* state; PromptPollFn poll; PromptReleaseFn release; }
alias PromptOpenFn=fn Prompt?(void* user,void* target,services::PromptOptions options,services::PromptButton[] buttons);
fn void Prompt.dispose(&self)
{ if(self.state){self.release(self.state);*self={};} }

// Same checked foreground Task ownership as prompts; native work stays private.
alias PathPollFn=fn bool?(void* state,services::SinglePathSelection* output);
struct PathDialog {void* state;PathPollFn poll;PromptReleaseFn release;}
alias ChoosePathFn=fn PathDialog?(void* user,void* target,services::OpenOptions options);
alias SavePathFn=fn PathDialog?(void* user,void* target,services::SaveOptions options);
fn void PathDialog.dispose(&self)
{if(self.state){self.release(self.state);*self={};}}

alias PathsPollFn=fn bool?(void* state,services::PathResults* registry,services::PathsSelection* output);
struct PathsDialog {void* state;PathsPollFn poll;PromptReleaseFn release;}
alias ChoosePathsFn=fn PathsDialog?(void* user,void* target,services::OpenOptions options);
fn void PathsDialog.dispose(&self)
{if(self.state){self.release(self.state);*self={};}}

// Legacy drivers remain capable of compact page-zero scenes. Larger scenes
// require the explicit optional capability; dropping their pages is an error.
fn bool? Driver.draw_scene(self,void* target,gpu::Quad[] quads,char[] text,char[] images,image::Page[] pages)
{
    if(pages.len)
    {
        if(!self.draw_pages)return UNAVAILABLE~;
        return self.draw_pages(self.user,target,quads,text,images,pages);
    }
    return self.draw(self.user,target,quads,text,images);
}
