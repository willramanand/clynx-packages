module platform::window @private;
import input;
excuse { WINDOW_FAILED }
// Opaque backend state; internal renderer owns this value and closes explicitly.
struct Window { void* state; uint thread; }
// Backend: open(String,uint,uint), close(Window*), poll(Window,Batch*,bool,uint),
// invalidate(Window). OS handles never enter the public application interface.
// Poll timeout is milliseconds; uint::max means indefinite when wait is true.
// key_decision(Window,KeyTicket,bool) resolves one deferred native key translation.
// text_input(Window,input::TextInput) returns candidate availability; false
// leaves ordinary keyboard editing usable even without an installed input method.
