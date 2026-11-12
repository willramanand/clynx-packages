// Private desktop driver boundary. Public apps use Host and checked window IDs.
module platform::desktop @private;
import gpu, input, platform::wake @public;
excuse { UNAVAILABLE }
alias OpenFn=fn void*?(void* user, String title, uint width, uint height);
alias CloseFn=fn void(void* user, void* target);
alias PollFn=fn bool?(void* user, void* target, input::Batch* output, bool wait, uint timeout, wake::Signal signal);
alias DrawFn=fn bool?(void* user, void* target, gpu::Quad[] quads, char[] text, char[] images);
alias KeyFn=fn void?(void* user, void* target, input::KeyTicket ticket, bool consumed);
alias TextFn=fn bool?(void* user, void* target, input::TextInput settings);
struct Driver { void* user; OpenFn open; CloseFn close; PollFn poll; DrawFn draw; KeyFn key; TextFn text; PollRepaintFn poll_repaint; }
struct Attachment { Driver driver; void* target; input::KeyTicket pending; bool needs_present,decision_ready,decision_consumed; }
