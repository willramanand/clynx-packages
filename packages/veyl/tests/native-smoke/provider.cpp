// Focused hidden-window service smoke, not assistive-technology qualification.
// Follows accesskit_windows 0.34.0 src/tests/{mod,simple}.rs (AccessKit Authors,
// MIT OR Apache-2.0): unshown provider window/pump and separate COM MTA client.
// Uses the production NativeWindow recipient/token seam and pinned Rust bridge.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <objbase.h>
#include <oleauto.h>
#include <UIAutomation.h>
#include <wrl/client.h>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <functional>
#include <memory>
#include <stdexcept>
#include <thread>
#include <string>
extern "C" {
#include <window.h> // Captured project header supplied by the runner include path.
}
using Microsoft::WRL::ComPtr;

namespace {
constexpr uint64_t tree_id=0xC3198;
constexpr uint64_t child_id=7;
constexpr uint32_t window_role=133,button_role=18,click_action=0;
constexpr DWORD deadline_ms=25000;
struct Exchange {
    std::atomic<int> phase{0};
    std::atomic<bool> cancelled{false},client_done{false},watch_done{false};
    HWND window=nullptr;
};
void require(bool value,const char* message) {
    if(!value)throw std::runtime_error(message);
}
void hr_ok(HRESULT hr,const char* operation) {
    if(FAILED(hr)) {
        std::fprintf(stderr,"T198 HRESULT %s=0x%08lX\n",operation,static_cast<unsigned long>(hr));
        throw std::runtime_error(operation);
    }
}
void report_hr(const char* operation,HRESULT hr) {
    std::printf("T198 OBSERVED %s=0x%08lX\n",operation,static_cast<unsigned long>(hr));
    std::fflush(stdout);
}
std::wstring name_of(IUIAutomationElement* element) {
    BSTR text=nullptr;hr_ok(element->get_CurrentName(&text),"CurrentName");
    std::wstring result(text ? text:L"",text ? SysStringLen(text):0);SysFreeString(text);return result;
}
ComPtr<IUIAutomationElement> own_button(IUIAutomation* automation,HWND window,const wchar_t* label) {
    ComPtr<IUIAutomationElement> root;
    hr_ok(automation->ElementFromHandle(window,&root),"own ElementFromHandle");
    ComPtr<IUIAutomationTreeWalker> walker;
    hr_ok(automation->get_ControlViewWalker(&walker),"ControlViewWalker");
    ComPtr<IUIAutomationElement> child;
    HRESULT hr=walker->GetFirstChildElement(root.Get(),&child);
    // Never traverse to the window's parent/desktop or recurse outside its own
    // immediate children. OS title-bar children may occur before/after ours.
    for(unsigned index=0;SUCCEEDED(hr)&&child&&index<32;++index) {
        CONTROLTYPEID type=0;hr_ok(child->get_CurrentControlType(&type),"child CurrentControlType");
        if(type==UIA_ButtonControlTypeId&&name_of(child.Get())==label)return child;
        ComPtr<IUIAutomationElement> next;
        hr=walker->GetNextSiblingElement(child.Get(),&next);child=next;
    }
    throw std::runtime_error("synthetic child missing from own subtree");
}
ComPtr<IUIAutomationInvokePattern> invoke_pattern(IUIAutomationElement* element) {
    ComPtr<IUIAutomationInvokePattern> result;
    hr_ok(element->GetCurrentPatternAs(UIA_InvokePatternId,IID_PPV_ARGS(&result)),"own InvokePattern");return result;
}
void client_wait(Exchange& exchange,int phase) {
    const auto end=GetTickCount64()+deadline_ms;
    while(exchange.phase.load(std::memory_order_acquire)<phase) {
        require(!exchange.cancelled.load(),"client cancelled");
        require(GetTickCount64()<end,"client phase timeout");Sleep(1);
    }
}
void client_main(Exchange& exchange) {
    // Upstream deliberately leaves the provider thread's COM apartment alone.
    // Only this owning client thread initializes/uninitializes a fresh MTA.
    const HRESULT initialized=CoInitializeEx(nullptr,COINIT_MULTITHREADED);
    try {
        hr_ok(initialized,"client CoInitializeEx(MTA)");
        {
            ComPtr<IUIAutomation> automation;
            hr_ok(CoCreateInstance(CLSID_CUIAutomation8,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&automation)),"CUIAutomation8");
            // UIA clients default to setting Win32 focus before Invoke/SetValue,
            // even for an unshown host. Disable that on THIS client instance;
            // do not change provider options, other clients, or system policy.
            ComPtr<IUIAutomation2> options;
            hr_ok(automation.As(&options),"client IUIAutomation2");
            hr_ok(options->put_AutoSetFocus(FALSE),"client disable automatic focus");
            BOOL automatic_focus=TRUE;hr_ok(options->get_AutoSetFocus(&automatic_focus),"client focus option readback");
            require(automatic_focus==FALSE,"client automatic focus must be disabled");
            ComPtr<IUIAutomationElement> placeholder;
            hr_ok(automation->ElementFromHandle(exchange.window,&placeholder),"placeholder ElementFromHandle");
            CONTROLTYPEID type=0;hr_ok(placeholder->get_CurrentControlType(&type),"placeholder type");
            require(type==UIA_WindowControlTypeId,"placeholder must be a Window");
            exchange.phase.store(1,std::memory_order_release);
            client_wait(exchange,2);
            auto original=own_button(automation.Get(),exchange.window,L"Synthetic original");
            RECT bounds{};hr_ok(original->get_CurrentBoundingRectangle(&bounds),"own bounds");
            POINT origin{0,0};require(ClientToScreen(exchange.window,&origin)!=FALSE,"own ClientToScreen");
            require(bounds.left==origin.x+12&&bounds.top==origin.y+16&&bounds.right-bounds.left==80&&bounds.bottom-bounds.top==24,"native copied device bounds");
            BOOL enabled=FALSE;hr_ok(original->get_CurrentIsEnabled(&enabled),"own enabled");require(enabled!=FALSE,"synthetic button enabled");
            auto original_invoke=invoke_pattern(original.Get());
            hr_ok(original_invoke->Invoke(),"synthetic original Invoke");
            exchange.phase.store(3,std::memory_order_release);
            client_wait(exchange,4);
            BSTR late_name=nullptr;HRESULT late=original->get_CurrentName(&late_name);SysFreeString(late_name);
            report_hr("removed-child-name",late);report_hr("removed-child-invoke",original_invoke->Invoke());
            exchange.phase.store(5,std::memory_order_release);
            client_wait(exchange,6);
            auto replacement=own_button(automation.Get(),exchange.window,L"Synthetic replacement");
            BOOL same=TRUE;hr_ok(automation->CompareElements(original.Get(),replacement.Get(),&same),"CompareElements incarnations");
            require(same==FALSE,"reintroduced incarnation must not alias old native provider");
            auto replacement_invoke=invoke_pattern(replacement.Get());
            hr_ok(replacement_invoke->Invoke(),"synthetic replacement Invoke");
            exchange.phase.store(7,std::memory_order_release);
            client_wait(exchange,8);
            late_name=nullptr;late=replacement->get_CurrentName(&late_name);SysFreeString(late_name);
            report_hr("cleared-child-name",late);report_hr("cleared-child-invoke",replacement_invoke->Invoke());
            exchange.phase.store(9,std::memory_order_release);
            client_wait(exchange,10);
            late_name=nullptr;late=replacement->get_CurrentName(&late_name);SysFreeString(late_name);
            report_hr("destroyed-child-name",late);report_hr("destroyed-child-invoke",replacement_invoke->Invoke());
            // All owned UIA references release on this initialized client thread.
        }
        exchange.phase.store(11,std::memory_order_release);
    } catch(const std::exception& error) {
        std::fprintf(stderr,"T198 CLIENT FAILED: %s\n",error.what());exchange.cancelled.store(true);
    }
    if(SUCCEEDED(initialized))CoUninitialize();
    exchange.client_done.store(true,std::memory_order_release);
}
void set_text(A11ySnapshot& packet,A11yRange& range,const char* value) {
    const auto size=std::strlen(value);require(size<=A11Y_TEXT-packet.text_count,"test packet text capacity");
    range={packet.text_count,static_cast<uint32_t>(size),1};
    std::memcpy(packet.text+packet.text_count,value,size);packet.text_count+=static_cast<uint32_t>(size);
}
void make_snapshot(A11ySnapshot& packet,uint64_t revision,bool child,uint64_t incarnation=1) {
    std::memset(&packet,0,sizeof(packet));packet.abi=A11Y_ABI;packet.tree=tree_id;packet.revision=revision;packet.node_count=child?2U:1U;
    auto& root=packet.nodes[0];root.id=0;root.incarnation=1;root.role=window_role;root.geometry=1;root.bounds[2]=320;root.bounds[3]=240;
    for(auto& value:root.states)value=UINT32_MAX;
    set_text(packet,root.strings[0],"Synthetic hidden root");
    if(child) {
        auto& node=packet.nodes[1];node.id=child_id;node.incarnation=incarnation;node.role=button_role;node.actions=1U<<click_action;
        for(auto& value:node.states)value=UINT32_MAX;
        node.geometry=1;node.bounds[0]=12;node.bounds[1]=16;node.bounds[2]=80;node.bounds[3]=24;
        set_text(packet,node.strings[0],incarnation==1?"Synthetic original":"Synthetic replacement");
    }
}
struct Owner {
    NativeWindow* window=nullptr;HWND hwnd=nullptr;Exchange exchange;
    std::unique_ptr<Input> input=std::make_unique<Input>();
    uint64_t dirty_polls=0;
    void pump() {
        require(window!=nullptr,"owner window closed during pump");
        require(platform_window_poll_timeout(window,0,0,input.get())==1,"production native poll");
        require(!IsWindowVisible(hwnd),"own test window became visible");
        if(input->focused||input->down||GetFocus()==hwnd||GetActiveWindow()==hwnd) {
            std::fprintf(stderr,"T198 hidden input state phase=%d focused=%u down=%u own_thread_focus=%d own_thread_active=%d visible=%d count=%u\n",exchange.phase.load(),input->focused,input->down,GetFocus()==hwnd,GetActiveWindow()==hwnd,IsWindowVisible(hwnd),input->count);
            throw std::runtime_error("hidden test acquired input focus");
        }
        require(input->overflow==0,"own native input overflow");
        if(input->dirty)++dirty_polls;
    }
    void wait_phase(int phase) {
        const auto end=GetTickCount64()+deadline_ms;
        while(exchange.phase.load(std::memory_order_acquire)<phase) {
            require(!exchange.cancelled.load(),"client failed");require(GetTickCount64()<end,"owner phase timeout");pump();Sleep(1);
        }
        pump();
    }
    const void* provider(A11yTarget* output=nullptr) {
        const void* value=nullptr;A11yTarget target{};uint64_t serial=0;
        require(platform_window_accessibility_get(window,&value,&target,&serial,0)==1,"reacquire own native provider");
        if(output)*output=target;return value;
    }
    A11yStatus status() {
        A11yStatus value{};const void* current=provider();require(current!=nullptr,"installed provider absent");
        require(gc_a11y_status(current,&value)==0,"native bridge status");return value;
    }
    void publish(A11ySnapshot* snapshot) {
        require(gc_a11y_publish(provider(),snapshot)==0,"native bridge publish");
        // UIA-capable operations may reenter. Followup authority is reacquired.
        require(status().revision==snapshot->revision,"published native revision");
    }
    uint32_t drain(A11yRequest* request,uint32_t capacity) {
        uint32_t count=0;require(gc_a11y_drain(provider(),request,capacity,&count)==0,"native copied action drain");return count;
    }
};
int child_main() {
    Owner owner;std::thread client;
    std::thread watchdog([&owner] {
        const auto end=GetTickCount64()+deadline_ms+5000;
        while(!owner.exchange.watch_done.load()) {
            if(GetTickCount64()>=end){std::fprintf(stderr,"T198 CHILD WATCHDOG TIMEOUT\n");std::fflush(stderr);std::_Exit(124);}Sleep(10);
        }
    });
    int result=0;
    try {
        require(sizeof(Input)==platform_input_fact(1),"native Input ABI");
        WindowOptions options{};
        const auto title=std::string("GPUI-C3 own hidden provider ")+std::to_string(GetCurrentProcessId());
        std::memcpy(options.title,title.data(),title.size());options.title_length=static_cast<uint32_t>(title.size());
        options.width=320;options.height=240;options.x=64;options.y=64;
        options.flags=WINDOW_POSITIONED|WINDOW_TITLEBAR; // Explicitly no SHOW or FOCUS.
        require((options.flags&(WINDOW_SHOW|WINDOW_FOCUS))==0,"hidden options");
        owner.window=platform_window_open_options(&options);require(owner.window!=nullptr,"production hidden window creation");
        WindowHandles handles{};require(platform_window_handles(owner.window,&handles)==1,"own private handles");owner.hwnd=static_cast<HWND>(handles.window);
        require(!IsWindowVisible(owner.hwnd),"created own window is hidden");
        const void* provider=nullptr;A11yTarget target{};uint64_t serial=0;
        require(platform_window_accessibility_get(owner.window,&provider,&target,&serial,1)==1&&!provider,"prepare native token");
        require(gc_a11y_create(&target,nullptr,&provider)==0&&provider,"AT-first bridge installation");
        if(platform_window_accessibility_attach(owner.window,target.generation,provider,gc_a11y_message,gc_a11y_release)!=1) {
            gc_a11y_release(provider);throw std::runtime_error("production provider attachment");
        }
        auto initial=owner.status();require(initial.flags==1&&initial.tree==0&&initial.revision==0&&initial.generation==target.generation&&initial.generation!=0,"installed unbound status");
        owner.exchange.window=owner.hwnd;client=std::thread(client_main,std::ref(owner.exchange));
        owner.wait_phase(1);
        auto activated=owner.status();require((activated.flags&3)==3&&activated.tree==0&&activated.revision==0&&activated.demand==initial.demand+1,"placeholder single demand");
        DWORD_PTR response=0;
        require(SendMessageTimeoutW(owner.hwnd,WM_GETOBJECT,0,static_cast<LPARAM>(UiaRootObjectId),SMTO_ABORTIFHUNG,1000,&response)!=0,"repeat own WM_GETOBJECT");
        require(owner.status().demand==activated.demand,"duplicate activation must not increase demand");
        auto snapshot=std::make_unique<A11ySnapshot>();make_snapshot(*snapshot,1,true);
        snapshot->nodes[1].bounds[2]=-1;
        require(gc_a11y_publish(owner.provider(),snapshot.get())==1,"invalid first full publication rejected");
        require(owner.status().tree==0&&owner.status().revision==0,"failed first publication preserves unbound placeholder");
        snapshot->nodes[1].bounds[2]=80;owner.publish(snapshot.get());
        snapshot->revision=2;snapshot->focus=999;
        require(gc_a11y_publish(owner.provider(),snapshot.get())==1,"invalid later full publication rejected");
        require(owner.status().tree==tree_id&&owner.status().revision==1,"failed later publication preserves prior native tree");
        for(unsigned i=0;i<3;++i)owner.pump();const auto before_action=owner.dirty_polls;
        owner.exchange.phase.store(2,std::memory_order_release);owner.wait_phase(3);
        for(unsigned i=0;i<5;++i){owner.pump();Sleep(1);}
        auto request=std::make_unique<A11yRequest[]>(4);
        require(owner.drain(request.get(),4)==1,"one original copied action");
        require(request[0].action==click_action&&request[0].target.tree==tree_id&&request[0].target.revision==1&&request[0].target.id==child_id&&request[0].target.incarnation==1,"original stamped action");
        require(owner.dirty_polls>before_action,"real native scoped action wake");
        make_snapshot(*snapshot,2,false);owner.publish(snapshot.get());owner.exchange.phase.store(4,std::memory_order_release);owner.wait_phase(5);
        require(owner.drain(request.get(),4)==0,"removed child must not enqueue late action");
        make_snapshot(*snapshot,3,true,2);owner.publish(snapshot.get());owner.exchange.phase.store(6,std::memory_order_release);owner.wait_phase(7);
        require(owner.drain(request.get(),4)==1,"one replacement copied action");
        require(request[0].target.revision==3&&request[0].target.incarnation==2&&request[0].target.id==child_id,"replacement stamped incarnation");
        owner.provider(&target);require(platform_window_accessibility_clear(owner.window)==1,"production provider clear");
        require(owner.provider()==nullptr,"clear removes native owner");
        require(target.wake(target.hwnd,target.generation,target.identity,target.message)==0,"retired target wake rejected");
        for(unsigned i=0;i<3;++i)owner.pump();const auto before_stale=owner.dirty_polls;
        require(PostMessageW(owner.hwnd,target.message,static_cast<WPARAM>(target.generation),static_cast<LPARAM>(target.identity))!=FALSE,"post own retired token");
        owner.pump();require(owner.dirty_polls==before_stale,"real native recipient ignores retired token");
        owner.exchange.phase.store(8,std::memory_order_release);owner.wait_phase(9);
        require(owner.provider()==nullptr,"late cleared client must not reinstall provider");
        platform_window_close(owner.window);owner.window=nullptr;
        require(!IsWindow(owner.hwnd),"own HWND destroyed");
        require(target.wake(target.hwnd,target.generation,target.identity,target.message)==0,"destroyed target wake rejected");
        owner.exchange.phase.store(10,std::memory_order_release);
        const auto end=GetTickCount64()+deadline_ms;
        while(!owner.exchange.client_done.load()){require(GetTickCount64()<end,"client completion timeout");Sleep(1);}
        require(!owner.exchange.cancelled.load()&&owner.exchange.phase.load()==11,"client completion");
        std::printf("T198 PASS hidden production window/placeholder/demand/publish/properties/actions/incarnations/retirement; no shown window, focus/input, clipboard, or AT qualification\n");
    } catch(const std::exception& error) {
        std::fprintf(stderr,"T198 OWNER FAILED: %s\n",error.what());result=1;owner.exchange.cancelled.store(true);
    }
    if(owner.window){platform_window_close(owner.window);owner.window=nullptr;}
    if(client.joinable())client.join();
    owner.exchange.watch_done.store(true);watchdog.join();return result;
}
}
int main(int argc,char** argv) {
    if(argc!=2||std::strcmp(argv[1],"--own-hidden-child")!=0) {
        std::fprintf(stderr,"Use the opt-in check-provider.ps1 runner; this binary only runs as its own bounded hidden child.\n");return 2;
    }
    return child_main();
}
