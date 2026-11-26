/* Pinned gpui_windows/display.rs current-mode optional refresh query.
 * Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
 * Original private C SDK bridge; no window creation or settings mutation. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

int gpui_display_refresh_hz(const unsigned short *device, unsigned int *hertz) {
    unsigned int length = 0;
    DEVMODEW mode = {0};
    if (!device || !hertz) return 0;
    while (length < 32 && device[length]) ++length;
    if (!length || length == 32) return 0;
    mode.dmSize = (WORD)sizeof(mode);
    if (!EnumDisplaySettingsW(device, ENUM_CURRENT_SETTINGS, &mode)) return 0;
    *hertz = mode.dmDisplayFrequency;
    return 1;
}
