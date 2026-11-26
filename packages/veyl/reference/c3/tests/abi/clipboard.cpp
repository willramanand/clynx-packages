// Independent SDK constants and native widths; no clipboard operations.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
extern "C" uint32_t clipboard_c_fact(uint32_t index) {
    static const uint32_t facts[] = {
        CF_UNICODETEXT, GMEM_MOVEABLE, CP_UTF8, MB_ERR_INVALID_CHARS,
        WC_ERR_INVALID_CHARS, sizeof(SIZE_T), sizeof(HGLOBAL), sizeof(HWND)
    };
    return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
