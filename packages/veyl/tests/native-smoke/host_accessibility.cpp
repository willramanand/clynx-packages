// Focused two-hidden-Host SDK UIA action probe; no screen reader qualification.
// SDK client pattern follows provider.cpp and AccessKit 0.34.0 tests
// (AccessKit Authors, MIT OR Apache-2.0). No hand-written COM ABI.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <objbase.h>
#include <oleauto.h>
#include <UIAutomation.h>
#include <wrl/client.h>
#include <atomic>
#include <cstdio>
#include <stdexcept>
#include <string>
#include <thread>
using Microsoft::WRL::ComPtr;
namespace {
struct Probe { HWND windows[2]; std::atomic<int> phase{0},command{0}; std::thread client; };
void require(bool ok,const char* message) { if(!ok)throw std::runtime_error(message); }
void checked(HRESULT hr,const char* message) {
    if(FAILED(hr)){std::fprintf(stderr,"NATIVE_HOST_ACCESSIBILITY %s HRESULT=0x%08lX\n",message,static_cast<unsigned long>(hr));throw std::runtime_error(message);}
}
std::wstring name(IUIAutomationElement* element) {
    BSTR value=nullptr;checked(element->get_CurrentName(&value),"CurrentName");
    std::wstring result(value ? value:L"",value ? SysStringLen(value):0);SysFreeString(value);return result;
}
void wait(Probe& probe,int command) {
    const auto deadline=GetTickCount64()+8000;
    while(probe.command.load()<command){require(GetTickCount64()<deadline,"bounded owner handshake");Sleep(1);}
}
ComPtr<IUIAutomationElement> child(IUIAutomation* client,HWND window,const wchar_t* label,CONTROLTYPEID expected) {
    ComPtr<IUIAutomationElement> root;checked(client->ElementFromHandle(window,&root),"own ElementFromHandle");
    ComPtr<IUIAutomationTreeWalker> walker;checked(client->get_ControlViewWalker(&walker),"ControlViewWalker");
    ComPtr<IUIAutomationElement> current;checked(walker->GetFirstChildElement(root.Get(),&current),"own first child");
    // Immediate children only; never parent, desktop, or another app's subtree.
    for(unsigned i=0;current&&i<32;++i){
        CONTROLTYPEID role=0;checked(current->get_CurrentControlType(&role),"CurrentControlType");
        if(role==expected&&name(current.Get())==label)return current;
        ComPtr<IUIAutomationElement> next;checked(walker->GetNextSiblingElement(current.Get(),&next),"own sibling");current=next;
    }
    throw std::runtime_error("own committed semantic child missing");
}
void inspect(IUIAutomationElement* editor,const wchar_t* expected=L"A\u0301\U0001F600\nB",const wchar_t* selected=L"\U0001F600\nB") {
    ComPtr<IUIAutomationValuePattern> value;checked(editor->GetCurrentPatternAs(UIA_ValuePatternId,IID_PPV_ARGS(&value)),"ValuePattern");
    BSTR text=nullptr;checked(value->get_CurrentValue(&text),"CurrentValue");
    std::wstring copied(text ? text:L"",text ? SysStringLen(text):0);SysFreeString(text);
    require(copied==expected,"copied Unicode editor value");
    ComPtr<IUIAutomationTextPattern> pattern;checked(editor->GetCurrentPatternAs(UIA_TextPatternId,IID_PPV_ARGS(&pattern)),"TextPattern");
    ComPtr<IUIAutomationTextRangeArray> selection;checked(pattern->GetSelection(&selection),"GetSelection");
    int count=0;checked(selection->get_Length(&count),"selection length");require(count==1,"one actual native selection");
    ComPtr<IUIAutomationTextRange> range;checked(selection->GetElement(0,&range),"selection range");
    text=nullptr;checked(range->GetText(-1,&text),"selection text");
    copied.assign(text ? text:L"",text ? SysStringLen(text):0);SysFreeString(text);
    require(copied==selected,"committed grapheme selection maps through UIA");
}
ComPtr<IUIAutomationValuePattern> value_pattern(IUIAutomationElement* editor) {
    ComPtr<IUIAutomationValuePattern> result;checked(editor->GetCurrentPatternAs(UIA_ValuePatternId,IID_PPV_ARGS(&result)),"action ValuePattern");return result;
}
HRESULT set_value(IUIAutomationValuePattern* pattern,const wchar_t* text) {
    BSTR value=SysAllocString(text);require(value!=nullptr,"allocate SDK SetValue BSTR");
    const HRESULT result=pattern->SetValue(value);SysFreeString(value);return result;
}
void unavailable(HRESULT result,const char* label,bool value_pattern=false) {
    std::printf("NATIVE_HOST_ACCESSIBILITY %s=0x%08lX\n",label,static_cast<unsigned long>(result));std::fflush(stdout);
    require(result==UIA_E_ELEMENTNOTAVAILABLE||(value_pattern&&result==UIA_E_INVALIDOPERATION),"retired native action rejects unavailable/invalid-operation provider");
}
void retired(IUIAutomationElement* element,const char* label) {
    BSTR value=nullptr;const HRESULT hr=element->get_CurrentName(&value);SysFreeString(value);
    std::printf("NATIVE_HOST_ACCESSIBILITY %s=0x%08lX\n",label,static_cast<unsigned long>(hr));std::fflush(stdout);
    require(hr==UIA_E_ELEMENTNOTAVAILABLE,"retired native child reports unavailable");
}
void run(Probe& probe) {
    const HRESULT initialized=CoInitializeEx(nullptr,COINIT_MULTITHREADED);
    try {
        checked(initialized,"CoInitializeEx MTA");
        {
            ComPtr<IUIAutomation> client;checked(CoCreateInstance(CLSID_CUIAutomation8,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&client)),"CUIAutomation8");
            ComPtr<IUIAutomation2> settings;checked(client.As(&settings),"IUIAutomation2");
            checked(settings->put_AutoSetFocus(FALSE),"client AutoSetFocus false");
            BOOL automatic_focus=TRUE;checked(settings->get_AutoSetFocus(&automatic_focus),"client AutoSetFocus readback");
            require(!automatic_focus,"client focus setting remains disabled");
            for(auto window:probe.windows){
                DWORD process=0;require(GetWindowThreadProcessId(window,&process)!=0&&process==GetCurrentProcessId()&&!IsWindowVisible(window),"client receives only own hidden HWNDs");
                ComPtr<IUIAutomationElement> placeholder;checked(client->ElementFromHandle(window,&placeholder),"own placeholder");
                CONTROLTYPEID role=0;checked(placeholder->get_CurrentControlType(&role),"placeholder role");require(role==UIA_WindowControlTypeId,"placeholder is Window");
            }
            probe.phase.store(1);wait(probe,2);
            auto button0=child(client.Get(),probe.windows[0],L"Host button zero",UIA_ButtonControlTypeId);
            auto button1=child(client.Get(),probe.windows[1],L"Host button one",UIA_ButtonControlTypeId);
            auto editor0=child(client.Get(),probe.windows[0],L"Host editor zero",UIA_EditControlTypeId);
            auto editor1=child(client.Get(),probe.windows[1],L"Host editor one",UIA_EditControlTypeId);
            inspect(editor0.Get());inspect(editor1.Get());
            BOOL same=TRUE;checked(client->CompareElements(editor0.Get(),editor1.Get(),&same),"peer CompareElements");require(!same,"independent native editor identity");
            auto value0=value_pattern(editor0.Get());
            checked(set_value(value0.Get(),L"Z\u0301\U0001F642\nC"),"SDK SetValue queues own editor action");
            probe.phase.store(3);wait(probe,4);
            inspect(editor0.Get(),L"Z\u0301\U0001F642\nC",L"");inspect(editor1.Get());
            ComPtr<IUIAutomationTextPattern> text0;checked(editor0->GetCurrentPatternAs(UIA_TextPatternId,IID_PPV_ARGS(&text0)),"action TextPattern");
            ComPtr<IUIAutomationTextRange> document0;checked(text0->get_DocumentRange(&document0),"own document range");
            checked(document0->Select(),"SDK Select queues own editor selection");
            probe.phase.store(5);wait(probe,6);
            inspect(editor0.Get(),L"Z\u0301\U0001F642\nC",L"Z\u0301\U0001F642\nC");inspect(editor1.Get());
            ComPtr<IUIAutomationInvokePattern> invoke0;checked(button0->GetCurrentPatternAs(UIA_InvokePatternId,IID_PPV_ARGS(&invoke0)),"action InvokePattern");
            checked(invoke0->Invoke(),"SDK Invoke queues own button action");
            probe.phase.store(7);wait(probe,8);
            BOOL read_only=FALSE;checked(value0->get_CurrentIsReadOnly(&read_only),"readonly state readback");require(read_only,"owner readonly publication reaches SDK");
            const HRESULT rejected=set_value(value0.Get(),L"forbidden");require(FAILED(rejected),"readonly SDK SetValue fails");
            ComPtr<IUIAutomationValuePattern> unsupported;const HRESULT absent=button0->GetCurrentPatternAs(UIA_ValuePatternId,IID_PPV_ARGS(&unsupported));
            require(FAILED(absent)||!unsupported,"button has no unsupported ValuePattern");
            inspect(editor0.Get(),L"Z\u0301\U0001F642\nC",L"Z\u0301\U0001F642\nC");inspect(editor1.Get());
            probe.phase.store(9);wait(probe,10);
            retired(button0.Get(),"cleared-button");retired(editor0.Get(),"cleared-editor");
            // Retained SDK ValuePattern SetValue reports INVALIDOPERATION on
            // this adapter's retired editor; reads/Select/Invoke are unavailable.
            unavailable(set_value(value0.Get(),L"retired"),"cleared-set-value",true);unavailable(document0->Select(),"cleared-select");unavailable(invoke0->Invoke(),"cleared-invoke");
            require(name(button1.Get())==L"Host button one","peer survives explicit clear");inspect(editor1.Get());
            auto value1=value_pattern(editor1.Get());
            probe.phase.store(11);wait(probe,12);
            retired(button1.Get(),"closed-button");retired(editor1.Get(),"closed-editor");
            unavailable(set_value(value1.Get(),L"closed"),"closed-set-value",true);
        } // All UIA references release before this thread's COM apartment.
        probe.phase.store(13);
    } catch(const std::exception& error) {
        std::fprintf(stderr,"NATIVE_HOST_ACCESSIBILITY CLIENT FAILED: %s\n",error.what());probe.phase.store(-1);
    }
    if(SUCCEEDED(initialized))CoUninitialize();
}
}
extern "C" void* gpui_host_a11y_start(void* first,void* second) {
    auto* probe=new Probe;probe->windows[0]=static_cast<HWND>(first);probe->windows[1]=static_cast<HWND>(second);
    probe->client=std::thread([probe]{run(*probe);});return probe;
}
extern "C" int gpui_host_a11y_phase(void* opaque) {return static_cast<Probe*>(opaque)->phase.load();}
extern "C" void gpui_host_a11y_advance(void* opaque,int command) {static_cast<Probe*>(opaque)->command.store(command);}
extern "C" void gpui_host_a11y_finish(void* opaque) {auto* probe=static_cast<Probe*>(opaque);probe->client.join();delete probe;}
