module render::path::raw @private;
struct Point { float x,y; }
struct Command { uint kind; Point a,b,c; }
struct Options { uint abi,style,fill_rule,start_cap,end_cap,join; float width,tolerance,miter_limit; float[6] transform; uint dash_count; float[64] dashes; }
struct Triangle { Point a,b,c; }
struct Info { uint abi,triangles; float x,y,width,height; }
$assert Command::size == 28 && Options::size == 320 && Triangle::size == 24 && Info::size == 24;
$assert $reflect(Options.dash_count).offset==60 && $reflect(Options.dashes).offset==64;
extern fn uint build(Command* commands,uint count,Options* options,void** output) @cname("ptah_path_build");
extern fn uint info(void* mesh,Info* output) @cname("ptah_path_info");
extern fn uint copy(void* mesh,Triangle* output,uint count) @cname("ptah_path_copy");
extern fn void free(void* mesh) @cname("ptah_path_free");
struct AAOptions { uint abi; float scale,phase_x,phase_y; uint max_width,max_height; }
struct AAInfo { uint abi; int x,y; uint width,height,bytes; }
$assert AAOptions::size==24 && AAInfo::size==24 && $reflect(AAOptions.max_width).offset==16;
extern fn uint aa_build(Triangle* triangles,uint count,AAOptions* options,void** output) @cname("ptah_path_aa_build");
extern fn uint aa_info(void* mask,AAInfo* output) @cname("ptah_path_aa_info");
extern fn uint aa_copy(void* mask,char* output,uint length) @cname("ptah_path_aa_copy");
extern fn void aa_free(void* mask) @cname("ptah_path_aa_free");
extern fn usz aa_live() @cname("ptah_path_aa_live");
alias AABuild=fn uint(Triangle*,uint,AAOptions*,void**);
alias AAGetInfo=fn uint(void*,AAInfo*);
alias AACopy=fn uint(void*,char*,uint);
alias AAFree=fn void(void*);
struct AABackend { AABuild build; AAGetInfo info; AACopy copy; AAFree free; }
AABackend aa_backend={&aa_build,&aa_info,&aa_copy,&aa_free};
