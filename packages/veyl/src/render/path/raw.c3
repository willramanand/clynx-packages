module render::path::raw @private;
struct Point { float x,y; }
struct Command { uint kind; Point a,b,c; }
struct Options { uint abi,style,fill_rule,start_cap,end_cap,join; float width,tolerance,miter_limit; float[6] transform; uint dash_count; float[64] dashes; }
struct Triangle { Point a,b,c; }
struct Info { uint abi,triangles; float x,y,width,height; }
$assert Command::size == 28 && Options::size == 320 && Triangle::size == 24 && Info::size == 24;
$assert $reflect(Options.dash_count).offset==60 && $reflect(Options.dashes).offset==64;
extern fn uint build(Command* commands,uint count,Options* options,void** output) @cname("gpui_path_build");
extern fn uint info(void* mesh,Info* output) @cname("gpui_path_info");
extern fn uint copy(void* mesh,Triangle* output,uint count) @cname("gpui_path_copy");
extern fn void free(void* mesh) @cname("gpui_path_free");
