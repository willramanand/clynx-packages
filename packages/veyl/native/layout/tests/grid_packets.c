/* Independent C facts for the private rich layout ABI2. Retained proof ABI is separate. */
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#include <assert.h>
typedef struct {uint32_t kind;float value;} Value;
typedef struct {Value left,top,right,bottom;} Edges;
typedef struct {uint32_t kind;int32_t value;} Placement;
typedef struct {Value min,max;} Track;
typedef struct {Track entries[16];uint32_t count;} Tracks;
typedef struct {
 uint32_t display,direction,wrap,position,overflow_x,overflow_y;
 uint32_t align_items,align_self,align_content,justify_content;
 uint32_t columns,rows,column_min,row_min;
 Value width,height,min_width,min_height,max_width,max_height,basis;
 Edges margin,inset,padding,border;Value gap_x,gap_y;
 float scrollbar_width,grow,shrink,aspect_ratio;uint32_t has_aspect_ratio;
 Placement column_start,column_end,row_start,row_end;
 Tracks grid_columns,grid_rows,auto_columns,auto_rows;
 uint32_t grid_enabled,grid_flow,justify_items,justify_self;
} Style;
typedef struct {uint32_t parent;Style style;} Node;
typedef struct {float x,y,width,height;} Bounds;
typedef struct {uint32_t width_kind,height_kind;float width,height;} Space;
typedef struct {uint32_t node,known_mask,width_kind,height_kind;float known_width,known_height,available_width,available_height;} Measure;
typedef struct {float width,height;} Size;
typedef int32_t (*MeasureFn)(const Measure*,Size*,void*);
__declspec(dllimport) uint32_t gpui_c3_layout_abi(uint32_t);
__declspec(dllimport) int32_t gpui_c3_layout_compute_v2(uint32_t,const Node*,uint32_t,const Space*,MeasureFn,void*,Bounds*,uint32_t);
_Static_assert(sizeof(Track)==16 && sizeof(Tracks)==260,"copied track packet");
_Static_assert(sizeof(Style)==1364 && sizeof(Node)==1368,"rich ABI2 node packet");
_Static_assert(offsetof(Node,style.grid_columns)==312 && offsetof(Node,style.justify_self)==1364,"appended grid fields");
static int32_t unused_measure(const Measure* input,Size* output,void* context){(void)input;(void)output;(void)context;assert(0);return 1;}
int main(void){
 assert(gpui_c3_layout_abi(0)==2 && gpui_c3_layout_abi(1)==sizeof(Node) && gpui_c3_layout_abi(3)==sizeof(Style));
 assert(gpui_c3_layout_abi(11)==sizeof(Track) && gpui_c3_layout_abi(12)==sizeof(Tracks));
 assert(gpui_c3_layout_abi(13)==offsetof(Node,style.grid_columns) && gpui_c3_layout_abi(14)==offsetof(Node,style.justify_self));
 assert(gpui_c3_layout_compute_v2(1,(Node*)(uintptr_t)1,UINT32_MAX,(Space*)(uintptr_t)1,NULL,(void*)(uintptr_t)1,(Bounds*)(uintptr_t)1,UINT32_MAX)==1);
 Node node={0};node.parent=UINT32_MAX;node.style.padding.left.kind=node.style.padding.top.kind=node.style.padding.right.kind=node.style.padding.bottom.kind=1;
 node.style.border=node.style.padding;node.style.gap_x.kind=node.style.gap_y.kind=1;
 node.style.grid_columns.count=17;
 Space space={0,0,100,100};Bounds result={19,23,29,31},before=result;
 assert(gpui_c3_layout_compute_v2(2,&node,1,&space,unused_measure,(void*)(uintptr_t)1,&result,1)==1);
 assert(memcmp(&result,&before,sizeof(result))==0);
 node.style.grid_columns.count=0;node.style.grid_enabled=2;
 assert(gpui_c3_layout_compute_v2(2,&node,1,&space,unused_measure,(void*)(uintptr_t)1,&result,1)==1 && memcmp(&result,&before,sizeof(result))==0);
 puts("Grid rich ABI2 C/Rust packet facts, version-first admission and invalid-description output atomicity passed");return 0;
}
