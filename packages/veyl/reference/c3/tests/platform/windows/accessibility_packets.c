// Real private window ownership/message boundary, fake Win32 objects only.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
typedef struct {HWND window;HANDLE token;} Token;
static Token tokens[32];static unsigned posts,releases,messages;static int fail_prop,fail_post;
static HANDLE WINAPI a11y_getprop(HWND window,LPCWSTR name){(void)name;for(unsigned i=0;i<32;i++)if(tokens[i].window==window)return tokens[i].token;return NULL;}
static BOOL WINAPI a11y_setprop(HWND window,LPCWSTR name,HANDLE token){(void)name;if(fail_prop)return FALSE;for(unsigned i=0;i<32;i++)if(!tokens[i].window||tokens[i].window==window){tokens[i]=(Token){window,token};return TRUE;}return FALSE;}
static HANDLE WINAPI a11y_removeprop(HWND window,LPCWSTR name){(void)name;for(unsigned i=0;i<32;i++)if(tokens[i].window==window){HANDLE token=tokens[i].token;tokens[i]=(Token){0};return token;}return NULL;}
static BOOL WINAPI a11y_postmessage(HWND window,UINT message,WPARAM wp,LPARAM lp){(void)window;(void)message;(void)wp;(void)lp;posts++;return !fail_post;}
#define GetPropW a11y_getprop
#define SetPropW a11y_setprop
#define RemovePropW a11y_removeprop
#define PostMessageW a11y_postmessage
#define main controls_regression_main
#include "window_controls_packets.c"
#undef main
static uint64_t provider_release(const void* provider){require(provider!=NULL,71);releases++;return 8;}
static int provider_message(const void* provider,uint32_t msg,uintptr_t wp,intptr_t lp,intptr_t* result){(void)wp;(void)lp;require(provider!=NULL,72);messages++;if(msg==WM_GETOBJECT){*result=123;return 1;}return 0;}
int main(void){
    WindowOptions opts=options();NativeWindow* a=platform_window_open_options(&opts);require(a!=NULL,73);HWND hwnd=a->window;
    const void* provider=NULL;A11yTarget target={0};uint64_t serial=99;
    require(platform_window_accessibility_get(a,&provider,&target,&serial,0)==1&&!provider&&!target.generation&&!serial,74);
    require(platform_window_accessibility_get(a,&provider,&target,&serial,1)==1&&target.generation&&target.identity==a->identity&&target.focused==a->input.focused,75);
    const void* opaque=&serial;fail_prop=1;
    require(!platform_window_accessibility_attach(a,target.generation,opaque,provider_message,provider_release)&&!a->a11y_provider&&!releases,76);
    fail_prop=0;require(platform_window_accessibility_attach(a,target.generation,opaque,provider_message,provider_release),77);
    require(!platform_window_accessibility_attach(a,target.generation,opaque,provider_message,provider_release),78);
    require(target.wake(target.hwnd,target.generation,target.identity,target.message)==1&&posts==1,79);
    fail_post=1;require(target.wake(target.hwnd,target.generation,target.identity,target.message)==-1&&posts==2,80);fail_post=0;
    a->input.dirty=0;a->input.count=0;window_proc(hwnd,target.message,(WPARAM)target.generation,(LPARAM)target.identity);require(a->input.dirty&&!a->input.count,81);
    a->input.dirty=0;window_proc(hwnd,target.message,(WPARAM)(target.generation+1),(LPARAM)target.identity);require(!a->input.dirty,82);
    window_proc(hwnd,target.message,(WPARAM)target.generation,(LPARAM)(target.identity+1));require(!a->input.dirty,83);
    require(window_proc(hwnd,WM_GETOBJECT,0,0)==123&&messages==1,84);
    require(platform_window_accessibility_clear(a)==1&&releases==1&&!a->a11y_provider&&!a11y_getprop(hwnd,L"ignored"),85);
    require(target.wake(target.hwnd,target.generation,target.identity,target.message)==0&&posts==2,86);
    window_proc(hwnd,target.message,(WPARAM)target.generation,(LPARAM)target.identity);require(!a->input.dirty,87);
    A11yTarget replacement={0};require(platform_window_accessibility_get(a,&provider,&replacement,&serial,1)==1&&replacement.generation>target.generation&&replacement.demand==8,88);
    require(!platform_window_accessibility_attach(a,target.generation,opaque,provider_message,provider_release),89);
    require(platform_window_accessibility_attach(a,replacement.generation,opaque,provider_message,provider_release),90);
    // NCDESTROY uses the message HWND even when WM_DESTROY already cleared it.
    window_proc(hwnd,WM_DESTROY,0,0);require(!a->window,91);window_proc(hwnd,WM_NCDESTROY,0,0);
    require(releases==2&&!a->a11y_provider&&!a11y_getprop(hwnd,L"ignored"),92);
    require(replacement.wake(replacement.hwnd,replacement.generation,replacement.identity,replacement.message)==0,93);
    platform_window_close(a);require(releases==2,94);
    // Reused fake HWND cannot accept a prior generation's wake token.
    NativeWindow* b=platform_window_open_options(&opts);require(b!=NULL,95);
    require(platform_window_accessibility_get(b,&provider,&replacement,&serial,1)==1&&replacement.generation>target.generation,96);
    require(platform_window_accessibility_attach(b,replacement.generation,opaque,provider_message,provider_release),97);
    platform_window_close(b);require(releases==3&&!a11y_getprop((HWND)replacement.hwnd,L"ignored"),98);
    puts("Accessibility V212 fake native lifetime passed: token wake, stale recipient, attach rollback, clear and NCDESTROY; no UIA/window desktop calls");return 0;
}
