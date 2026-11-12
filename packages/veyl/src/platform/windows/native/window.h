#pragma once
#include <stdint.h>

typedef struct NativeWindow NativeWindow;
#ifndef WINDOW_MODAL_PACKET_DEFINED
#define WINDOW_MODAL_PACKET_DEFINED 1
typedef struct {uint32_t abi,width,height,dpi,flags;uint64_t revision;} WindowModalTick;
typedef int (*WindowModalCall)(void*,const WindowModalTick*);
#endif
enum { INPUT_CAPACITY = 128 };
enum { INPUT_MOVE = 1, INPUT_PRESS, INPUT_RELEASE, INPUT_WHEEL, INPUT_CANCEL,
       INPUT_KEY_DOWN, INPUT_KEY_UP, INPUT_FOCUS_IN, INPUT_FOCUS_OUT, INPUT_RESIZE, INPUT_TEXT,
       INPUT_COMPOSITION_START, INPUT_COMPOSITION_UPDATE, INPUT_COMPOSITION_COMMIT, INPUT_COMPOSITION_END, INPUT_TEXT_BOUNDARY, INPUT_KEYBOARD_LAYOUT, INPUT_MODIFIERS_CHANGED, INPUT_MODIFIERS_SYNC, INPUT_WHEEL_HORIZONTAL, INPUT_LEAVE, INPUT_FILE_ENTER, INPUT_FILE_PENDING, INPUT_FILE_SUBMIT, INPUT_FILE_EXIT, INPUT_PREFERENCES_CHANGED };
enum { INPUT_BUTTON_NONE, INPUT_BUTTON_LEFT, INPUT_BUTTON_RIGHT, INPUT_BUTTON_MIDDLE, INPUT_BUTTON_BACK, INPUT_BUTTON_FORWARD };
enum { INPUT_KEY_NONE, INPUT_KEY_TAB, INPUT_KEY_ENTER, INPUT_KEY_SPACE, INPUT_KEY_ESCAPE,
       INPUT_KEY_LEFT, INPUT_KEY_RIGHT, INPUT_KEY_HOME, INPUT_KEY_END, INPUT_KEY_BACKSPACE,
       INPUT_KEY_DELETE, INPUT_KEY_A, INPUT_KEY_Z, INPUT_KEY_Y, INPUT_KEY_C, INPUT_KEY_V, INPUT_KEY_X,
       INPUT_KEY_B, INPUT_KEY_D, INPUT_KEY_E, INPUT_KEY_F, INPUT_KEY_G, INPUT_KEY_H,
       INPUT_KEY_I, INPUT_KEY_J, INPUT_KEY_K, INPUT_KEY_L, INPUT_KEY_M, INPUT_KEY_N,
       INPUT_KEY_O, INPUT_KEY_P, INPUT_KEY_Q, INPUT_KEY_R, INPUT_KEY_S, INPUT_KEY_T,
       INPUT_KEY_U, INPUT_KEY_W, INPUT_KEY_ARROW_UP, INPUT_KEY_ARROW_DOWN, INPUT_KEY_PAGE_UP, INPUT_KEY_PAGE_DOWN,
       INPUT_KEY_INSERT, INPUT_KEY_PRINT_SCREEN, INPUT_KEY_PAUSE, INPUT_KEY_CAPS_LOCK, INPUT_KEY_NUM_LOCK, INPUT_KEY_SCROLL_LOCK,
       INPUT_KEY_DIGIT_0, INPUT_KEY_DIGIT_1, INPUT_KEY_DIGIT_2, INPUT_KEY_DIGIT_3, INPUT_KEY_DIGIT_4, INPUT_KEY_DIGIT_5,
       INPUT_KEY_DIGIT_6, INPUT_KEY_DIGIT_7, INPUT_KEY_DIGIT_8, INPUT_KEY_DIGIT_9, INPUT_KEY_F1, INPUT_KEY_F2,
       INPUT_KEY_F3, INPUT_KEY_F4, INPUT_KEY_F5, INPUT_KEY_F6, INPUT_KEY_F7, INPUT_KEY_F8,
       INPUT_KEY_F9, INPUT_KEY_F10, INPUT_KEY_F11, INPUT_KEY_F12, INPUT_KEY_F13, INPUT_KEY_F14,
       INPUT_KEY_F15, INPUT_KEY_F16, INPUT_KEY_F17, INPUT_KEY_F18, INPUT_KEY_F19, INPUT_KEY_F20,
       INPUT_KEY_F21, INPUT_KEY_F22, INPUT_KEY_F23, INPUT_KEY_F24,
       INPUT_KEY_OEM_1, INPUT_KEY_OEM_PLUS, INPUT_KEY_OEM_COMMA, INPUT_KEY_OEM_MINUS, INPUT_KEY_OEM_PERIOD, INPUT_KEY_OEM_2, INPUT_KEY_OEM_3, INPUT_KEY_OEM_4, INPUT_KEY_OEM_5, INPUT_KEY_OEM_6, INPUT_KEY_OEM_7, INPUT_KEY_OEM_8, INPUT_KEY_OEM_102, INPUT_KEY_NUMPAD_0, INPUT_KEY_NUMPAD_1, INPUT_KEY_NUMPAD_2, INPUT_KEY_NUMPAD_3, INPUT_KEY_NUMPAD_4, INPUT_KEY_NUMPAD_5, INPUT_KEY_NUMPAD_6, INPUT_KEY_NUMPAD_7, INPUT_KEY_NUMPAD_8, INPUT_KEY_NUMPAD_9, INPUT_KEY_NUMPAD_MULTIPLY, INPUT_KEY_NUMPAD_ADD, INPUT_KEY_NUMPAD_SEPARATOR, INPUT_KEY_NUMPAD_SUBTRACT, INPUT_KEY_NUMPAD_DECIMAL, INPUT_KEY_NUMPAD_DIVIDE, INPUT_KEY_NUMPAD_ENTER, INPUT_KEY_MODIFIER_SHIFT, INPUT_KEY_MODIFIER_CONTROL, INPUT_KEY_MODIFIER_ALT, INPUT_KEY_MODIFIER_SUPER, INPUT_KEY_MODIFIER_FUNCTION, INPUT_KEY_CONTEXT_MENU, INPUT_KEY_ABNT_C1 };
enum { INPUT_SHIFT = 1, INPUT_CONTROL = 2, INPUT_ALT = 4, INPUT_SUPER = 8, INPUT_FUNCTION = 16 };
enum { INPUT_COMPOSITION_LIMIT = 2048 };
typedef struct { uint32_t length, anchor, caret; char storage[INPUT_COMPOSITION_LIMIT]; } CompositionText;
enum { INPUT_KEY_TEXT_LIMIT = 256, INPUT_KEY_TEXT_NONE = 0, INPUT_KEY_TEXT_PREVIEW,
       INPUT_KEY_TEXT_PREFER_CHARACTER, INPUT_KEY_TEXT_REPLAY };
typedef struct { uint32_t mode, length; char storage[INPUT_KEY_TEXT_LIMIT]; } KeyText;
typedef struct { uint64_t window, sequence; } KeyTicket;
typedef struct {uint32_t unit;float x,y;uint32_t touch_phase,source,enabled;} InputScroll;
enum {INPUT_SCROLL_LINES,INPUT_SCROLL_PIXELS};
enum {INPUT_TOUCH_STARTED,INPUT_TOUCH_MOVED,INPUT_TOUCH_ENDED,INPUT_TOUCH_CANCELLED};
enum {INPUT_SCROLL_POINTER,INPUT_SCROLL_TOUCH};
typedef struct {
    uint32_t kind;
    float x, y, delta;
    uint32_t key, modifiers, repeat, width, height, scalar;
    CompositionText composition;
    KeyText key_text;
    KeyTicket key_ticket;
    uint32_t button,pressed_button;
    uint64_t click_count;
    uint64_t file_window,file_session; uint32_t file_first,file_count;
    InputScroll scroll;
} InputEvent;
typedef struct {
    uint32_t width, height;
    float mouse_x, mouse_y;
    uint32_t down, dirty, count, overflow, focused;
    InputEvent events[INPUT_CAPACITY];
    uint32_t file_count,file_used;
    struct {uint32_t offset,length;} file_spans[32];char file_bytes[65536];
} Input;
typedef struct { void* instance; void* window; } WindowHandles;
typedef struct { uint64_t tree, generation; uint32_t slot; } TextTarget;
typedef struct { TextTarget target; float x, y, width, height; uint32_t composing; } TextInput;

NativeWindow* platform_window_open(const char* title, uint32_t width, uint32_t height);
void platform_window_close(NativeWindow* window);
int platform_window_poll(NativeWindow* window, int wait, Input* input);
int platform_window_poll_timeout(NativeWindow* window, int wait, uint32_t timeout_ms, Input* input);
int platform_window_poll_wake(NativeWindow* window, int wait, uint32_t timeout_ms, void* signal, Input* input);
int platform_window_poll_modal(NativeWindow*,int,uint32_t,void*,Input*,WindowModalCall,void*,uint32_t*);
uint32_t platform_window_modal_fact(uint32_t);
int platform_window_key_decision(NativeWindow* window, uint64_t identity, uint64_t sequence, int consumed);
int platform_key_text_supported(void);
int platform_window_handles(NativeWindow* window, WindowHandles* handles);
int platform_window_client_extent(NativeWindow* window,uint32_t* width,uint32_t* height);
void platform_window_invalidate(NativeWindow* window);
int platform_window_text_input(NativeWindow* window, const TextInput* settings);
uint64_t platform_ticks(void);
uint32_t platform_thread_id(void);
uint32_t platform_input_fact(uint32_t index);
#include "window_controls.h"
#include "../../../../native/accessibility/include/accessibility.h"
int platform_window_accessibility_get(NativeWindow*,const void**,A11yTarget*,uint64_t*,int);
int platform_window_accessibility_attach(NativeWindow*,uint64_t,const void*,A11yMessage,A11yRelease);
int platform_window_accessibility_clear(NativeWindow*);

typedef struct {uint32_t abi,enabled;uint64_t window,session;uint32_t error,reserved;} WindowFileDropStatus;
int platform_window_file_drop_enable(NativeWindow*,uint32_t,WindowFileDropStatus*);
int platform_window_file_drop_status(NativeWindow*,WindowFileDropStatus*);
uint32_t platform_window_file_drop_fact(uint32_t);
