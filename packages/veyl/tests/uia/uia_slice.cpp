#define UNICODE
#define _UNICODE
#include <windows.h>
#include <uiautomation.h>

#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

template <typename T>
struct ComPtr {
    T* p = nullptr;
    ComPtr() = default;
    ~ComPtr() { reset(); }
    ComPtr(const ComPtr&) = delete;
    ComPtr& operator=(const ComPtr&) = delete;
    ComPtr(ComPtr&& o) noexcept : p(o.p) { o.p = nullptr; }
    ComPtr& operator=(ComPtr&& o) noexcept {
        if (this != &o) {
            reset();
            p = o.p;
            o.p = nullptr;
        }
        return *this;
    }
    void reset(T* np = nullptr) {
        if (p) p->Release();
        p = np;
    }
    T** put() {
        reset();
        return &p;
    }
    T* operator->() const { return p; }
    explicit operator bool() const { return p != nullptr; }
};

struct BstrGuard {
    BSTR s = nullptr;
    ~BstrGuard() {
        if (s) SysFreeString(s);
    }
    std::wstring view() const { return s ? std::wstring(s, SysStringLen(s)) : std::wstring(); }
};

static bool check_hr(HRESULT hr, const char* what) {
    if (FAILED(hr)) {
        std::fprintf(stderr, "FAIL: %s (hr=0x%08X)\n", what, static_cast<unsigned>(hr));
        return false;
    }
    return true;
}

static std::wstring get_auto_id(IUIAutomationElement* el) {
    BstrGuard b;
    if (SUCCEEDED(el->get_CurrentAutomationId(&b.s))) {
        return b.view();
    }
    return {};
}

static std::wstring get_name(IUIAutomationElement* el) {
    BstrGuard b;
    if (SUCCEEDED(el->get_CurrentName(&b.s))) {
        return b.view();
    }
    return {};
}

int main(int argc, char** argv) {
    if (argc < 2) {
        std::fprintf(stderr, "Usage: uia_slice.exe <hwnd_u64>\n");
        return 2;
    }
    const unsigned long long raw_hwnd = std::strtoull(argv[1], nullptr, 10);
    HWND hwnd = reinterpret_cast<HWND>(static_cast<uintptr_t>(raw_hwnd));
    if (!hwnd || !IsWindow(hwnd)) {
        std::fprintf(stderr, "FAIL: invalid HWND %llu\n", raw_hwnd);
        return 2;
    }

    HRESULT hr_co = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    bool co_owned = (hr_co == S_OK || hr_co == S_FALSE);
    if (!check_hr(hr_co == RPC_E_CHANGED_MODE ? S_OK : hr_co, "CoInitializeEx")) {
        return 2;
    }

    int exit_code = 1;
    {
        ComPtr<IUIAutomation> uia;
        if (!check_hr(CoCreateInstance(CLSID_CUIAutomation, nullptr, CLSCTX_INPROC_SERVER,
                                       IID_IUIAutomation, reinterpret_cast<void**>(uia.put())),
                      "CoCreateInstance(CUIAutomation)")) {
            goto done;
        }

        ComPtr<IUIAutomationElement> root;
        if (!check_hr(uia->ElementFromHandle(hwnd, root.put()), "ElementFromHandle") || !root) {
            std::fprintf(stderr, "FAIL: ElementFromHandle returned null\n");
            goto done;
        }

        CONTROLTYPEID root_ct = 0;
        root->get_CurrentControlType(&root_ct);
        std::wstring root_name = get_name(root.p);
        if (root_ct != UIA_WindowControlTypeId || root_name != L"Ptah UIA Probe") {
            std::fprintf(stderr, "FAIL: root mismatch ct=%d name='%ls'\n",
                         static_cast<int>(root_ct), root_name.c_str());
            goto done;
        }

        ComPtr<IUIAutomationTreeWalker> walker;
        if (!check_hr(uia->get_ControlViewWalker(walker.put()), "get_ControlViewWalker")) {
            goto done;
        }

        ComPtr<IUIAutomationElement> btn;
        ComPtr<IUIAutomationElement> chk;
        ComPtr<IUIAutomationElement> inp;

        ComPtr<IUIAutomationElement> cur;
        if (!check_hr(walker->GetFirstChildElement(root.p, cur.put()), "GetFirstChildElement")) {
            goto done;
        }
        int child_count = 0;
        while (cur) {
            child_count++;
            std::wstring aid = get_auto_id(cur.p);
            ComPtr<IUIAutomationElement> next;
            if (!check_hr(walker->GetNextSiblingElement(cur.p, next.put()), "GetNextSiblingElement")) {
                goto done;
            }
            if (aid == L"btn_inc") btn = std::move(cur);
            else if (aid == L"chk_dark") chk = std::move(cur);
            else if (aid == L"inp_name") inp = std::move(cur);
            cur = std::move(next);
        }

        if (child_count < 3 || !btn || !chk || !inp) {
            std::fprintf(stderr, "FAIL: missing children count=%d btn=%d chk=%d inp=%d\n",
                         child_count, static_cast<bool>(btn), static_cast<bool>(chk), static_cast<bool>(inp));
            goto done;
        }

        // Verify button + InvokePattern
        CONTROLTYPEID btn_ct = 0;
        btn->get_CurrentControlType(&btn_ct);
        if (btn_ct != UIA_ButtonControlTypeId || get_name(btn.p) != L"Increment") {
            std::fprintf(stderr, "FAIL: btn metadata mismatch\n");
            goto done;
        }
        ComPtr<IUIAutomationInvokePattern> inv;
        if (!check_hr(btn->GetCurrentPatternAs(UIA_InvokePatternId, IID_IUIAutomationInvokePattern,
                                               reinterpret_cast<void**>(inv.put())),
                      "btn InvokePattern") || !inv) {
            goto done;
        }
        if (!check_hr(inv->Invoke(), "Invoke()")) goto done;

        // Verify checkbox + TogglePattern
        ComPtr<IUIAutomationTogglePattern> tog;
        if (!check_hr(chk->GetCurrentPatternAs(UIA_TogglePatternId, IID_IUIAutomationTogglePattern,
                                               reinterpret_cast<void**>(tog.put())),
                      "chk TogglePattern") || !tog) {
            goto done;
        }
        ToggleState ts0 = ToggleState_Indeterminate;
        if (!check_hr(tog->get_CurrentToggleState(&ts0), "get_CurrentToggleState(init)")) goto done;
        if (ts0 != ToggleState_Off) {
            std::fprintf(stderr, "FAIL: initial toggle state=%d expected Off\n", static_cast<int>(ts0));
            goto done;
        }
        if (!check_hr(tog->Toggle(), "Toggle()")) goto done;

        // Verify edit + ValuePattern + TextPattern
        ComPtr<IUIAutomationValuePattern> valp;
        if (!check_hr(inp->GetCurrentPatternAs(UIA_ValuePatternId, IID_IUIAutomationValuePattern,
                                               reinterpret_cast<void**>(valp.put())),
                      "inp ValuePattern") || !valp) {
            goto done;
        }
        BstrGuard v0;
        if (!check_hr(valp->get_CurrentValue(&v0.s), "get_CurrentValue(init)")) goto done;
        if (v0.view() != L"Ada") {
            std::fprintf(stderr, "FAIL: initial Value='%ls' expected 'Ada'\n", v0.view().c_str());
            goto done;
        }

        ComPtr<IUIAutomationTextPattern> txtp;
        if (!check_hr(inp->GetCurrentPatternAs(UIA_TextPatternId, IID_IUIAutomationTextPattern,
                                               reinterpret_cast<void**>(txtp.put())),
                      "inp TextPattern") || !txtp) {
            goto done;
        }
        ComPtr<IUIAutomationTextRange> doc0;
        if (!check_hr(txtp->get_DocumentRange(doc0.put()), "get_DocumentRange(init)") || !doc0) goto done;
        BstrGuard dt0;
        if (!check_hr(doc0->GetText(-1, &dt0.s), "DocumentRange::GetText(init)")) goto done;
        if (dt0.view() != L"Ada") {
            std::fprintf(stderr, "FAIL: initial DocumentRange='%ls' expected 'Ada'\n", dt0.view().c_str());
            goto done;
        }

        BstrGuard next_val;
        next_val.s = SysAllocString(L"Grace");
        if (!check_hr(valp->SetValue(next_val.s), "SetValue('Grace')")) goto done;

        // Wait briefly for host loop to apply UIA actions and republish snapshot.
        Sleep(100);

        ToggleState ts1 = ToggleState_Off;
        if (!check_hr(tog->get_CurrentToggleState(&ts1), "get_CurrentToggleState(after)")) goto done;
        if (ts1 != ToggleState_On) {
            std::fprintf(stderr, "FAIL: post-toggle state=%d expected On\n", static_cast<int>(ts1));
            goto done;
        }

        BstrGuard v1;
        if (!check_hr(valp->get_CurrentValue(&v1.s), "get_CurrentValue(after)")) goto done;
        if (v1.view() != L"Grace") {
            std::fprintf(stderr, "FAIL: post-SetValue='%ls' expected 'Grace'\n", v1.view().c_str());
            goto done;
        }

        ComPtr<IUIAutomationTextRange> doc1;
        if (!check_hr(txtp->get_DocumentRange(doc1.put()), "get_DocumentRange(after)") || !doc1) goto done;
        BstrGuard dt1;
        if (!check_hr(doc1->GetText(-1, &dt1.s), "DocumentRange::GetText(after)")) goto done;
        if (dt1.view() != L"Grace") {
            std::fprintf(stderr, "FAIL: post-SetValue DocumentRange='%ls' expected 'Grace'\n", dt1.view().c_str());
            goto done;
        }

        std::printf("UIA_SLICE_OK children=%d root='%ls' toggled=1 value='%ls'\n",
                    child_count, root_name.c_str(), dt1.view().c_str());
        exit_code = 0;
    }

done:
    PostMessageW(hwnd, WM_CLOSE, 0, 0);
    if (co_owned) CoUninitialize();
    return exit_code;
}
