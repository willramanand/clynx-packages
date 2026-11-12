// Private SDK/COM desktop boundary. GPUI pinned Windows platform/dialog/window
// semantics: Zed Industries, Apache-2.0. All native identities stay private.
module platform::windows::services @private;
import platform::services @public, platform;
alias svc=module platform::services;
struct Guid { uint a; ushort b,c; char[8] d; }
struct Object { void** table; }
Guid open_class={0xdc1c5a9c,0xe88a,0x4dde,{0xa5,0xa1,0x60,0xf8,0x2a,0x20,0xae,0xf7}};
Guid save_class={0xc0b4e2f3,0xba21,0x4773,{0x8d,0xba,0x33,0x5e,0xc9,0x46,0xeb,0x8b}};
Guid open_iid={0xd57c7288,0xd4ad,0x4768,{0xbe,0x02,0x9d,0x96,0x95,0x32,0xd9,0x60}};
Guid save_iid={0x84bccd23,0x5fde,0x4cdb,{0xae,0xa4,0xaf,0x64,0xb8,0x3d,0x78,0xab}};
Guid item_iid={0x43826d1e,0xe718,0x42ee,{0xbc,0x55,0xa1,0xe2,0x61,0xc3,0x7b,0xfe}};
const CANCELLED=-2147023673;
const CHANGED_MODE=-2147417850;
const FILE_MUST_EXIST=0x1000;
const MULTI_SELECT=0x200;
const PICK_FOLDERS=0x20;
const FILE_SYSTEM_PATH=0x80058000;
struct NativeButton { uint kind; ushort* label; }
struct NativePrompt { uint level,count; ushort* message; ushort* detail; NativeButton* buttons; void* owner; }
struct Filter { ushort* name; ushort* pattern; }
alias Release=fn uint(Object*);
alias Show=fn int(Object*,void*);
alias SetFlags=fn int(Object*,uint);
alias SetText=fn int(Object*,ushort*);
alias GetObject=fn int(Object*,Object**);
alias GetCount=fn int(Object*,uint*);
alias GetItem=fn int(Object*,uint,Object**);
alias GetName=fn int(Object*,uint,ushort**);
alias SetFolder=fn int(Object*,Object*);
alias SetTypes=fn int(Object*,uint,Filter*);
alias InitFn=fn int(void*,uint);
alias DoneFn=fn void();
alias CreateFn=fn int(Guid*,Object*,uint,Guid*,Object**);
alias FreeFn=fn void(void*);
alias To16Fn=fn int(uint,uint,char*,int,ushort*,int);
alias To8Fn=fn int(uint,uint,ushort*,int,char*,int,void*,void*);
alias ParseItemFn=fn int(ushort*,Object*,Guid*,Object**);
alias FullPathFn=fn uint(ushort*,uint,ushort*,ushort**);
alias AttributesFn=fn uint(ushort*);
alias ShellFn=fn void*(void*,ushort*,ushort*,ushort*,ushort*,int);
alias ParseFn=fn int(ushort*,Object*,void**,uint,uint*);
alias SelectFn=fn int(void*,uint,void**,uint);
alias PromptFn=fn int(NativePrompt*,int*);
alias ActiveWindowFn=fn void*();
alias IsWindowFn=fn int(void*);
alias WindowThreadFn=fn uint(void*,uint*);
extern fn int initialize(void* reserved,uint flags) @cname("CoInitializeEx");
extern fn void uninitialize() @cname("CoUninitialize");
extern fn int create(Guid* cls,Object* outer,uint context,Guid* iid,Object** output) @cname("CoCreateInstance");
extern fn void free_native(void* value) @cname("CoTaskMemFree");
extern fn int to16(uint page,uint flags,char* value,int length,ushort* output,int capacity) @cname("MultiByteToWideChar");
extern fn int to8(uint page,uint flags,ushort* value,int length,char* output,int capacity,void* unused,void* used) @cname("WideCharToMultiByte");
extern fn int parse_item(ushort* path,Object* bind,Guid* iid,Object** output) @cname("SHCreateItemFromParsingName");
extern fn uint full_path(ushort* path,uint capacity,ushort* output,ushort** part) @cname("GetFullPathNameW");
extern fn uint attributes(ushort* path) @cname("GetFileAttributesW");
extern fn void* shell(void* owner,ushort* verb,ushort* target,ushort* args,ushort* directory,int show) @cname("ShellExecuteW");
extern fn int parse(ushort* path,Object* bind,void** output,uint mask,uint* attributes) @cname("SHParseDisplayName");
extern fn int select_items(void* directory,uint count,void** files,uint flags) @cname("SHOpenFolderAndSelectItems");
extern fn int task_prompt(NativePrompt* request,int* selected) @cname("platform_services_prompt");
extern fn void* active_window() @cname("GetActiveWindow");
extern fn int is_window(void* owner) @cname("IsWindow");
extern fn uint window_thread(void* owner,uint* process) @cname("GetWindowThreadProcessId");
struct NativeApi
{
    InitFn init; DoneFn done; CreateFn create; FreeFn free;
    To16Fn to16; To8Fn to8; ParseItemFn item; FullPathFn full; AttributesFn attributes;
    ShellFn shell; ParseFn parse; SelectFn select; PromptFn prompt;
    ActiveWindowFn active; IsWindowFn valid_window; WindowThreadFn window_thread;
}
NativeApi api={&initialize,&uninitialize,&create,&free_native,&to16,&to8,&parse_item,&full_path,&attributes,&shell,&parse,&select_items,&task_prompt,&active_window,&is_window,&window_thread};
// Borrow only the active same-thread HWND for this immediate native modal call.
// No public/saved HWND or checked framework-window ownership is implied.
fn void* modal_owner()
{
    void* owner=api.active();
    if (!owner || !api.valid_window(owner) || api.window_thread(owner,null)!=platform::thread_id()) return null;
    return owner;
}
fn void release(Object** value)
{ if (*value) { (void)((Release)(*value).table[2])(*value); *value=null; } }
struct Apartment { bool owned; }
fn void? Apartment.open(&self)
{
    int status=api.init(null,2);
    if (status>=0) { self.owned=true; return; }
    if (status==CHANGED_MODE) return svc::APARTMENT_MISMATCH~;
    return svc::NATIVE_FAILED~;
}
fn void Apartment.close(&self) { if (self.owned) { api.done(); self.owned=false; } }
fn void? wide(String value,ushort[] output)
{
    int count=value.len ? api.to16(65001,8,value.ptr,(int)value.len,null,0) : 0;
    if ((value.len && count<=0) || count<0) return svc::NATIVE_FAILED~;
    if ((sz)count>=output.len) return svc::CAPACITY~;
    if (count && api.to16(65001,8,value.ptr,(int)value.len,output.ptr,count)!=count) return svc::NATIVE_FAILED~;
    output[count]=0;
}
fn void? copy_path(ushort* source,svc::Path* output)
{
    if (!source) return svc::NATIVE_FAILED~;
    uint length=0; while (length<=svc::PATH_LIMIT && source[length]) length++;
    if (length>svc::PATH_LIMIT) return svc::CAPACITY~;
    int needed=length ? api.to8(65001,128,source,(int)length,null,0,null,null) : 0;
    if (needed<=0) return svc::NATIVE_FAILED~;
    if (needed>svc::PATH_LIMIT) return svc::CAPACITY~;
    svc::Path staged={.length=(uint)needed};
    if (api.to8(65001,128,source,(int)length,&staged.bytes[0],needed,null,null)!=needed) return svc::NATIVE_FAILED~;
    (void)staged.value()!; *output=staged;
}
