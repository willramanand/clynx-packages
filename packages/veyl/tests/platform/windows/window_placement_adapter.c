/* Real creation/control glue against fake Win32 objects; no desktop windows. */
#define main window_controls_legacy_main
#include "window_controls_packets.c"
#undef main
int main(void){
 int result=window_controls_legacy_main();if(result)return result;
 WindowOptions value=options();value.flags|=4096U;
 require(native_options_valid(&value),80);
 NativeWindow* app=platform_window_open_options(&value);WindowState state={0};
 require(app&&platform_window_state(app,&state)==1&&(state.flags&WINDOW_MAXIMIZED)&&state.restore_width==640&&state.restore_height==480,81);
 require(platform_window_command(app,WINDOW_RESTORE)==1&&platform_window_state(app,&state)==1&&!(state.flags&WINDOW_MAXIMIZED),82);platform_window_close(app);
 value=options();value.flags|=8192U;suppress_size=1;app=platform_window_open_options(&value);suppress_size=0;
 require(app&&platform_window_state(app,&state)==1&&(state.flags&WINDOW_IS_FULLSCREEN)&&state.width==1920&&state.height==1080&&app->input.width==1920&&app->input.height==1080,83);
 require(state.restore_x==80&&state.restore_y==90&&state.restore_width==640&&state.restore_height==480,84);
 require(platform_window_command(app,WINDOW_RESTORE)==1&&platform_window_state(app,&state)==1&&!app->fullscreen&&state.width==640&&state.height==480,85);platform_window_close(app);
 value=options();value.flags&=~(uint32_t)(WINDOW_SHOW|WINDOW_FOCUS);value.flags|=8192U;app=platform_window_open_options(&value);
 require(app&&platform_window_state(app,&state)==1&&!(state.flags&(WINDOW_VISIBLE|WINDOW_IS_FULLSCREEN))&&state.width==640,86);
 require(platform_window_command(app,WINDOW_SHOW_COMMAND)==1&&app->fullscreen&&platform_window_state(app,&state)==1&&(state.flags&WINDOW_VISIBLE),87);
 require(platform_window_command(app,WINDOW_SHOW_COMMAND)==1&&app->fullscreen,88);platform_window_close(app);
 value=options();value.flags&=~(uint32_t)(WINDOW_SHOW|WINDOW_FOCUS);value.flags|=8192U;app=platform_window_open_options(&value);
 require(app&&platform_window_command(app,WINDOW_RESTORE)==1&&platform_window_command(app,WINDOW_SHOW_COMMAND)==1&&!app->fullscreen&&!fake(app->window)->maximized,90);platform_window_close(app);
 value=options();value.flags&=~(uint32_t)(WINDOW_SHOW|WINDOW_FOCUS);value.flags|=4096U;app=platform_window_open_options(&value);
 require(app&&platform_window_state(app,&state)==1&&!(state.flags&(WINDOW_MAXIMIZED|WINDOW_VISIBLE)),91);
 require(platform_window_command(app,WINDOW_ACTIVATE)==1&&platform_window_state(app,&state)==1&&(state.flags&WINDOW_MAXIMIZED)&&(state.flags&WINDOW_ACTIVE),92);platform_window_close(app);
 value=options();value.flags&=~(uint32_t)(WINDOW_SHOW|WINDOW_FOCUS);value.flags|=8192U;app=platform_window_open_options(&value);require(app!=NULL,93);
 fail_position=1;require(platform_window_command(app,WINDOW_SHOW_COMMAND)==-1&&!app->fullscreen&&!fake(app->window)->visible,94);fail_position=0;
 require(platform_window_command(app,WINDOW_SHOW_COMMAND)==1&&app->fullscreen&&platform_window_command(app,WINDOW_RESTORE)==1&&platform_window_state(app,&state)==1&&state.width==640&&state.height==480,95);platform_window_close(app);
 value=options();value.flags|=4096U|8192U;unsigned count=created;require(!native_options_valid(&value)&&!platform_window_open_options(&value)&&created==count,96);
 require(platform_window_control_fact(16)==4096&&platform_window_control_fact(17)==8192,97);
 require(created==destroyed,89);
 puts("Window initial-placement actual fake adapter passed: maximized/fullscreen creation, restored client bounds, hidden deferral, one-time show and missing-size snapshot; no desktop");return 0;
}
