// Exact stock-cursor alias/fallback mapping from pinned GPUI Windows util.rs.
// Zed Industries, Apache-2.0. Handles are LR_SHARED stock resources, not owners.
#pragma once
static HCURSOR window_stock_cursor(uint32_t style) {
    if (style>20) return NULL;
    UINT id=32512; unsigned slot=0; // IDC_ARROW; unsupported source styles fall back.
    switch (style) {
    case 1: case 16: id=32513; slot=1; break; // IBeam / vertical text
    case 2: id=32515; slot=2; break;
    case 5: case 18: id=32649; slot=3; break; // PointingHand / DragLink
    case 6: case 7: case 8: case 14: id=32644; slot=4; break;
    case 9: case 10: case 11: case 15: id=32645; slot=5; break;
    case 12: id=32642; slot=6; break;
    case 13: id=32643; slot=7; break;
    case 17: id=32648; slot=8; break;
    default: break;
    }
    static __declspec(thread) HCURSOR cache[9];
    if (!cache[slot]) cache[slot]=(HCURSOR)LoadImageW(NULL,MAKEINTRESOURCEW(id),IMAGE_CURSOR,0,0,LR_DEFAULTSIZE|LR_SHARED);
    return cache[slot];
}
int platform_window_set_cursor(NativeWindow* app,uint32_t style) {
    if (!on_thread(app) || !app->window || app->closed) return 0;
    HCURSOR cursor=window_stock_cursor(style); if (!cursor) return -1;
    app->cursor_style=style; app->cursor_handle=cursor;
    if (app->pointer.inside && IsWindowEnabled(app->window)) SetCursor(window_cursor_visible ? cursor : NULL);
    return 1;
}
int platform_window_cursor(NativeWindow* app,uint32_t* style) {
    if (!on_thread(app) || !app->window || app->closed || !style) return 0;
    *style=app->cursor_style; return 1;
}
