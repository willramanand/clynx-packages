// Source-backed Win32 window state/control helpers. Zed Industries' pinned
// gpui_windows/window.rs supplies behavior; bounded C3 ABI glue is original.
static __declspec(thread) NativeWindow* owned_windows;
static NativeWindow* registered_window(HWND handle,uint64_t identity) {
    for (NativeWindow* current=owned_windows; current; current=current->next_owned)
        if (current->window==handle && (!identity || current->identity==identity) && !current->closed && on_thread(current)) return current;
    return NULL;
}
static void retire_modal_parent(NativeWindow* app) {
    if (!app->parent_disabled) return;
    app->parent_disabled=0;
    NativeWindow* parent=registered_window(app->parent_window,app->parent_identity);
    if (parent && app->parent_was_enabled) (void)EnableWindow(parent->window,TRUE);
}
static UINT window_dpi(HWND window) {
    UINT dpi=GetDpiForWindow(window); return dpi ? dpi : 96;
}
static uint32_t copied_awareness(DPI_AWARENESS_CONTEXT context) {
    if (!context) return 4;
    if (AreDpiAwarenessContextsEqual(context,DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) return 3;
    DPI_AWARENESS awareness=GetAwarenessFromDpiAwarenessContext(context);
    return awareness>=DPI_AWARENESS_UNAWARE && awareness<=DPI_AWARENESS_PER_MONITOR_AWARE ? (uint32_t)awareness : 4;
}
uint32_t platform_window_thread_awareness(void) {
    return copied_awareness(GetThreadDpiAwarenessContext());
}
static int native_title(const char* text,uint32_t length,wchar_t* output,int capacity) {
    if (!text || length>=256 || capacity<1) return 0;
    for (uint32_t i=0;i<length;i++) if (!text[i]) return 0;
    int wide=length ? MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,text,(int)length,output,capacity-1) : 0;
    if (length && !wide) return 0;
    output[wide]=0; return 1;
}
static int native_options_valid(const WindowOptions* options) {
    wchar_t title[256],display[128];
    if (!options || options->kind>WINDOW_POPUP || (options->flags & ~16383U) || ((options->flags>>9)&7U)>4 || ((options->flags>>12)&3U)>2 ||
        !options->width || !options->height || options->width>16384 || options->height>16384 ||
        options->min_width>16384 || options->min_height>16384 || (!options->min_width != !options->min_height) ||
        options->x < -1000000 || options->x>1000000 || options->y < -1000000 || options->y>1000000 ||
        options->display_length>=128 || !native_title(options->title,options->title_length,title,256)) return 0;
    if ((options->flags&WINDOW_CLIENT_CHROME) && (options->kind==WINDOW_POPUP || (options->flags&WINDOW_TITLEBAR)))return 0;
    if (options->display_length && !MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,options->display,(int)options->display_length,display,127)) return 0;
    for (uint32_t i=0;i<options->display_length;i++) if (!options->display[i]) return 0;
    return 1;
}
typedef struct { wchar_t name[128]; HMONITOR found; } MonitorRequest;
static BOOL CALLBACK requested_monitor(HMONITOR monitor,HDC ignored,LPRECT rect,LPARAM payload) {
    (void)ignored; (void)rect; MonitorRequest* request=(MonitorRequest*)payload;
    MONITORINFOEXW info={0}; info.cbSize=sizeof(info);
    if (GetMonitorInfoW(monitor,(MONITORINFO*)&info) && !wcscmp(info.szDevice,request->name)) { request->found=monitor; return FALSE; }
    return TRUE;
}
static HMONITOR select_monitor(const WindowOptions* options) {
    if (!options->display_length) return NULL;
    MonitorRequest request={0};
    if (!MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,options->display,(int)options->display_length,request.name,127)) return NULL;
    (void)EnumDisplayMonitors(NULL,NULL,requested_monitor,(LPARAM)&request); return request.found;
}
static DWORD option_style(const WindowOptions* options) {
    if (options->kind==WINDOW_POPUP) return WS_POPUP;
    DWORD style=WS_SYSMENU;
    if (options->flags & WINDOW_TITLEBAR) style|=WS_CAPTION;
    if (options->flags & WINDOW_RESIZABLE) style|=WS_THICKFRAME|WS_MAXIMIZEBOX;
    if (options->flags & WINDOW_MINIMIZABLE) style|=WS_MINIMIZEBOX;
    if (options->kind==WINDOW_DIALOG) style|=WS_POPUP;
    return style;
}
static DWORD option_ex_style(const WindowOptions* options) {
    if (options->kind==WINDOW_POPUP) return WS_EX_TOOLWINDOW|WS_EX_TOPMOST;
    return options->kind==WINDOW_DIALOG ? WS_EX_DLGMODALFRAME : WS_EX_APPWINDOW;
}
static int client_bounds(NativeWindow* app,WindowState* result) {
    RECT client; POINT origin={0};
    if (!GetClientRect(app->window,&client) || !ClientToScreen(app->window,&origin) ||
        client.right<0 || client.bottom<0 || client.right>16384 || client.bottom>16384) return 0;
    result->x=origin.x; result->y=origin.y; result->width=(uint32_t)client.right; result->height=(uint32_t)client.bottom;
    return 1;
}
static int restore_bounds(NativeWindow* app,WindowState* result) {
    if (app->fullscreen) {
        result->restore_x=app->fullscreen_client.x; result->restore_y=app->fullscreen_client.y;
        result->restore_width=app->fullscreen_client.width; result->restore_height=app->fullscreen_client.height; return 1;
    }
    WINDOWPLACEMENT placement={0}; placement.length=sizeof(placement);
    if (!GetWindowPlacement(app->window,&placement)) return 0;
    RECT inset={0,0,0,0};
    DWORD style=(DWORD)GetWindowLongPtrW(app->window,GWL_STYLE),ex=(DWORD)GetWindowLongPtrW(app->window,GWL_EXSTYLE);
    if (!adjust_client_rect(&app->options,&inset,style,ex,window_dpi(app->window))) return 0;
    RECT rectangle=placement.rcNormalPosition;
    // WINDOWPLACEMENT normally uses workspace coordinates. Tool windows use
    // screen coordinates; convert only ordinary top-level placement values.
    if (!(ex & WS_EX_TOOLWINDOW)) {
        HMONITOR monitor=MonitorFromWindow(app->window,MONITOR_DEFAULTTONEAREST);
        MONITORINFO info={0}; info.cbSize=sizeof(info);
        if (!GetMonitorInfoW(monitor,&info)) return 0;
        LONG dx=info.rcWork.left-info.rcMonitor.left,dy=info.rcWork.top-info.rcMonitor.top;
        OffsetRect(&rectangle,dx,dy);
    }
    LONG width=rectangle.right-rectangle.left-(inset.right-inset.left),height=rectangle.bottom-rectangle.top-(inset.bottom-inset.top);
    if (width<0 || height<0 || width>16384 || height>16384) return 0;
    result->restore_x=rectangle.left-inset.left; result->restore_y=rectangle.top-inset.top;
    result->restore_width=(uint32_t)width; result->restore_height=(uint32_t)height; return 1;
}
int platform_window_state(NativeWindow* app,WindowState* output) {
    if (!on_thread(app) || !output || !app->window || app->closed) return 0;
    WindowState staged={0};
    if (!client_bounds(app,&staged) || !restore_bounds(app,&staged)) return -1;
    staged.dpi=window_dpi(app->window); staged.awareness=copied_awareness(GetWindowDpiAwarenessContext(app->window));
    staged.identity=app->identity; staged.close_sequence=app->pending_close;
    if (IsWindowVisible(app->window) && !IsIconic(app->window)) staged.flags|=WINDOW_VISIBLE;
    if (GetActiveWindow()==app->window) staged.flags|=WINDOW_ACTIVE;
    if (IsIconic(app->window)) staged.flags|=WINDOW_MINIMIZED;
    if (!app->fullscreen && IsZoomed(app->window)) staged.flags|=WINDOW_MAXIMIZED;
    if (app->fullscreen) staged.flags|=WINDOW_IS_FULLSCREEN;
    HMONITOR monitor=MonitorFromWindow(app->window,MONITOR_DEFAULTTONEAREST); MONITORINFOEXW info={0}; info.cbSize=sizeof(info);
    wchar_t title[256];
    if (!GetMonitorInfoW(monitor,(MONITORINFO*)&info)) return -1;
    int bytes=WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,info.szDevice,-1,staged.display,128,NULL,NULL);
    if (!bytes) return -1; staged.display_length=(uint32_t)(bytes-1);
    SetLastError(0); int length=GetWindowTextW(app->window,title,256);
    if (!length && GetLastError()) return -1;
    bytes=length ? WideCharToMultiByte(CP_UTF8,WC_ERR_INVALID_CHARS,title,length,staged.title,255,NULL,NULL) : 0;
    if (length && !bytes) return -1; staged.title_length=(uint32_t)bytes;
    *output=staged; return 1;
}
int platform_window_title(NativeWindow* app,const char* title,uint32_t length) {
    wchar_t wide[256];
    if (!on_thread(app) || !app->window || app->closed) return 0;
    if (!native_title(title,length,wide,256)) return -1;
    return SetWindowTextW(app->window,wide) ? 1 : -1;
}
int platform_window_resize(NativeWindow* app,uint32_t width,uint32_t height) {
    if (!on_thread(app) || !app->window || app->closed) return 0;
    if (!width || !height || width>16384 || height>16384) return -1;
    RECT bounds={0,0,(LONG)width,(LONG)height};
    DWORD style=(DWORD)GetWindowLongPtrW(app->window,GWL_STYLE),ex=(DWORD)GetWindowLongPtrW(app->window,GWL_EXSTYLE);
    if (!adjust_client_rect(&app->options,&bounds,style,ex,window_dpi(app->window))) return -1;
    // A maximized custom frame restores a DPI-sized top inset in NCCALCSIZE.
    if((app->options.flags&WINDOW_CLIENT_CHROME)&&IsZoomed(app->window))
        bounds.top=-(GetSystemMetricsForDpi(SM_CXSIZEFRAME,window_dpi(app->window))+GetSystemMetricsForDpi(SM_CXPADDEDBORDER,window_dpi(app->window)));
    return SetWindowPos(app->window,NULL,0,0,bounds.right-bounds.left,bounds.bottom-bounds.top,SWP_NOMOVE|SWP_NOZORDER|SWP_NOACTIVATE) ? 1 : -1;
}
static int set_style(HWND handle,int index,LONG_PTR style) {
    SetLastError(0); LONG_PTR previous=SetWindowLongPtrW(handle,index,style); return previous || !GetLastError();
}
static int fullscreen_window(NativeWindow* app) {
    if (!app->fullscreen) {
        WindowState client={0}; WINDOWPLACEMENT placement={0}; placement.length=sizeof(placement);
        MONITORINFO monitor={0}; monitor.cbSize=sizeof(monitor);
        if (!client_bounds(app,&client) || !GetWindowPlacement(app->window,&placement) ||
            !GetMonitorInfoW(MonitorFromWindow(app->window,MONITOR_DEFAULTTONEAREST),&monitor)) return -1;
        DWORD style=(DWORD)GetWindowLongPtrW(app->window,GWL_STYLE),ex=(DWORD)GetWindowLongPtrW(app->window,GWL_EXSTYLE);
        if (!set_style(app->window,GWL_STYLE,(LONG_PTR)(style & ~(DWORD)WS_OVERLAPPEDWINDOW))) return -1;
        app->fullscreen=1; app->fullscreen_client=client; app->fullscreen_placement=placement; app->fullscreen_style=style; app->fullscreen_exstyle=ex;
        if (!SetWindowPos(app->window,HWND_TOP,monitor.rcMonitor.left,monitor.rcMonitor.top,monitor.rcMonitor.right-monitor.rcMonitor.left,monitor.rcMonitor.bottom-monitor.rcMonitor.top,SWP_FRAMECHANGED|SWP_NOACTIVATE)) {
            app->fullscreen=0; (void)set_style(app->window,GWL_STYLE,style); (void)SetWindowPlacement(app->window,&placement); return -1;
        }
        return 1;
    }
    // Custom NCCALCSIZE must see restored mode during synchronous frame messages.
    app->fullscreen=0;
    if (!set_style(app->window,GWL_STYLE,app->fullscreen_style) || !set_style(app->window,GWL_EXSTYLE,app->fullscreen_exstyle) ||
        !SetWindowPlacement(app->window,&app->fullscreen_placement) || !SetWindowPos(app->window,NULL,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE|SWP_FRAMECHANGED)) { app->fullscreen=1;return -1; }
    app->fullscreen=0; return 1;
}
static int show_owned_window(NativeWindow* app,int activate) {
    if(app->initial_pending){
        if(app->initial_state==2){chrome_invalidate(app);if(fullscreen_window(app)<1)return -1;}
        app->pending_show=app->initial_state==1?SW_SHOWMAXIMIZED:SW_SHOWNORMAL;
    }
    ShowWindow(app->window,app->pending_show==SW_SHOWMAXIMIZED?SW_SHOWMAXIMIZED:activate?SW_SHOW:SW_SHOWNOACTIVATE);
    app->initial_pending=0;
    RECT client;if(!GetClientRect(app->window,&client))return -1;
    app->input.width=(uint32_t)client.right;app->input.height=(uint32_t)client.bottom;app->input.dirty=1;return 1;
}
int platform_window_command(NativeWindow* app,uint32_t command) {
    if (!on_thread(app) || !app->window || app->closed) return 0;
    if (command>WINDOW_HIDE) return -1;
    if(command==WINDOW_FULLSCREEN || (command==WINDOW_RESTORE&&app->fullscreen))chrome_invalidate(app);
    switch (command) {
    case WINDOW_ACTIVATE:
        if (IsIconic(app->window)) ShowWindow(app->window,SW_RESTORE);
        else if (!IsWindowVisible(app->window)&&show_owned_window(app,1)<1)return -1;
        (void)SetActiveWindow(app->window); (void)SetFocus(app->window);
        // Best effort under OS foreground policy. Unlike the pinned source's
        // workaround, this adapter never synthesizes Alt input to force focus.
        (void)SetForegroundWindow(app->window); break;
    case WINDOW_MINIMIZE: app->initial_pending=0;app->initial_state=0;ShowWindow(app->window,SW_MINIMIZE); break;
    case WINDOW_MAXIMIZE: app->pending_show=SW_SHOWMAXIMIZED;if(app->initial_pending)app->initial_state=1; if (IsWindowVisible(app->window)) ShowWindow(app->window,SW_MAXIMIZE); break;
    case WINDOW_RESTORE:
        if (app->fullscreen && fullscreen_window(app)<0) return -1;
        app->pending_show=SW_SHOWNORMAL;if(app->initial_pending)app->initial_state=0; if (IsWindowVisible(app->window)) ShowWindow(app->window,SW_RESTORE); break;
    case WINDOW_FULLSCREEN:
        if(app->initial_pending&&!IsWindowVisible(app->window)){app->initial_state=2;app->pending_show=SW_SHOWNORMAL;app->input.dirty=1;return 1;}
        return fullscreen_window(app);
    case WINDOW_SHOW_COMMAND: if(show_owned_window(app,0)<1)return -1;break;
    case WINDOW_HIDE: ShowWindow(app->window,SW_HIDE); break;
    default: return -1;
    }
    app->input.dirty=1; return 1;
}
int platform_window_close_decision(NativeWindow* app,uint64_t identity,uint64_t sequence,int accept) {
    if (!on_thread(app) || !app->window || app->closed || !sequence || identity!=app->identity || sequence!=app->pending_close || (accept!=0 && accept!=1)) return 0;
    app->pending_close=0; app->input.dirty=1;
    // GPU/surface resources are retired by the C3 owner before DestroyWindow.
    if (accept) {app->closed=1;cancel_window_prompts(app);}
    return 1;
}
uint32_t platform_window_control_fact(uint32_t index) {
    static const uint32_t facts[]={sizeof(WindowOptions),sizeof(WindowState),offsetof(WindowOptions,flags),offsetof(WindowOptions,x),offsetof(WindowOptions,display),offsetof(WindowState,dpi),offsetof(WindowState,identity),offsetof(WindowState,display),offsetof(WindowState,title),WINDOW_CLOSE_REQUESTS,WINDOW_POPUP,WINDOW_HIDE,offsetof(WindowState,awareness),4,WINDOW_CLIENT_CHROME,WINDOW_NOT_MOVABLE,WINDOW_START_MAXIMIZED,WINDOW_START_FULLSCREEN};
    return index<sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
