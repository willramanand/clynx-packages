module platform::windows::clipboard::images @private;
struct Packet {uint abi,length;char* bytes;}
extern fn int encode(uint abi,uint width,uint height,char* rgba,uint length,Packet* output) @cname("platform_clipboard_png");
extern fn void free(char* bytes) @cname("platform_clipboard_png_free");
extern fn uint fact(uint field) @cname("platform_clipboard_png_fact");
alias EncodeFn=fn int(uint,uint,uint,char*,uint,Packet*);alias FreeFn=fn void(char*);alias FactFn=fn uint(uint);
struct Api {EncodeFn encode;FreeFn free;FactFn fact;}
Api api={&encode,&free,&fact};
fn bool verify_abi(){uint[6] expected={1,(uint)Packet::size,(uint)$reflect(Packet.bytes).offset,512,4*1024*1024,4};if(!api.encode||!api.free||!api.fact)return false;foreach(i,value:expected)if(api.fact((uint)i)!=value)return false;return true;}
