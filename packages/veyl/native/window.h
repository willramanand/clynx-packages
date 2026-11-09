#pragma once
#include <stdint.h>

typedef struct NativeWindow NativeWindow;
typedef struct {
    uint32_t width, height;
    float mouse_x, mouse_y;
    uint32_t pressed, released, down, dirty;
    float wheel_delta, wheel_x, wheel_y;
} Input;
typedef struct { void* instance; void* window; } WindowHandles;

NativeWindow* platform_window_open(const char* title, uint32_t width, uint32_t height);
void platform_window_close(NativeWindow* window);
int platform_window_poll(NativeWindow* window, int wait, Input* input);
int platform_window_handles(NativeWindow* window, WindowHandles* handles);
void platform_window_invalidate(NativeWindow* window);
uint64_t platform_ticks(void);
uint32_t platform_thread_id(void);
uint32_t platform_input_fact(uint32_t index);
