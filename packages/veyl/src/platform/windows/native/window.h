#pragma once
#include <stdint.h>

typedef struct NativeWindow NativeWindow;
enum { INPUT_CAPACITY = 128 };
enum { INPUT_MOVE = 1, INPUT_PRESS, INPUT_RELEASE, INPUT_WHEEL, INPUT_CANCEL,
       INPUT_KEY_DOWN, INPUT_KEY_UP, INPUT_FOCUS_IN, INPUT_FOCUS_OUT, INPUT_RESIZE, INPUT_TEXT,
       INPUT_COMPOSITION_START, INPUT_COMPOSITION_UPDATE, INPUT_COMPOSITION_COMMIT, INPUT_COMPOSITION_END };
enum { INPUT_KEY_NONE, INPUT_KEY_TAB, INPUT_KEY_ENTER, INPUT_KEY_SPACE, INPUT_KEY_ESCAPE,
       INPUT_KEY_LEFT, INPUT_KEY_RIGHT, INPUT_KEY_HOME, INPUT_KEY_END, INPUT_KEY_BACKSPACE,
       INPUT_KEY_DELETE, INPUT_KEY_A, INPUT_KEY_Z, INPUT_KEY_Y, INPUT_KEY_C, INPUT_KEY_V, INPUT_KEY_X };
enum { INPUT_SHIFT = 1, INPUT_CONTROL = 2, INPUT_ALT = 4 };
enum { INPUT_COMPOSITION_LIMIT = 2048 };
typedef struct { uint32_t length, anchor, caret; char storage[INPUT_COMPOSITION_LIMIT]; } CompositionText;
typedef struct {
    uint32_t kind;
    float x, y, delta;
    uint32_t key, modifiers, repeat, width, height, scalar;
    CompositionText composition;
} InputEvent;
typedef struct {
    uint32_t width, height;
    float mouse_x, mouse_y;
    uint32_t down, dirty, count, overflow, focused;
    InputEvent events[INPUT_CAPACITY];
} Input;
typedef struct { void* instance; void* window; } WindowHandles;
typedef struct { uint64_t tree, generation; uint32_t slot; } TextTarget;
typedef struct { TextTarget target; float x, y, width, height; uint32_t composing; } TextInput;

NativeWindow* platform_window_open(const char* title, uint32_t width, uint32_t height);
void platform_window_close(NativeWindow* window);
int platform_window_poll(NativeWindow* window, int wait, Input* input);
int platform_window_handles(NativeWindow* window, WindowHandles* handles);
void platform_window_invalidate(NativeWindow* window);
int platform_window_text_input(NativeWindow* window, const TextInput* settings);
uint64_t platform_ticks(void);
uint32_t platform_thread_id(void);
uint32_t platform_input_fact(uint32_t index);
