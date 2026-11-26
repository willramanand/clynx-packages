// Only fixture-owned hidden/inactive HWNDs. Never sends user input or session shutdown.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <commctrl.h>
#include <stdlib.h>
#include <wchar.h>

typedef struct CloseProbe { HWND windows[2]; DWORD thread; unsigned observed[2],depth; } CloseProbe;
static const wchar_t* const titles[2]={L"GPUI native close callback probe zero",L"GPUI native close callback probe one"};
static int owned(CloseProbe* probe,unsigned index) {
    DWORD process=0;wchar_t title[96];
    if(!probe||index>1||GetCurrentThreadId()!=probe->thread)return 0;
    HWND window=probe->windows[index];
    if(!IsWindow(window)||GetWindowThreadProcessId(window,&process)!=probe->thread||process!=GetCurrentProcessId())return 0;
    return GetWindowTextW(window,title,96)>0&&wcscmp(title,titles[index])==0&&!IsWindowVisible(window)&&GetActiveWindow()!=window;
}
static LRESULT CALLBACK watch(HWND window,UINT message,WPARAM wp,LPARAM lp,UINT_PTR id,DWORD_PTR data) {
    CloseProbe* probe=(CloseProbe*)data;unsigned index=(unsigned)id-1;
    probe->depth++;
    if(message==WM_CLOSE)probe->observed[index]++;
    LRESULT result=DefSubclassProc(window,message,wp,lp);
    probe->depth--;
    if(message==WM_NCDESTROY)RemoveWindowSubclass(window,watch,id);
    return result;
}
void* gpui_host_close_probe_start(void* first,void* second) {
    CloseProbe* probe=(CloseProbe*)calloc(1,sizeof(CloseProbe));if(!probe)return NULL;
    probe->windows[0]=(HWND)first;probe->windows[1]=(HWND)second;probe->thread=GetCurrentThreadId();
    if(first==second||!owned(probe,0)||!owned(probe,1)){free(probe);return NULL;}
    for(unsigned i=0;i<2;i++)if(!SetWindowSubclass(probe->windows[i],watch,(UINT_PTR)i+1,(DWORD_PTR)probe)) {
        for(unsigned j=0;j<i;j++)RemoveWindowSubclass(probe->windows[j],watch,(UINT_PTR)j+1);
        free(probe);return NULL;
    }
    return probe;
}
int gpui_host_close_probe_post(void* value,unsigned index,unsigned count) {
    CloseProbe* probe=(CloseProbe*)value;
    if(!owned(probe,index)||!count||count>2||probe->depth)return 0;
    for(unsigned i=0;i<count;i++)if(!PostMessageW(probe->windows[index],WM_CLOSE,0,0))return 0;
    return 1;
}
unsigned gpui_host_close_probe_observed(void* value,unsigned index) {
    CloseProbe* probe=(CloseProbe*)value;
    return probe&&index<2&&GetCurrentThreadId()==probe->thread?probe->observed[index]:0;
}
int gpui_host_close_probe_callback(void* value,unsigned index) {
    CloseProbe* probe=(CloseProbe*)value;
    return owned(probe,index)&&!probe->depth&&probe->observed[index]>0;
}
int gpui_host_close_probe_live(void* value,unsigned index) {return owned((CloseProbe*)value,index);}
int gpui_host_close_probe_finish(void* value) {
    CloseProbe* probe=(CloseProbe*)value;
    if(!probe||GetCurrentThreadId()!=probe->thread||probe->depth||IsWindow(probe->windows[0])||IsWindow(probe->windows[1]))return 0;
    free(probe);return 1;
}
