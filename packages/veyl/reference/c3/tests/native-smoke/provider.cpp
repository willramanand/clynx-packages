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
constexpr uint64_t editor_id=8,run_id=9;
constexpr uint32_t window_role=133,button_role=18,editor_role=17,run_role=1,click_action=0,selection_action=18,value_action=20;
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
ComPtr<IUIAutomationElement> own_control(IUIAutomation* automation,HWND window,CONTROLTYPEID expected,const wchar_t* label) {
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
        if(type==expected&&name_of(child.Get())==label)return child;
        ComPtr<IUIAutomationElement> next;
        hr=walker->GetNextSiblingElement(child.Get(),&next);child=next;
    }
    throw std::runtime_error("synthetic child missing from own subtree");
}
ComPtr<IUIAutomationInvokePattern> invoke_pattern(IUIAutomationElement* element) {
    ComPtr<IUIAutomationInvokePattern> result;
    hr_ok(element->GetCurrentPatternAs(UIA_InvokePatternId,IID_PPV_ARGS(&result)),"own InvokePattern");return result;
}
ComPtr<IUIAutomationValuePattern> value_pattern(IUIAutomationElement* element) {
    ComPtr<IUIAutomationValuePattern> result;
    hr_ok(element->GetCurrentPatternAs(UIA_ValuePatternId,IID_PPV_ARGS(&result)),"own ValuePattern");return result;
}
HRESULT set_value(IUIAutomationValuePattern* pattern,const std::wstring& text) {
    BSTR value=SysAllocStringLen(text.data(),static_cast<UINT>(text.size()));
    require(value!=nullptr,"allocate owning client value BSTR");
    const HRESULT result=pattern->SetValue(value);
    // The action must already own its UTF-8 bytes before caller BSTR storage
    // changes and releases, including when admission rejects the payload.
    std::memset(value,0,text.size()*sizeof(wchar_t));SysFreeString(value);return result;
}
ComPtr<IUIAutomationTextRange> selection_range(IUIAutomationElement* element) {
    ComPtr<IUIAutomationTextPattern> pattern;
    hr_ok(element->GetCurrentPatternAs(UIA_TextPatternId,IID_PPV_ARGS(&pattern)),"own TextPattern");
    ComPtr<IUIAutomationTextRange> range;hr_ok(pattern->get_DocumentRange(&range),"own DocumentRange");
    int moved=0;
    hr_ok(range->MoveEndpointByUnit(TextPatternRangeEndpoint_End,TextUnit_Character,-1,&moved),"own range end");
    require(moved==-1,"one native character removed from end");
    hr_ok(range->MoveEndpointByUnit(TextPatternRangeEndpoint_Start,TextUnit_Character,1,&moved),"own range start");
    require(moved==1,"one native character removed from start");
    BSTR text=nullptr;hr_ok(range->GetText(-1,&text),"own selected range text");
    const std::wstring copied(text ? text:L"",text ? SysStringLen(text):0);SysFreeString(text);
    require(copied==L"\u00E9\U0001F600","native character boundaries preserve Unicode");return range;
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
            auto original=own_control(automation.Get(),exchange.window,UIA_ButtonControlTypeId,L"Synthetic original");
            auto editor=own_control(automation.Get(),exchange.window,UIA_EditControlTypeId,L"Synthetic editor");
            auto original_value=value_pattern(editor.Get());
            auto original_selection=selection_range(editor.Get());
            RECT bounds{};hr_ok(original->get_CurrentBoundingRectangle(&bounds),"own bounds");
            POINT origin{0,0};require(ClientToScreen(exchange.window,&origin)!=FALSE,"own ClientToScreen");
            require(bounds.left==origin.x+12&&bounds.top==origin.y+16&&bounds.right-bounds.left==80&&bounds.bottom-bounds.top==24,"native copied device bounds");
            BOOL enabled=FALSE;hr_ok(original->get_CurrentIsEnabled(&enabled),"own enabled");require(enabled!=FALSE,"synthetic button enabled");
            auto original_invoke=invoke_pattern(original.Get());
            hr_ok(original_invoke->Invoke(),"synthetic original Invoke");
            std::wstring owned=L"owned \u00E9 \U0001F600";
            hr_ok(set_value(original_value.Get(),owned),"synthetic owned Unicode SetValue");
            owned.assign(L"caller storage replaced after SetValue");
            hr_ok(original_selection->Select(),"synthetic text range Select");
            std::wstring boundary(A11Y_REQUEST_TEXT,L'x');
            hr_ok(set_value(original_value.Get(),boundary),"exact copied value capacity");
            // 1.5S: hostile same-desktop client input. The vendored provider
            // must reject (not panic/abort) an unpaired surrogate and must
            // bound length before converting or allocating. Each rejection
            // counts once as unsupported in bridge status; nothing is queued.
            const std::wstring unpaired=std::wstring(L"ab")+static_cast<wchar_t>(0xD800)+L"cd";
            const HRESULT malformed=set_value(original_value.Get(),unpaired);
            report_hr("unpaired-surrogate-value",malformed);
            require(FAILED(malformed),"unpaired surrogate SetValue must fail");
            std::wstring huge((1U<<20)/sizeof(wchar_t),L'y'); // 1 MiB of UTF-16
            const HRESULT oversize=set_value(original_value.Get(),huge);
            huge.clear();huge.shrink_to_fit();
            report_hr("one-mib-value",oversize);
            require(FAILED(oversize),"1 MiB SetValue must fail before conversion");
            boundary.push_back(L'x');
            // Over the copied cap in UTF-16 units: rejected by the provider
            // before conversion, so the client observes an error.
            const HRESULT over=set_value(original_value.Get(),boundary);
            report_hr("over-capacity-value",over);
            require(FAILED(over),"over copied value capacity must fail");
            // Within the UTF-16 cap (1025 units) but over the copied UTF-8 cap
            // (2050 bytes): the provider forwards it (S_OK) and the bridge
            // counts it unsupported without queueing.
            const std::wstring wide_utf8(A11Y_REQUEST_TEXT/2+1,static_cast<wchar_t>(0x00E9));
            const HRESULT utf8_over=set_value(original_value.Get(),wide_utf8);
            report_hr("utf8-over-capacity-value",utf8_over);
            require(utf8_over==S_OK,"UTF-16-bounded value over UTF-8 cap reaches bridge");
            exchange.phase.store(3,std::memory_order_release);
            client_wait(exchange,4);
            hr_ok(set_value(original_value.Get(),L"queued before publication"),"queued revision SetValue");
            exchange.phase.store(5,std::memory_order_release);
            client_wait(exchange,6);
            for(uint32_t index=0;index<A11Y_QUEUE+2;++index) {
                const auto value=std::wstring(L"fifo-")+std::to_wstring(index);
                hr_ok(set_value(original_value.Get(),value),"bounded queue SetValue");
            }
            exchange.phase.store(7,std::memory_order_release);
            client_wait(exchange,8);
            BSTR late_name=nullptr;HRESULT late=original->get_CurrentName(&late_name);SysFreeString(late_name);
            report_hr("removed-child-name",late);report_hr("removed-child-invoke",original_invoke->Invoke());
            report_hr("removed-editor-value",set_value(original_value.Get(),L"removed"));
            report_hr("removed-editor-selection",original_selection->Select());
            exchange.phase.store(9,std::memory_order_release);
            client_wait(exchange,10);
            auto replacement=own_control(automation.Get(),exchange.window,UIA_ButtonControlTypeId,L"Synthetic replacement");
            auto replacement_editor=own_control(automation.Get(),exchange.window,UIA_EditControlTypeId,L"Synthetic editor");
            BOOL same=TRUE;hr_ok(automation->CompareElements(original.Get(),replacement.Get(),&same),"CompareElements incarnations");
            require(same==FALSE,"reintroduced incarnation must not alias old native provider");
            auto replacement_invoke=invoke_pattern(replacement.Get());
            hr_ok(replacement_invoke->Invoke(),"synthetic replacement Invoke");
            auto replacement_value=value_pattern(replacement_editor.Get());
            auto replacement_selection=selection_range(replacement_editor.Get());
            hr_ok(set_value(replacement_value.Get(),L"replacement"),"replacement editor SetValue");
            hr_ok(replacement_selection->Select(),"replacement text range Select");
            report_hr("reintroduced-old-editor-value",set_value(original_value.Get(),L"old incarnation"));
            report_hr("reintroduced-old-editor-selection",original_selection->Select());
            exchange.phase.store(11,std::memory_order_release);
            client_wait(exchange,12);
            late_name=nullptr;late=replacement->get_CurrentName(&late_name);SysFreeString(late_name);
            report_hr("cleared-child-name",late);report_hr("cleared-child-invoke",replacement_invoke->Invoke());
            report_hr("cleared-editor-value",set_value(replacement_value.Get(),L"cleared"));
            report_hr("cleared-editor-selection",replacement_selection->Select());
            exchange.phase.store(13,std::memory_order_release);
            client_wait(exchange,14);
            late_name=nullptr;late=replacement->get_CurrentName(&late_name);SysFreeString(late_name);
            report_hr("destroyed-child-name",late);report_hr("destroyed-child-invoke",replacement_invoke->Invoke());
            report_hr("destroyed-editor-value",set_value(replacement_value.Get(),L"destroyed"));
            report_hr("destroyed-editor-selection",replacement_selection->Select());
            // All owned UIA references release on this initialized client thread.
        }
        exchange.phase.store(15,std::memory_order_release);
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
    std::memset(&packet,0,sizeof(packet));packet.abi=A11Y_ABI;packet.tree=tree_id;packet.revision=revision;packet.node_count=child?4U:1U;
    auto& root=packet.nodes[0];root.id=0;root.incarnation=1;root.role=window_role;root.geometry=1;root.bounds[2]=320;root.bounds[3]=240;
    for(auto& value:root.states)value=UINT32_MAX;
    set_text(packet,root.strings[0],"Synthetic hidden root");
    if(child) {
        auto& node=packet.nodes[1];node.id=child_id;node.incarnation=incarnation;node.role=button_role;node.actions=1U<<click_action;
        for(auto& value:node.states)value=UINT32_MAX;
        node.geometry=1;node.bounds[0]=12;node.bounds[1]=16;node.bounds[2]=80;node.bounds[3]=24;
        set_text(packet,node.strings[0],incarnation==1?"Synthetic original":"Synthetic replacement");
        auto& editor=packet.nodes[2];editor.id=editor_id;editor.incarnation=incarnation;editor.role=editor_role;
        editor.actions=(1U<<value_action)|(1U<<selection_action);editor.geometry=1;
        editor.bounds[0]=12;editor.bounds[1]=48;editor.bounds[2]=160;editor.bounds[3]=24;
        for(auto& value:editor.states)value=UINT32_MAX;
        editor.selection=1;editor.anchor=run_id;editor.focus=run_id;editor.focus_character=4;
        set_text(packet,editor.strings[0],"Synthetic editor");
        auto& run=packet.nodes[3];run.id=run_id;run.incarnation=incarnation;run.parent=editor_id;run.role=run_role;
        for(auto& value:run.states)value=UINT32_MAX;
        run.characters=1;run.character_count=4;
        set_text(packet,run.strings[2],"A\xC3\xA9\xF0\x9F\x98\x80Z");
        packet.character_count=4;packet.characters[0]=1;packet.characters[1]=2;packet.characters[2]=4;packet.characters[3]=1;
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
        require(ptah_accessibility_status(current,&value)==0,"native bridge status");return value;
    }
    void publish(A11ySnapshot* snapshot) {
        require(ptah_accessibility_publish(provider(),snapshot)==0,"native bridge publish");
        // UIA-capable operations may reenter. Followup authority is reacquired.
        require(status().revision==snapshot->revision,"published native revision");
    }
    uint32_t drain(A11yRequest* request,uint32_t capacity) {
        uint32_t count=0;require(ptah_accessibility_drain(provider(),request,capacity,&count)==0,"native copied action drain");return count;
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
        const auto title=std::string("Ptah own hidden provider ")+std::to_string(GetCurrentProcessId());
        std::memcpy(options.title,title.data(),title.size());options.title_length=static_cast<uint32_t>(title.size());
        options.width=320;options.height=240;options.x=64;options.y=64;
        options.flags=WINDOW_POSITIONED|WINDOW_TITLEBAR; // Explicitly no SHOW or FOCUS.
        require((options.flags&(WINDOW_SHOW|WINDOW_FOCUS))==0,"hidden options");
        owner.window=platform_window_open_options(&options);require(owner.window!=nullptr,"production hidden window creation");
        WindowHandles handles{};require(platform_window_handles(owner.window,&handles)==1,"own private handles");owner.hwnd=static_cast<HWND>(handles.window);
        require(!IsWindowVisible(owner.hwnd),"created own window is hidden");
        const void* provider=nullptr;A11yTarget target{};uint64_t serial=0;
        require(platform_window_accessibility_get(owner.window,&provider,&target,&serial,1)==1&&!provider,"prepare native token");
        require(ptah_accessibility_create(&target,nullptr,&provider)==0&&provider,"AT-first bridge installation");
        if(platform_window_accessibility_attach(owner.window,target.generation,provider,ptah_accessibility_message,ptah_accessibility_release)!=1) {
            ptah_accessibility_release(provider);throw std::runtime_error("production provider attachment");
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
        require(ptah_accessibility_publish(owner.provider(),snapshot.get())==1,"invalid first full publication rejected");
        require(owner.status().tree==0&&owner.status().revision==0,"failed first publication preserves unbound placeholder");
        snapshot->nodes[1].bounds[2]=80;owner.publish(snapshot.get());
        snapshot->revision=2;snapshot->focus=999;
        require(ptah_accessibility_publish(owner.provider(),snapshot.get())==1,"invalid later full publication rejected");
        require(owner.status().tree==tree_id&&owner.status().revision==1,"failed later publication preserves prior native tree");
        snapshot->focus=0;snapshot->characters[1]=3;
        require(ptah_accessibility_publish(owner.provider(),snapshot.get())==1,"split UTF-8 native character rejected");
        snapshot->characters[1]=2;snapshot->nodes[2].focus_character=5;
        require(ptah_accessibility_publish(owner.provider(),snapshot.get())==1,"out-of-range native text selection rejected");
        require(owner.status().revision==1,"malformed text snapshot preserves native publication");
        // Published node/string/character data must be owned by the bridge.
        std::memset(snapshot.get(),0,sizeof(*snapshot));
        for(unsigned i=0;i<3;++i)owner.pump();const auto before_action=owner.dirty_polls;
        owner.exchange.phase.store(2,std::memory_order_release);owner.wait_phase(3);
        for(unsigned i=0;i<5;++i){owner.pump();Sleep(1);}
        auto request=std::make_unique<A11yRequest[]>(A11Y_QUEUE);
        require(owner.drain(request.get(),A11Y_QUEUE)==4,"four original copied actions");
        require(request[0].action==click_action&&request[0].target.tree==tree_id&&request[0].target.revision==1&&request[0].target.id==child_id&&request[0].target.incarnation==1,"original stamped action");
        const std::string unicode="owned \xC3\xA9 \xF0\x9F\x98\x80";
        require(request[1].action==value_action&&request[1].kind==2&&request[1].length==unicode.size()&&std::memcmp(request[1].value,unicode.data(),unicode.size())==0,"owned Unicode native value payload");
        require(request[2].action==selection_action&&request[2].kind==8&&request[2].anchor==run_id&&request[2].focus==run_id&&request[2].anchor_character==1&&request[2].focus_character==3,"copied native text run and character selection");
        require(request[3].action==value_action&&request[3].kind==2&&request[3].length==A11Y_REQUEST_TEXT,"exact 2048 byte native value accepted");
        for(uint32_t index=0;index<request[3].length;++index)require(request[3].value[index]=='x',"boundary native value bytes");
        for(unsigned index=1;index<4;++index)require(request[index].target.tree==tree_id&&request[index].target.revision==1&&request[index].target.id==editor_id&&request[index].target.incarnation==1,"original editor action stamps");
        require(owner.status().unsupported==4&&owner.status().pending==0,"malformed, 1 MiB, over-capacity and over-UTF-8-capacity values rejected without queue admission");
        require(owner.dirty_polls>before_action,"real native scoped action wake");
        make_snapshot(*snapshot,2,true);owner.publish(snapshot.get());owner.exchange.phase.store(4,std::memory_order_release);owner.wait_phase(5);
        require(owner.status().pending==1,"queued native value before next publication");
        make_snapshot(*snapshot,3,true);owner.publish(snapshot.get());
        require(owner.drain(request.get(),A11Y_QUEUE)==1&&request[0].target.revision==2&&request[0].target.id==editor_id&&request[0].target.incarnation==1,"queued native action retains request-time revision");
        const auto before_burst=owner.dirty_polls;
        owner.exchange.phase.store(6,std::memory_order_release);owner.wait_phase(7);
        const auto bounded=owner.status();require(bounded.pending==A11Y_QUEUE&&bounded.dropped==2,"native action queue bounded at 128 with two drops");
        uint32_t zero_count=999;
        require(ptah_accessibility_drain(owner.provider(),nullptr,0,&zero_count)==2&&zero_count==999,"zero-capacity drain reports capacity without output writes");
        require(owner.status().pending==A11Y_QUEUE,"zero-capacity drain preserves pending native requests");
        require(owner.drain(request.get(),A11Y_QUEUE)==A11Y_QUEUE,"drain bounded native action queue");
        for(uint32_t index=0;index<A11Y_QUEUE;++index) {
            const auto expected=std::string("fifo-")+std::to_string(index);
            require(request[index].action==value_action&&request[index].kind==2&&request[index].length==expected.size()&&std::memcmp(request[index].value,expected.data(),expected.size())==0,"native queued value FIFO");
            require(request[index].target.tree==tree_id&&request[index].target.revision==3&&request[index].target.id==editor_id&&request[index].target.incarnation==1,"native queue request stamps");
        }
        require(owner.status().pending==0&&owner.dirty_polls>before_burst,"native queue drains and scoped wake reaches owning pump");
        make_snapshot(*snapshot,4,false);owner.publish(snapshot.get());owner.exchange.phase.store(8,std::memory_order_release);owner.wait_phase(9);
        require(owner.drain(request.get(),A11Y_QUEUE)==0,"removed child and editor must not enqueue late actions");
        make_snapshot(*snapshot,5,true,2);owner.publish(snapshot.get());owner.exchange.phase.store(10,std::memory_order_release);owner.wait_phase(11);
        require(owner.drain(request.get(),A11Y_QUEUE)==3,"replacement Invoke value and selection only");
        require(request[0].target.revision==5&&request[0].target.incarnation==2&&request[0].target.id==child_id,"replacement stamped incarnation");
        for(unsigned index=1;index<3;++index)require(request[index].target.tree==tree_id&&request[index].target.revision==5&&request[index].target.incarnation==2&&request[index].target.id==editor_id,"replacement editor incarnation stamps");
        require(request[1].action==value_action&&request[2].action==selection_action&&request[2].anchor==run_id&&request[2].focus==run_id,"replacement native editor actions");
        owner.provider(&target);require(platform_window_accessibility_clear(owner.window)==1,"production provider clear");
        require(owner.provider()==nullptr,"clear removes native owner");
        require(target.wake(target.hwnd,target.generation,target.identity,target.message)==0,"retired target wake rejected");
        for(unsigned i=0;i<3;++i)owner.pump();const auto before_stale=owner.dirty_polls;
        require(PostMessageW(owner.hwnd,target.message,static_cast<WPARAM>(target.generation),static_cast<LPARAM>(target.identity))!=FALSE,"post own retired token");
        owner.pump();require(owner.dirty_polls==before_stale,"real native recipient ignores retired token");
        owner.exchange.phase.store(12,std::memory_order_release);owner.wait_phase(13);
        require(owner.provider()==nullptr,"late cleared client must not reinstall provider");
        platform_window_close(owner.window);owner.window=nullptr;
        require(!IsWindow(owner.hwnd),"own HWND destroyed");
        require(target.wake(target.hwnd,target.generation,target.identity,target.message)==0,"destroyed target wake rejected");
        owner.exchange.phase.store(14,std::memory_order_release);
        const auto end=GetTickCount64()+deadline_ms;
        while(!owner.exchange.client_done.load()){require(GetTickCount64()<end,"client completion timeout");Sleep(1);}
        require(!owner.exchange.cancelled.load()&&owner.exchange.phase.load()==15,"client completion");
        std::printf("T198 PASS hidden production window/placeholder/demand/publish/properties/actions/incarnations/retirement; no shown window, focus/input, clipboard, or AT qualification\n");
        std::printf("T261 PASS native UIA ValuePattern/TextPattern copied Unicode/value boundary/selection/stamps/queue/wake/stale providers; malformed/oversize PCWSTR rejected; native focus gap remains\n");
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
