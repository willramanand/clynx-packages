module render::svg::raw @private;
struct Info { uint abi; float width,height; uint nodes; }
extern fn uint parse(char* bytes,usz len,void** output) @cname("gpui_c3_svg_parse");
extern fn uint info(void* document,Info* output) @cname("gpui_c3_svg_info");
extern fn uint raster(void* document,uint width,uint height,uint mode,char* output,usz len) @cname("gpui_c3_svg_raster");
extern fn void free(void* document) @cname("gpui_c3_svg_free");
extern fn ulong abi() @cname("gpui_c3_svg_abi");
extern fn usz live() @cname("gpui_c3_svg_live");
