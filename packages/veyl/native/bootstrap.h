#pragma once
#include <stdint.h>

typedef struct Bootstrap Bootstrap;
typedef struct { float x, y, width, height, r, g, b, a; } Quad;
typedef struct {
    uint32_t width, height;
    float mouse_x, mouse_y;
    uint32_t pressed, released, down, dirty;
} Input;

Bootstrap* bootstrap_open(const char* title, uint32_t width, uint32_t height);
void bootstrap_close(Bootstrap* app);
int bootstrap_poll(Bootstrap* app, int wait, Input* input);
int bootstrap_draw(Bootstrap* app, const Quad* quads, uint32_t count);
void bootstrap_title(Bootstrap* app, const char* title);
uint32_t bootstrap_errors(Bootstrap* app);
uint64_t bootstrap_ticks(void);
