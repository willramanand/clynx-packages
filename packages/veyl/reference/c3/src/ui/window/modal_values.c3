// Borrowed modal repaint values. Timer pacing is a16ms fallback, not vsync.
module gpui::desktop;
import input,gpu,image;
excuse { MODAL_BUSY,MODAL_TIMER_FAILED,MODAL_REPAINT_FAILED }
struct ModalTick {input::Size size;uint dpi;bool native_dirty;}
// Even a repaint fault returns a captured valid batch/ticket. Host holds and
// replays it; standalone callers must consume/decide it before another poll.
struct ModalResult {bool alive,captured;fault repaint_error;}
// Slice storage is borrowed until the synchronous draw returns. No retain or
// move/destructor hook is implied by copying this value.
struct ModalScene {gpu::Quad[] quads;char[] text,images;bool ready;image::Page[] image_pages;}

module platform::desktop;
import gpui::desktop,input,platform::wake @public;
struct ModalPaint {bool presented,stop;}
alias ModalRepaintFn=fn ModalPaint?(void* context,gpui::desktop::ModalTick tick);
alias PollRepaintFn=fn gpui::desktop::ModalResult?(void* user,void* target,input::Batch* output,bool wait,uint timeout,platform::wake::Signal signal,ModalRepaintFn repaint,void* context);
