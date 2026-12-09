module platform::windows::clipboard::items @private;
extern fn uint register_format(ushort* name) @cname("RegisterClipboardFormatW");
extern fn int count_formats() @cname("CountClipboardFormats");
extern fn uint enumerate(uint previous) @cname("EnumClipboardFormats");
extern fn uint query_file(void* memory,uint index,ushort* output,uint capacity) @cname("DragQueryFileW");
alias RegisterFn=fn uint(ushort* name);alias CountFn=fn int();alias EnumFn=fn uint(uint previous);alias FileFn=fn uint(void*,uint,ushort*,uint);
struct Api {RegisterFn register_format;CountFn count_formats;EnumFn enumerate;FileFn query_file;}
Api api={&register_format,&count_formats,&enumerate,&query_file};
