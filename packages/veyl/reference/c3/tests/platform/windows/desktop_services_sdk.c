// Independent pinned Windows SDK facts, compiled without any desktop action.
#define WIN32_LEAN_AND_MEAN
#define CINTERFACE
#include <windows.h>
#include <shobjidl.h>
#include <commctrl.h>
#include <stdint.h>
#include <stddef.h>
typedef struct ServiceButton { uint32_t kind; const wchar_t* label; } ServiceButton;
typedef struct ServicePrompt { uint32_t level,count; const wchar_t* message; const wchar_t* detail; const ServiceButton* buttons; HWND owner; } ServicePrompt;
uint32_t desktop_services_c_fact(uint32_t index) {
    const uint32_t facts[] = {
        COINIT_APARTMENTTHREADED, CLSCTX_ALL, FOS_FILEMUSTEXIST,
        FOS_ALLOWMULTISELECT, FOS_PICKFOLDERS, (uint32_t)SIGDN_FILESYSPATH,
        (uint32_t)HRESULT_FROM_WIN32(ERROR_CANCELLED), (uint32_t)RPC_E_CHANGED_MODE,
        (uint32_t)HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND),
        offsetof(IFileOpenDialogVtbl, Show)/sizeof(void*),
        offsetof(IFileOpenDialogVtbl, SetOptions)/sizeof(void*),
        offsetof(IFileOpenDialogVtbl, SetOkButtonLabel)/sizeof(void*),
        offsetof(IFileOpenDialogVtbl, GetResults)/sizeof(void*),
        offsetof(IFileSaveDialogVtbl, SetFileTypes)/sizeof(void*),
        offsetof(IFileSaveDialogVtbl, SetFolder)/sizeof(void*),
        offsetof(IFileSaveDialogVtbl, SetFileName)/sizeof(void*),
        offsetof(IFileSaveDialogVtbl, GetResult)/sizeof(void*),
        offsetof(IShellItemArrayVtbl, GetCount)/sizeof(void*),
        offsetof(IShellItemArrayVtbl, GetItemAt)/sizeof(void*),
        offsetof(IShellItemVtbl, GetDisplayName)/sizeof(void*),
        sizeof(ServiceButton), offsetof(ServiceButton,label),
        sizeof(ServicePrompt), offsetof(ServicePrompt,buttons),
        TDN_BUTTON_CLICKED, IDOK, IDCANCEL, SW_SHOWDEFAULT,
        65001, MB_ERR_INVALID_CHARS, WC_ERR_INVALID_CHARS,
        offsetof(ServicePrompt,owner)
    };
    return index < sizeof(facts)/sizeof(facts[0]) ? facts[index] : UINT32_MAX;
}
uint32_t desktop_services_guid_fact(uint32_t index) {
    const GUID* ids[] = { &CLSID_FileOpenDialog,&CLSID_FileSaveDialog,&IID_IFileOpenDialog,&IID_IFileSaveDialog,&IID_IShellItem };
    if (index >= 5*16) return UINT32_MAX;
    return ((const unsigned char*)ids[index/16])[index%16];
}
