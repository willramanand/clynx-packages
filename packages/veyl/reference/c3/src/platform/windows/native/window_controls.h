// Private native control ABI. Public applications use copied C3 values.
#pragma once
#include <stdint.h>
enum { WINDOW_POSITIONED=1, WINDOW_RESIZABLE=2, WINDOW_MINIMIZABLE=4,
       WINDOW_SHOW=8, WINDOW_FOCUS=16, WINDOW_TITLEBAR=32, WINDOW_CLOSE_REQUESTS=64, WINDOW_CLIENT_CHROME=128,
       WINDOW_NOT_MOVABLE=256,WINDOW_START_MAXIMIZED=4096,WINDOW_START_FULLSCREEN=8192 };
enum { WINDOW_NORMAL=0, WINDOW_DIALOG=1, WINDOW_POPUP=2 };
enum { WINDOW_ACTIVATE=0, WINDOW_MINIMIZE, WINDOW_MAXIMIZE, WINDOW_RESTORE,
       WINDOW_FULLSCREEN, WINDOW_SHOW_COMMAND, WINDOW_HIDE };
enum { WINDOW_VISIBLE=1, WINDOW_ACTIVE=2, WINDOW_MINIMIZED=4, WINDOW_MAXIMIZED=8, WINDOW_IS_FULLSCREEN=16 };
typedef struct {
    char title[256]; uint32_t title_length,kind,flags;
    int32_t x,y; uint32_t width,height,min_width,min_height;
    char display[128]; uint32_t display_length;
} WindowOptions;
typedef struct {
    int32_t x,y; uint32_t width,height;
    int32_t restore_x,restore_y; uint32_t restore_width,restore_height;
    uint32_t dpi,flags; uint64_t identity,close_sequence;
    char display[128]; uint32_t display_length;
    char title[256]; uint32_t title_length;
    uint32_t awareness;
} WindowState;
NativeWindow* platform_window_open_options(const WindowOptions* options);
int platform_window_state(NativeWindow* window,WindowState* output);
int platform_window_command(NativeWindow* window,uint32_t command);
int platform_window_title(NativeWindow* window,const char* title,uint32_t length);
int platform_window_resize(NativeWindow* window,uint32_t width,uint32_t height);
int platform_window_close_decision(NativeWindow* window,uint64_t identity,uint64_t sequence,int accept);
uint32_t platform_window_control_fact(uint32_t index);
// Read-only current thread awareness. Does not change process or thread policy.
uint32_t platform_window_thread_awareness(void);
int platform_window_set_cursor(NativeWindow* window,uint32_t style);
int platform_window_cursor(NativeWindow* window,uint32_t* style);

typedef struct {float x,y,width,height;uint32_t hit;} WindowChromeRegion;
typedef struct {uint32_t abi,width,height,dpi,count;WindowChromeRegion regions[32];} WindowChromeLayout;
typedef struct {uint32_t abi,mode,hover,pressed,ready,width,height,dpi,count;} WindowChromeStatus;
typedef struct {uint32_t abi,dark,corners,border_mode,border_rgb,caption_mode,caption_rgb,text_mode,text_rgb;} WindowFrameAppearance;
typedef struct {uint32_t abi,configured;WindowFrameAppearance requested;uint32_t accepted;} WindowFrameStatus;
int platform_window_chrome_set(NativeWindow*,const WindowChromeLayout*);
int platform_window_chrome_query(NativeWindow*,WindowChromeStatus*);
int platform_window_frame_set(NativeWindow*,const WindowFrameAppearance*,uint32_t*);
int platform_window_frame_query(NativeWindow*,WindowFrameStatus*);
uint32_t platform_window_chrome_fact(uint32_t);

typedef struct {uint32_t abi,configured,requested,available,accepted;} WindowBackgroundStatus;
int platform_window_background_set(NativeWindow*,uint32_t,WindowBackgroundStatus*);
int platform_window_background_query(NativeWindow*,WindowBackgroundStatus*);
uint32_t platform_window_background_fact(uint32_t);
