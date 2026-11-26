module text::linebreak::raw @private;
extern fn uint abi() @cname("ptah_text_abi");
extern fn uint breaks(char* bytes,usz length,uint* output,usz capacity,uint* count) @cname("ptah_text_breaks");
