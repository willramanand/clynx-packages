// GPUI WindowsPlatformState shares visibility across its windows. The C3
// native UI-thread driver has the corresponding shared requested flag; this
// does not read/modify the OS-global ShowCursor counter or retain any HWND.
#pragma once
static __declspec(thread) int window_cursor_visible=1;
static void window_restore_cursor(NativeWindow* app){
 if(on_thread(app)&&app->window&&!app->closed&&!window_cursor_visible){window_cursor_visible=1;SetCursor(app->cursor_handle);}
}
static void window_cursor_leave(void){window_cursor_visible=1;}
int platform_cursor_hide_until_mouse_moves(void){
 if(!window_cursor_visible)return 1;window_cursor_visible=0;
 for(NativeWindow* app=owned_windows;app;app=app->next_owned){
  if(on_thread(app)&&app->window&&!app->closed&&app->cursor_hovered){SetCursor(NULL);break;}
 }
 return 1;
}
int platform_cursor_visible(uint32_t* output){if(!output)return 0;*output=(uint32_t)window_cursor_visible;return 1;}
uint32_t platform_cursor_fact(uint32_t field){static const uint32_t facts[]={1,sizeof(uint32_t),20};return field<sizeof(facts)/sizeof(facts[0])?facts[field]:UINT32_MAX;}
