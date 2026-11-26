// Own hidden helper only; synthetic WM_POWERBROADCAST messages never request
// system sleep/resume or change the user's power settings.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdlib.h>
#include <stdio.h>
static unsigned waits;
static DWORD WINAPI power_wait(DWORD count,const HANDLE* handles,DWORD timeout,DWORD wake,DWORD flags){
    (void)count;(void)handles;(void)timeout;(void)wake;(void)flags;waits++;return WAIT_TIMEOUT;
}
#define MsgWaitForMultipleObjectsEx power_wait
#include "../../../src/platform/windows/native/window.c"
#undef MsgWaitForMultipleObjectsEx
static void require(int valid,unsigned code){if(!valid){fprintf(stderr,"POWER ADAPTER FAILED: %u\n",code);exit((int)code);}}
static DWORD WINAPI wrong_thread(void* context){return (DWORD)(platform_power_count(context)==-2 && platform_power_next(context)==0);}
int main(void){
    PowerSource* a=platform_power_open();PowerSource* b=platform_power_open();require(a&&b,1);
    HWND a_window=a->window,b_window=b->window;
    require(IsWindow(a_window)&&IsWindow(b_window)&&!IsWindowVisible(a_window)&&GetWindowThreadProcessId(a_window,NULL)==GetCurrentThreadId(),2);
    require(!power_pending()&&!platform_power_count(a),3);
    require(SendMessageW(a_window,WM_POWERBROADCAST,PBT_APMRESUMESUSPEND,0)==TRUE,4);
    require(SendMessageW(a_window,WM_POWERBROADCAST,PBT_POWERSETTINGCHANGE,0)==TRUE&&!platform_power_count(a),5);
    require(SendMessageW(a_window,WM_POWERBROADCAST,PBT_APMSUSPEND,0)==TRUE,6);
    require(SendMessageW(a_window,WM_POWERBROADCAST,PBT_APMRESUMEAUTOMATIC,0)==TRUE,7);
    require(power_pending()&&platform_power_count(a)==2&&!platform_power_count(b),8);
    require(platform_power_next(a)==1&&platform_power_next(a)==2&&!platform_power_next(a)&&!power_pending(),9);
    HANDLE worker=CreateThread(NULL,0,wrong_thread,a,0,NULL);require(worker!=NULL,10);
    require(WaitForSingleObject(worker,5000)==WAIT_OBJECT_0,11);DWORD result=0;
    require(GetExitCodeThread(worker,&result)&&result==1,12);CloseHandle(worker);
    for(unsigned i=0;i<POWER_QUEUE_LIMIT+1;i++)SendMessageW(a_window,WM_POWERBROADCAST,i%2?PBT_APMRESUMEAUTOMATIC:PBT_APMSUSPEND,0);
    require(platform_power_count(a)==-1&&platform_power_count(a)==POWER_QUEUE_LIMIT,13);
    for(unsigned i=0;i<POWER_QUEUE_LIMIT;i++)require(platform_power_next(a)==(i%2?2:1),14);
    require(!power_pending()&&!platform_power_count(a),15);
    // A real hidden native owner exercises its existing auxiliary pump. A wait
    // spy proves pending/sent and queued helper events yield back to C3 even
    // when the caller requested an infinite wait, without timing assumptions.
    WindowOptions options={.width=64,.height=64,.title_length=5};memcpy(options.title,"power",5);
    NativeWindow* owner=platform_window_open_options(&options);require(owner!=NULL,21);
    Input* input=calloc(1,sizeof(*input));require(input!=NULL,22);
    require(platform_window_poll_timeout(owner,0,0,input)==1&&!owner->input.dirty,23);
    waits=0;require(platform_window_poll_timeout(owner,1,INFINITE,input)==1&&waits==1,24);
    SendMessageW(a_window,WM_POWERBROADCAST,PBT_APMSUSPEND,0);
    waits=0;require(platform_window_poll_timeout(owner,1,INFINITE,input)==1&&!waits&&platform_power_next(a)==1,25);
    require(PostMessageW(b_window,WM_POWERBROADCAST,PBT_APMRESUMEAUTOMATIC,0),16);
    waits=0;require(platform_window_poll_timeout(owner,1,INFINITE,input)==1&&!waits,17);
    require(power_pending()&&platform_power_count(b)==1&&platform_power_next(b)==2,18);
    SendMessageW(a_window,WM_POWERBROADCAST,PBT_APMSUSPEND,0);
    waits=0;require(platform_window_poll_timeout(owner,1,INFINITE,input)==1&&!waits&&power_pending(),27);
    platform_power_close(a);require(!IsWindow(a_window)&&IsWindow(b_window)&&!power_pending(),19);
    waits=0;require(platform_window_poll_timeout(owner,1,INFINITE,input)==1&&waits==1,28);
    platform_window_close(owner);free(input);require(!owned_windows,26);
    platform_power_close(b);require(!IsWindow(b_window)&&!power_sources&&!power_pending(),20);
    puts("Power native own-hidden adapter passed: suspend/automatic-resume mapping, ignored messages, FIFO, independent sources, overflow, wrong thread, pending/queued helper infinite-wait yield, pending source retirement restores waits and balanced notification/window cleanup; no actual sleep");return 0;
}
