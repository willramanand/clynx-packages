/* Bounded real hidden-window observation. One application-owned thread message;
 * no keyboard/mouse injection, foreground activation or desktop settings. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "../../../src/platform/windows/native/window.c"
static uint64_t cpu_time(void) {
    FILETIME created, exited, kernel, user;
    if (!GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user)) return UINT64_MAX;
    ULARGE_INTEGER k = {.LowPart=kernel.dwLowDateTime,.HighPart=kernel.dwHighDateTime};
    ULARGE_INTEGER u = {.LowPart=user.dwLowDateTime,.HighPart=user.dwHighDateTime};
    return k.QuadPart + u.QuadPart;
}
int main(int argc,char** argv) {
    int observe = argc==2 && !strcmp(argv[1],"--observe");
    if(argc>1 && !observe)return 2;
    WindowOptions options={.width=64,.height=64};
    const char title[]="GPUI hidden owned-thread idle check";
    memcpy(options.title,title,sizeof(title)-1);options.title_length=sizeof(title)-1;
    NativeWindow* app=platform_window_open_options(&options);
    if(!app)return 3;
    Input* input=calloc(1,sizeof(*input));int result=0;
    if(!input){platform_window_close(app);return 4;}
    WindowState state;
    if(platform_window_state(app,&state)!=1 || (state.flags&(WINDOW_VISIBLE|WINDOW_ACTIVE))){result=5;goto done;}
    for(unsigned i=0;i<4;i++)if(platform_window_poll_timeout(app,0,0,input)!=1){result=6;goto done;}
    const UINT seed=WM_APP+0x643;
    if(!PostThreadMessageW(GetCurrentThreadId(),seed,0,0)){result=7;goto done;}
    uint64_t start=GetTickCount64(),cpu_start=cpu_time();unsigned polls=0,rapid=0,events=0;
    if(cpu_start==UINT64_MAX){result=11;goto done;}
    while(GetTickCount64()-start<300) {
        uint64_t before=GetTickCount64();
        if(platform_window_poll_timeout(app,1,50,input)!=1){result=8;goto done;}
        polls++;if(GetTickCount64()-before<5)rapid++;events+=input->count;
    }
    uint64_t elapsed=GetTickCount64()-start,cpu_end=cpu_time();
    if(cpu_end==UINT64_MAX || cpu_end<cpu_start){result=11;goto done;}
    uint64_t cpu=cpu_end-cpu_start;
    MSG leftover;int seeded_left=PeekMessageW(&leftover,(HWND)-1,seed,seed,PM_NOREMOVE)!=0;
    if(platform_window_state(app,&state)!=1 || (state.flags&(WINDOW_VISIBLE|WINDOW_ACTIVE))){result=9;goto done;}
    printf("NATIVE_IDLE {\"elapsed_ms\":%llu,\"cpu_100ns\":%llu,\"polls\":%u,\"rapid_polls_under_5ms\":%u,\"events\":%u,\"seeded_thread_message_left\":%s,\"visible\":false,\"active\":false}\n",(unsigned long long)elapsed,(unsigned long long)cpu,polls,rapid,events,seeded_left?"true":"false");
    if(!observe && (seeded_left || polls>10 || rapid>2 || events))result=10;
done:
    free(input);platform_window_close(app);return result;
}
