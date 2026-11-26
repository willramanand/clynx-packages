/* Real hidden HWNDs and synthetic messages addressed only to this process.
 * No ExitWindowsEx, shutdown/logoff request, input injection or visible UI. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "../../../src/platform/windows/native/window.c"

static int hidden(NativeWindow* window) {
    WindowState state;
    return platform_window_state(window,&state)==1 &&
        !(state.flags&(WINDOW_VISIBLE|WINDOW_ACTIVE)) && IsWindow(window->window);
}
static int session_send(NativeWindow* window,UINT message,WPARAM ending,LPARAM reason,LRESULT expected) {
    DWORD_PTR result=0;
    return SendMessageTimeoutW(window->window,message,ending,reason,
        SMTO_ABORTIFHUNG|SMTO_BLOCK,500,&result) && (LRESULT)result==expected;
}
static DWORD WINAPI scenario(void* context) {
    unsigned closing=(unsigned)(uintptr_t)context;
    WindowOptions options={.width=64,.height=64};
    const char title[]="GPUI hidden synthetic session check";
    memcpy(options.title,title,sizeof(title)-1);options.title_length=sizeof(title)-1;
    NativeWindow* windows[2]={0};HWND handles[2]={0};
    Input* input=calloc(1,sizeof(*input));DWORD result=0;MSG message;
#define REQUIRE(test,code) do {if(!(test)){result=(code);goto done;}} while(0)
    REQUIRE(input,10);
    REQUIRE(!thread_quit_requested&&!owned_windows,11);
    for(unsigned i=0;i<2;i++) {
        windows[i]=platform_window_open_options(&options);
        REQUIRE(windows[i],12);handles[i]=windows[i]->window;
        REQUIRE(hidden(windows[i]),13);
        REQUIRE(platform_window_poll_timeout(windows[i],0,0,input)==1,14);
    }
    REQUIRE(session_send(windows[0],WM_QUERYENDSESSION,0,ENDSESSION_LOGOFF,TRUE),15);
    REQUIRE(session_send(windows[1],WM_QUERYENDSESSION,0,0,TRUE),16);
    REQUIRE(!thread_quit_requested&&!PeekMessageW(&message,NULL,WM_QUIT,WM_QUIT,PM_NOREMOVE),17);
    REQUIRE(session_send(windows[0],WM_ENDSESSION,FALSE,ENDSESSION_LOGOFF,0),18);
    REQUIRE(session_send(windows[1],WM_ENDSESSION,FALSE,0,0),19);
    REQUIRE(!thread_quit_requested&&!PeekMessageW(&message,NULL,WM_QUIT,WM_QUIT,PM_NOREMOVE),20);
    for(unsigned i=0;i<2;i++) {
        REQUIRE(platform_window_poll_timeout(windows[i],0,0,input)==1,21);
        REQUIRE(!windows[i]->pending_close&&hidden(windows[i]),22);
    }
    /* The ending window and the first owner released both vary by case. */
    REQUIRE(session_send(windows[closing],WM_ENDSESSION,TRUE,ENDSESSION_LOGOFF,0),23);
    REQUIRE(thread_quit_requested,24);
    REQUIRE(PeekMessageW(&message,NULL,WM_QUIT,WM_QUIT,PM_REMOVE)&&
        message.message==WM_QUIT&&!message.hwnd&&!message.wParam,25);
    REQUIRE(session_send(windows[1-closing],WM_ENDSESSION,TRUE,0,0),26);
    REQUIRE(session_send(windows[closing],WM_ENDSESSION,TRUE,ENDSESSION_LOGOFF,0),27);
    REQUIRE(session_send(windows[1-closing],WM_ENDSESSION,FALSE,0,0),28);
    REQUIRE(thread_quit_requested&&!PeekMessageW(&message,NULL,WM_QUIT,WM_QUIT,PM_REMOVE),29);
    for(unsigned i=0;i<2;i++) {
        input->width=777;
        REQUIRE(platform_window_poll_timeout(windows[i],0,0,input)==0&&input->width==777,30);
        REQUIRE(!windows[i]->closed&&!windows[i]->pending_close&&hidden(windows[i]),31);
    }
    platform_window_close(windows[closing]);windows[closing]=NULL;
    REQUIRE(!IsWindow(handles[closing])&&IsWindow(handles[1-closing]),32);
    REQUIRE(owned_windows==windows[1-closing]&&!owned_windows->next_owned,33);
    REQUIRE(platform_window_poll_timeout(windows[1-closing],0,0,input)==0,34);
    platform_window_close(windows[1-closing]);windows[1-closing]=NULL;
    REQUIRE(!owned_windows&&!IsWindow(handles[0])&&!IsWindow(handles[1]),35);
done:
    for(unsigned i=0;i<2;i++)if(windows[i])platform_window_close(windows[i]);
    free(input);
#undef REQUIRE
    return result;
}
int main(void) {
    for(unsigned closing=0;closing<2;closing++) {
        HANDLE worker=CreateThread(NULL,0,&scenario,(void*)(uintptr_t)closing,0,NULL);
        if(!worker)return 2;
        if(WaitForSingleObject(worker,5000)!=WAIT_OBJECT_0){CloseHandle(worker);return 3;}
        DWORD code=0;int exited=GetExitCodeThread(worker,&code);CloseHandle(worker);
        if(!exited)return 4;
        if(code){fprintf(stderr,"Native session case %u failed: %lu\n",closing,(unsigned long)code);return (int)code;}
    }
    puts("NATIVE_SESSION {\"hidden_windows_per_case\":2,\"fresh_thread_cases\":2,\"query_accepted\":true,\"cancel_preserved\":true,\"thread_quit_exactly_once\":true,\"both_polls_stopped\":true,\"close_either_cleanup\":true,\"os_shutdown_requested\":false}");
    return 0;
}
