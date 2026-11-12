// Independent C packet facts for the private optional coverage-mask exports.
#include <stdint.h>
#include <stddef.h>
#include <stdlib.h>
#include <stdio.h>
typedef struct {float x,y;} Point;
typedef struct {Point a,b,c;} Triangle;
typedef struct {uint32_t abi;float scale,phase_x,phase_y;uint32_t max_width,max_height;} Options;
typedef struct {uint32_t abi;int32_t x,y;uint32_t width,height,bytes;} Info;
_Static_assert(sizeof(Options)==24 && offsetof(Options,max_width)==16,"AA options packet");
_Static_assert(sizeof(Info)==24 && sizeof(Triangle)==24,"AA output packet");
__declspec(dllimport) uint32_t gpui_path_aa_build(const Triangle*,uint32_t,const Options*,void**);
__declspec(dllimport) uint32_t gpui_path_aa_info(const void*,Info*);
__declspec(dllimport) uint32_t gpui_path_aa_copy(const void*,uint8_t*,uint32_t);
__declspec(dllimport) void gpui_path_aa_free(void*);
__declspec(dllimport) size_t gpui_path_aa_live(void);
int main(void){
    uint32_t old=77;void* output=(void*)(uintptr_t)0x1234;
    if(gpui_path_aa_build(NULL,0,(const Options*)&old,&output)!=1 || output!=(void*)(uintptr_t)0x1234)return 1;
    Triangle triangles[2]={{{0,0},{10,0},{10,10}},{{0,0},{10,10},{0,10}}};
    Options options={1,1,0.25f,0.25f,1,1};
    if(gpui_path_aa_build(triangles,2,&options,&output)!=2 || output!=(void*)(uintptr_t)0x1234)return 2;
    options.max_width=2048;options.max_height=1024;size_t baseline=gpui_path_aa_live();
    if(gpui_path_aa_build(triangles,2,&options,&output)!=0 || gpui_path_aa_live()!=baseline+1)return 3;
    Info info={0};if(gpui_path_aa_info(output,&info)!=0 || info.abi!=1 || info.bytes!=info.width*info.height)return 4;
    uint8_t* pixels=malloc(info.bytes);if(!pixels)return 5;for(uint32_t i=0;i<info.bytes;i++)pixels[i]=73;
    if(gpui_path_aa_copy(output,pixels,info.bytes-1)!=1)return 6;
    for(uint32_t i=0;i<info.bytes;i++)if(pixels[i]!=73)return 7;
    if(gpui_path_aa_copy(output,pixels,info.bytes)!=0)return 8;
    uint32_t partial=0;for(uint32_t i=0;i<info.bytes;i++)if(pixels[i]>0 && pixels[i]<255)partial++;
    free(pixels);gpui_path_aa_free(output);
    if(!partial || gpui_path_aa_live()!=baseline)return 9;
    puts("Path AA C packet facts, short-version/capacity/atomic-copy guards and partial coverage owner cleanup passed");return 0;
}
