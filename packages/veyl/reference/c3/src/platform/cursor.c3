// WindowsPlatform hide_cursor_until_mouse_moves/is_cursor_visible, pinned
// f0d896f2, Zed Industries Apache-2.0. C3 visibility is shared by the native
// UI-thread driver, not isolated per App or per window. It is a requested flag,
// never a claim about the OS-global physical cursor or ShowCursor counter.
module platform::cursor;
import platform,platform::windowing;
excuse {UNAVAILABLE,WRONG_THREAD,PLATFORM_FAILED,INVALID_STATE}
struct Request {windowing::CursorStyle style;bool enabled;}
fn bool Request.valid(self)=>(uint)self.style<=20;
struct Selection {windowing::CursorStyle style;bool hovered;}
alias HideFn=fn void?();alias ReadFn=fn bool?();
// Borrow-free copied service: no native allocation/window/App reference is
// owned or retained. Calls validate creation-thread ID; there is no close.
struct Service {HideFn hide;ReadFn read;uint thread;}
fn void? Service.hide_until_mouse_moves(self)
{if(!self.hide)return UNAVAILABLE~;if(self.thread!=platform::thread_id())return WRONG_THREAD~;self.hide()!;}
fn bool? Service.is_visible(self)
{if(!self.read)return UNAVAILABLE~;if(self.thread!=platform::thread_id())return WRONG_THREAD~;return self.read();}
