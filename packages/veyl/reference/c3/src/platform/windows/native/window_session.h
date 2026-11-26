// Adapted from pinned GPUI Windows platform.rs, handle_message/handle_end_session
// (f0d896f2c18a543335eb155f729d36b624695591), Zed Industries, Apache-2.0.
// Use its PostQuitMessage fallback through the existing checked Host loop.
// Application callbacks run after native dispatch, never inside a mutable poll.
#pragma once
static int window_session_message(UINT message,WPARAM ending,int* quitting,LRESULT* result) {
    if(message==WM_QUERYENDSESSION){*result=TRUE;return 1;}
    if(message!=WM_ENDSESSION)return 0;
    if(ending && !*quitting){*quitting=1;PostQuitMessage(0);}
    *result=0;return 1;
}
