#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <objbase.h>
#include <uiautomationcore.h>
#include <stdio.h>
#include <stddef.h>
#include "../../../native/accessibility/include/accessibility.h"
int main(void){
 const uint32_t facts[]={2,sizeof(A11yRange),sizeof(A11yNode),sizeof(A11ySnapshot),sizeof(A11yRequest),sizeof(A11yTarget),sizeof(A11yStatus),
 offsetof(A11yNode,states),offsetof(A11yNode,numbers),offsetof(A11yNode,indices),offsetof(A11yNode,strings),offsetof(A11yNode,bounds),offsetof(A11yNode,anchor),offsetof(A11yNode,focus),
 offsetof(A11ySnapshot,nodes),offsetof(A11ySnapshot,relations),offsetof(A11ySnapshot,text),offsetof(A11ySnapshot,characters),
 offsetof(A11yRequest,number),offsetof(A11yRequest,anchor),offsetof(A11yRequest,focus),offsetof(A11yRequest,value),offsetof(A11yTarget,wake),256,65536,8192,256,2048,128};
 for(uint32_t i=0;i<sizeof(facts)/sizeof(*facts);i++)if(ptah_accessibility_fact(i)!=facts[i]){fprintf(stderr,"A11Y ABI mismatch %u\n",i);return 1;}
 _Static_assert(WM_GETOBJECT==0x3d && WM_NCDESTROY==0x82 && WM_SETFOCUS==7 && WM_KILLFOCUS==8,"Pinned adapter message values match SDK");
 _Static_assert(WM_ENTERMENULOOP==0x211 && WM_EXITMENULOOP==0x212 && WM_ENTERSIZEMOVE==0x231 && WM_EXITSIZEMOVE==0x232,"Pinned adapter focus-loop messages match SDK");
 _Static_assert(ProviderOptions_ServerSideProvider==2 && ProviderOptions_UseComThreading==0x20,"Pinned provider advertises ServerSideProvider without COM-threading opt-in");
 puts("Accessibility V212 C/Rust packet sizes/offsets and SDK message facts passed; no provider instantiated");return 0;
}
