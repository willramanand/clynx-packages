// Independently authored C packet facts for the private path bridge.
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
typedef struct {float x,y;} Point;
typedef struct {uint32_t kind;Point a,b,c;} Command;
typedef struct {uint32_t abi,style,fill_rule,start_cap,end_cap,join;float width,tolerance,miter_limit,transform[6];uint32_t dash_count;float dashes[64];} Options;
typedef struct {uint32_t abi,triangles;float x,y,width,height;} Info;
typedef struct {Point a,b,c;} Triangle;
_Static_assert(sizeof(Command)==28,"command bytes");
_Static_assert(sizeof(Options)==320,"options bytes");
_Static_assert(offsetof(Options,dash_count)==60 && offsetof(Options,dashes)==64,"dash offsets");
_Static_assert(sizeof(Info)==24 && sizeof(Triangle)==24,"output bytes");
__declspec(dllimport) uint32_t ptah_path_build(const Command*,uint32_t,const Options*,void**);
__declspec(dllimport) uint32_t ptah_path_info(const void*,Info*);
__declspec(dllimport) void ptah_path_free(void*);
int main(void) {
    uint32_t old=1;void* output=(void*)(uintptr_t)0x1234;
    if(ptah_path_build(NULL,0,(const Options*)&old,&output)!=1 || output!=(void*)(uintptr_t)0x1234)return 1;
    Options valid={.abi=2,.width=1,.tolerance=0.1f,.miter_limit=4,.transform={1,0,0,1,0,0}};
    if(ptah_path_build(NULL,0,&valid,&output)!=0)return 2;
    Info info={0};if(ptah_path_info(output,&info)!=0 || info.abi!=2 || info.triangles)return 3;
    ptah_path_free(output);puts("Path ABI2 C/Rust packet sizes/offsets, old short-version guard and empty output passed");return 0;
}
