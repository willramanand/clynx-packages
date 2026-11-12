// Pinned GPUI Windows window.rs prompt/dialog.rs callback semantics,
// Zed Industries, Apache-2.0. Private SDK-only bridge, no public native handles.
#define WIN32_LEAN_AND_MEAN
#define UNICODE
#define _UNICODE
#define _WIN32_WINNT 0x0600
#include <windows.h>
#include <commctrl.h>
#include <stdint.h>
#pragma comment(linker, "\"/manifestdependency:type='win32' name='Microsoft.Windows.Common-Controls' version='6.0.0.0' processorArchitecture='*' publicKeyToken='6595b64144ccf1df' language='*'\"")

typedef struct ServiceButton { uint32_t kind; const wchar_t* label; } ServiceButton;
typedef struct ServicePrompt {
    uint32_t level, count;
    const wchar_t* message;
    const wchar_t* detail;
    const ServiceButton* buttons;
    HWND owner;
} ServicePrompt;

static HRESULT CALLBACK prompt_callback(HWND window, UINT notification,
    WPARAM button, LPARAM data, LONG_PTR has_cancel) {
    (void)window; (void)data;
    if (notification == TDN_BUTTON_CLICKED && button == IDCANCEL && !has_cancel) return S_FALSE;
    return S_OK;
}
int platform_services_prompt(const ServicePrompt* source, int* selected) {
    if (!source || !selected || !source->message || !source->buttons ||
        source->level > 2 || source->count == 0 || source->count > 8) return E_INVALIDARG;
    TASKDIALOG_BUTTON buttons[8];
    int has_cancel = 0;
    for (uint32_t i = 0; i < source->count; ++i) {
        if (source->buttons[i].kind > 2 || !source->buttons[i].label) return E_INVALIDARG;
        buttons[i].nButtonID = source->buttons[i].kind == 0 ? IDOK : source->buttons[i].kind == 1 ? IDCANCEL : -(int)i - 1;
        buttons[i].pszButtonText = source->buttons[i].label;
        if (buttons[i].nButtonID == IDCANCEL) has_cancel = 1;
    }
    TASKDIALOGCONFIG config = {0};
    config.cbSize = sizeof(config);
    config.hwndParent = source->owner;
    config.dwFlags = TDF_ALLOW_DIALOG_CANCELLATION;
    config.pszWindowTitle = source->level == 0 ? L"Info" : source->level == 1 ? L"Warning" : L"Critical";
    config.pszMainIcon = source->level == 0 ? TD_INFORMATION_ICON : source->level == 1 ? TD_WARNING_ICON : TD_ERROR_ICON;
    config.pszMainInstruction = source->message;
    config.pszContent = source->detail;
    config.cButtons = source->count;
    config.pButtons = buttons;
    config.pfCallback = prompt_callback;
    config.lpCallbackData = has_cancel;
    return TaskDialogIndirect(&config, selected, NULL, NULL);
}
// Headless callback verification; never constructs a dialog.
int platform_services_prompt_callback_check(uint32_t notification, uintptr_t button, int has_cancel) {
    return prompt_callback(NULL, notification, button, 0, has_cancel);
}
