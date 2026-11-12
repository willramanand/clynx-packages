#pragma once
/* Included only after NativeWindow/on_thread. No dependency on Rust symbols:
   the checked C3 boundary transfers a provider plus explicit private hooks. */
static const WCHAR a11y_token_property[]=L"GPUI.C3.Accessibility.Generation";
enum { WINDOW_A11Y_WAKE=WM_APP+0x4A1 };
static volatile LONG64 accessibility_generation;
static volatile LONG accessibility_exhausted;
static int a11y_post(uintptr_t target,uint64_t generation,uint64_t identity,uint32_t message) {
    HWND window=(HWND)target;
    // Rust serializes this check/post with target retirement. Never inspect
    // window userdata from a UIA thread; this function only posts copied IDs.
    if ((uintptr_t)GetPropW(window,a11y_token_property)!=(uintptr_t)generation) return 0;
    return PostMessageW(window,message,(WPARAM)generation,(LPARAM)identity)?1:-1;
}
static void retire_accessibility(NativeWindow* app,HWND window) {
    const void* provider=app->a11y_provider;A11yRelease release=app->a11y_release;
    app->a11y_provider=NULL;app->a11y_release=NULL;app->a11y_message=NULL;
    // Release first revokes the Rust wake target under its posting mutex.
    if (provider && release) app->a11y_serial=release(provider);
    if (window && app->a11y_generation && (uintptr_t)GetPropW(window,a11y_token_property)==app->a11y_generation)
        RemovePropW(window,a11y_token_property);
}
int platform_window_accessibility_get(NativeWindow* app,const void** provider,A11yTarget* target,uint64_t* serial,int prepare) {
    if (!on_thread(app)||!provider||!target||!serial) return -1;
    if (app->closed||!app->window) return 0;
    if (prepare && !app->a11y_provider) {
        if (InterlockedCompareExchange(&accessibility_exhausted,0,0)) return -1;
        LONG64 generation=InterlockedIncrement64(&accessibility_generation);
        if (generation<=0) {InterlockedExchange(&accessibility_exhausted,1);return -1;}
        app->a11y_generation=(uint64_t)generation;
    }
    *provider=app->a11y_provider;*serial=app->a11y_serial;
    *target=(A11yTarget){(uintptr_t)app->window,app->identity,app->a11y_generation,app->a11y_serial,WINDOW_A11Y_WAKE,app->thread,app->input.focused!=0,0,a11y_post};return 1;
}
int platform_window_accessibility_attach(NativeWindow* app,uint64_t generation,const void* provider,A11yMessage message,A11yRelease release) {
    if (!on_thread(app)||app->closed||!app->window||!generation||generation!=app->a11y_generation||app->a11y_provider||!provider||!message||!release) return 0;
    if (!SetPropW(app->window,a11y_token_property,(HANDLE)(uintptr_t)generation)) return 0;
    app->a11y_provider=provider;app->a11y_message=message;app->a11y_release=release;return 1;
}
int platform_window_accessibility_clear(NativeWindow* app) {
    if (!on_thread(app)) return -1;if(app->closed||!app->window)return 0;
    retire_accessibility(app,app->window);return 1;
}
static int accessibility_wake(NativeWindow* app,HWND window,UINT message,WPARAM wp,LPARAM lp) {
    if (message!=WINDOW_A11Y_WAKE)return 0;
    if (app->a11y_provider && !app->closed && app->window==window && (uint64_t)wp==app->a11y_generation &&
        (uint64_t)lp==app->identity && (uintptr_t)GetPropW(window,a11y_token_property)==app->a11y_generation) app->input.dirty=1;
    return 1; // Stale messages are consumed without touching input/callbacks.
}
