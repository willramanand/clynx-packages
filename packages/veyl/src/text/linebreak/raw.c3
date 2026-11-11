module text::linebreak::raw @private;
extern fn uint abi() @cname("gpui_text_abi");
extern fn uint breaks(char* bytes,usz length,uint* output,usz capacity,uint* count) @cname("gpui_text_breaks");
