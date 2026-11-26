// Pinned GPUI theme marker matches ImmersiveColorSet. Theme/contrast/accent
// invalidation messages additionally cover the read-only C3 SDK snapshot.
#pragma once
#include <wchar.h>
static int window_preferences_message(UINT message,WPARAM action,LPARAM area){
 if(message==WM_THEMECHANGED||message==WM_SYSCOLORCHANGE||message==WM_DWMCOLORIZATIONCOLORCHANGED)return 1;
 if(message!=WM_SETTINGCHANGE)return 0;if(action)return 1;
 return area&&wcsncmp((const WCHAR*)area,L"ImmersiveColorSet",18)==0;
}
