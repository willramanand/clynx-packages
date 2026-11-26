// Actual private desktop invocation paths against fake COM/Win32 tables.
// SDK facts/apartment checks are headless; never show UI, open shell or files.
module native_desktop_services_checks;
import platform::services, platform::windows::services @public, desktop_services_checks, platform, std::io;
alias svc=module platform::services;
alias win=module platform::windows::services;
alias checks=module desktop_services_checks;
extern fn uint desktop_services_c_fact(uint index);
extern fn uint desktop_services_guid_fact(uint index);
extern fn int prompt_callback_check(uint notification,usz button,int has_cancel) @cname("platform_services_prompt_callback_check");
enum Failure { NONE, INIT, APARTMENT, CREATE_REF, OPTIONS, LABEL, CANCEL, SHOW, RESULTS_REF, COUNT, ITEM_REF, NAME_REF, UTF16, LONG_NAME, SHELL, PARSE, SELECT, SELECT_MISSING }
struct Stats { uint init,done,objects,releases,allocations,frees,shows,flags,labels,types,folders,names,shells,parses,selects,prompts,active_queries,window_checks,thread_queries; }
Stats stats;
Failure failure;
uint result_count=2;
int prompt_id=-3;
ulong owner_marker;
void* active_owner;
void* expected_owner;
bool owner_valid=true;
uint owner_thread;
win::NativeApi real;
void*[29] dialog_table; void*[10] array_table; void*[8] item_table;
win::Object dialog,array,item,folder;
fn int initialize(void* ignored,uint flags)
{ stats.init++; checks::check(flags==2,"Native dialog scope requests STA"); return failure==Failure.APARTMENT ? win::CHANGED_MODE : failure==Failure.INIT ? -1 : 1; }
fn void done() { stats.done++; }
fn uint release(win::Object* value) { stats.objects--; stats.releases++; return 0; }
fn int create(win::Guid* cls,win::Object* outer,uint context,win::Guid* iid,win::Object** output)
{ *output=&dialog; stats.objects++; checks::check(context==23 && !outer,"COM activation uses pinned CLSCTX_ALL/no aggregation"); return failure==Failure.CREATE_REF ? -1 : 0; }
fn int show(win::Object* value,void* owner)
{ stats.shows++; checks::check(owner==expected_owner,"File dialog borrows only a currently validated same-thread owner"); return failure==Failure.CANCEL ? win::CANCELLED : failure==Failure.SHOW ? -1 : 0; }
fn void* active_window() { stats.active_queries++; return active_owner; }
fn int valid_window(void* owner) { stats.window_checks++; return (int)owner_valid; }
fn uint window_thread(void* owner,uint* process) { stats.thread_queries++; return owner_thread; }
fn int flags(win::Object* value,uint settings) { stats.flags=settings; return failure==Failure.OPTIONS ? -1 : 0; }
fn int label(win::Object* value,ushort* text) { stats.labels++; return failure==Failure.LABEL ? -1 : 0; }
fn int get_results(win::Object* value,win::Object** output)
{ *output=&array; stats.objects++; return failure==Failure.RESULTS_REF ? -1 : 0; }
fn int count(win::Object* value,uint* output) { *output=result_count; return failure==Failure.COUNT ? -1 : 0; }
fn int get_item(win::Object* value,uint index,win::Object** output)
{ *output=&item; stats.objects++; return failure==Failure.ITEM_REF && index==1 ? -1 : 0; }
fn int get_result(win::Object* value,win::Object** output) { *output=&item; stats.objects++; return 0; }
fn int name(win::Object* value,uint kind,ushort** output)
{
    checks::check(kind==win::FILE_SYSTEM_PATH,"Selected names request actual filesystem paths"); stats.names++;
    uint capacity=failure==Failure.LONG_NAME ? svc::PATH_LIMIT+2 : 64;
    ushort[] words=mem::new_array(ushort,capacity); stats.allocations++;
    if (failure==Failure.LONG_NAME) { for (uint i=0;i<capacity-1;i++) words[i]='x'; }
    else
    {
        String text=stats.names%2 ? "C:/selected/a.txt" : "C:/selected/é.txt";
        win::wide(text,words)!!;
        if (failure==Failure.UTF16) { words[0]=0xd800; words[1]=0; }
    }
    *output=words.ptr; return failure==Failure.NAME_REF && stats.names==2 ? -1 : 0;
}
fn void free_native(void* value) { stats.frees++; mem::free(value); }
fn uint full(ushort* value,uint capacity,ushort* output,ushort** part)
{ ushort[12] copied={'C',':','\\','s','e','l','e','c','t','e','d',0}; foreach (i,c : copied) output[i]=c; return 11; }
fn uint attributes(ushort* value) => 0x10;
fn int parse_item(ushort* name,win::Object* unused,win::Guid* iid,win::Object** output)
{ *output=&folder; stats.objects++; return 0; }
fn int set_folder(win::Object* value,win::Object* selected) { stats.folders++; return -1; }
fn int set_name(win::Object* value,ushort* selected) { stats.labels++; return -1; }
fn int types(win::Object* value,uint count,win::Filter* filter)
{ stats.types++; checks::check(count==1 && filter.pattern[0]=='*',"Save configures source All files filter"); return 0; }
fn void* shell(void* owner,ushort* verb,ushort* target,ushort* args,ushort* directory,int show)
{ stats.shells++; checks::check(!owner && !args && !directory && show==10 && verb[0]=='o',"Shell open passes separate Unicode target and open verb without shell command composition"); return (void*)(iptr)(failure==Failure.SHELL ? 32 : 33); }
fn int parse(ushort* value,win::Object* ignored,void** output,uint mask,uint* attributes)
{ stats.parses++; *output=mem::new(ulong); stats.allocations++; return failure==Failure.PARSE && stats.parses==2 ? -1 : 0; }
fn int select(void* directory,uint count,void** files,uint flags)
{ stats.selects++; return failure==Failure.SELECT_MISSING ? -2147024894 : failure==Failure.SELECT ? -1 : 0; }
fn int prompt(win::NativePrompt* request,int* selected)
{ stats.prompts++; checks::check(request.owner==expected_owner,"TaskDialog bridge receives only the immediate validated modal owner"); checks::check(request.level==1 && request.count==3 && request.message[0]=='M' && request.detail[0]=='D',"Task prompt receives copied level/message/detail and three semantic buttons"); *selected=prompt_id; return failure==Failure.CANCEL ? win::CANCELLED : failure==Failure.SHOW ? -1 : 0; }
fn void reset(Failure mode=Failure.NONE)
{ checks::check(!stats.objects && stats.allocations==stats.frees,"Previous native test releases every returned object/allocation"); stats={}; failure=mode; result_count=2; prompt_id=-3; active_owner=null; expected_owner=null; owner_valid=true; owner_thread=platform::thread_id(); }
fn void balanced()
{ checks::check(!stats.objects && stats.allocations==stats.frees && stats.done==(failure==Failure.INIT || failure==Failure.APARTMENT ? 0 : stats.init),"Every success/cancel/error path balances native outputs and only owned COM initialization"); }
fn void sdk()
{
    uint[*] expected={2,23,0x1000,0x200,0x20,0x80058000,bitcast(win::CANCELLED,uint),bitcast(win::CHANGED_MODE,uint),0x80070002,3,9,18,27,4,12,15,20,7,8,5,
        (uint)win::NativeButton::size,(uint)$reflect(win::NativeButton.label).offset,(uint)win::NativePrompt::size,(uint)$reflect(win::NativePrompt.buttons).offset,2,1,2,10,65001,8,128,(uint)$reflect(win::NativePrompt.owner).offset};
    foreach (i,value : expected) checks::check(desktop_services_c_fact((uint)i)==value,"Independent SDK facts verify COM slots/constants/private flat prompt layout");
    win::Guid*[5] guids={&win::open_class,&win::save_class,&win::open_iid,&win::save_iid,&win::item_iid};
    foreach (index,guid : guids) for (uint byte=0;byte<16;byte++) checks::check(desktop_services_guid_fact((uint)index*16+byte)==((char*)guid)[byte],"Independent SDK GUID bytes match private activation/interface identities");
    checks::check(prompt_callback_check(2,2,0)==1 && prompt_callback_check(2,2,1)==0 && prompt_callback_check(2,1,0)==0,"Actual TaskDialog callback vetoes Esc/X without an offered Cancel button, without displaying UI");
    int outer=win::initialize(null,2);
    if (outer>=0)
    {
        win::Apartment scope; scope.open()!!; checks::check(scope.owned,"Actual nested STA scope owns its S_FALSE reference"); scope.close(); scope.close(); win::uninitialize();
    }
    else { checks::check(outer==win::CHANGED_MODE,"Native headless apartment failure is an existing different apartment"); win::Apartment scope; checks::check(checks::@fault_is(scope.open(),svc::APARTMENT_MISMATCH) && !scope.owned,"Actual apartment mismatch never uninitializes prior ownership"); }
}
fn void run() @noinline
{
    sdk(); real=win::api; defer win::api=real;
    dialog_table[2]=(void*)&release; dialog_table[3]=(void*)&show; dialog_table[4]=(void*)&types;
    dialog_table[9]=(void*)&flags; dialog_table[12]=(void*)&set_folder; dialog_table[15]=(void*)&set_name; dialog_table[18]=(void*)&label; dialog_table[20]=(void*)&get_result; dialog_table[27]=(void*)&get_results;
    array_table[2]=(void*)&release; array_table[7]=(void*)&count; array_table[8]=(void*)&get_item; item_table[2]=(void*)&release; item_table[5]=(void*)&name;
    dialog={&dialog_table[0]}; array={&array_table[0]}; item={&item_table[0]}; folder={&item_table[0]};
    win::api={&initialize,&done,&create,&free_native,real.to16,real.to8,&parse_item,&full,&attributes,&shell,&parse,&select,&prompt,&active_window,&valid_window,&window_thread};
    svc::Context context; context.init()!!; svc::Path[2] paths;
    svc::OpenOptions options={.kind=svc::OpenKind.FOLDERS,.multiple=true,.prompt=svc::label("Choose")!!};
    reset(); svc::PathSelection chosen=context.choose_paths(options,paths[..])!!;
    checks::check(chosen.count==2 && paths[1].value()!!=="C:/selected/é.txt" && stats.flags==(0x1000|0x200|0x20) && stats.labels==1,"Actual native open/folder/multiple COM calls copy UTF8 selections and source flags"); balanced();
    reset(); result_count=1; checks::check(context.choose_paths({},paths[..])!!.count==1 && stats.flags==0x1000 && !stats.labels,"File-only single-selection mode keeps source flags and default button label"); balanced();
    Failure[11] failures={Failure.INIT,Failure.APARTMENT,Failure.CREATE_REF,Failure.OPTIONS,Failure.LABEL,Failure.SHOW,Failure.RESULTS_REF,Failure.COUNT,Failure.ITEM_REF,Failure.NAME_REF,Failure.UTF16};
    foreach (mode : failures)
    {
        reset(mode); paths[0]=svc::path("unchanged")!!;
        fault expected=mode==Failure.APARTMENT ? svc::APARTMENT_MISMATCH : svc::NATIVE_FAILED;
        checks::check(checks::@fault_is(context.choose_paths(options,paths[..]),expected) && paths[0].value()!!=="unchanged" && !context.busy,"Late native failure preserves all caller output and restores context"); balanced();
    }
    reset(Failure.LONG_NAME); checks::check(checks::@fault_is(context.choose_paths(options,paths[..]),svc::CAPACITY),"Oversize native result is distinct from cancellation/native failure"); balanced();
    reset(); result_count=33; checks::check(checks::@fault_is(context.choose_paths(options,paths[..]),svc::CAPACITY) && !stats.names,"Native result count preflights before copying any path"); balanced();
    reset(); paths[0]=svc::path("unchanged")!!; checks::check(checks::@fault_is(context.choose_paths(options,paths[:1]),svc::CAPACITY) && !stats.names && paths[0].value()!!=="unchanged","Caller output capacity faults before native names or partial publication"); balanced();
    reset(Failure.CANCEL); paths[0]=svc::path("unchanged")!!;
    checks::check(context.choose_paths(options,paths[..])!!.state==svc::DialogState.CANCELLED && paths[0].value()!!=="unchanged","Native cancellation leaves outputs untouched"); balanced();
    reset(); result_count=0; checks::check(context.choose_paths(options,paths[..])!!.state==svc::DialogState.CANCELLED,"Source zero-result selection is cancellation"); balanced();
    svc::SaveOptions save={svc::path("C:/selected")!!,svc::label("new.txt")!!};
    reset(); checks::check(context.save_path(save,&paths[0])!!==svc::DialogState.ACCEPTED && stats.folders==1 && stats.types==1 && stats.labels==1,"Save uses folder/name hints best-effort, All files filter, copied result and scoped cleanup"); balanced();
    reset(Failure.CANCEL); checks::check(context.save_path(save,&paths[0])!!==svc::DialogState.CANCELLED,"Save cancellation remains separate"); balanced();
    reset(Failure.SHOW); paths[0]=svc::path("unchanged")!!; checks::check(checks::@fault_is(context.save_path(save,&paths[0]),svc::NATIVE_FAILED) && paths[0].value()!!=="unchanged","Save modal failure leaves caller path unpublished"); balanced();
    svc::PromptButton[3] buttons={svc::button("Proceed",svc::ButtonKind.OK)!!,svc::button("Cancel",svc::ButtonKind.CANCEL)!!,svc::button("Other")!!};
    svc::PromptOptions prompt={svc::PromptLevel.WARNING,svc::message("Message")!!,svc::message("Detail")!!};
    reset(); checks::check(context.prompt(prompt,buttons[..])!!.index==2,"Prompt maps negative custom IDs back to caller button index"); balanced();
    reset(); prompt_id=2; svc::PromptSelection cancel_button=context.prompt(prompt,buttons[..])!!;
    checks::check(cancel_button.state==svc::DialogState.ACCEPTED && cancel_button.index==1,"An offered Cancel button is a selected answer, distinct from dialog cancellation"); balanced();
    reset(); prompt_id=1; checks::check(context.prompt(prompt,buttons[..])!!.index==0,"Prompt OK semantic ID maps to caller index"); balanced();
    reset(Failure.CANCEL); checks::check(context.prompt(prompt,buttons[..])!!.state==svc::DialogState.CANCELLED,"Prompt cancellation remains distinct from valid Cancel button index"); balanced();
    for (uint mode=0;mode<5;mode++)
    {
        reset(Failure.CANCEL); active_owner=mode==4 ? null : &owner_marker;
        owner_valid=mode!=1;
        if (mode==2) owner_thread++;
        if (mode==3) owner_thread=0;
        expected_owner=mode==0 ? &owner_marker : null;
        checks::check(context.choose_paths(options,paths[..])!!.state==svc::DialogState.CANCELLED && stats.active_queries==1 && stats.window_checks==(mode==4 ? 0 : 1) && stats.thread_queries==(mode==1 || mode==4 ? 0 : 1),"Valid/invalid/foreign/failed/no-active owner cases remain cancellation-safe and query only current authority"); balanced();
    }
    reset(); active_owner=&owner_marker; expected_owner=active_owner;
    checks::check(context.save_path(save,&paths[0])!!==svc::DialogState.ACCEPTED && stats.active_queries==1,"Save passes its immediately borrowed valid modal owner"); balanced();
    reset(Failure.CANCEL); active_owner=&owner_marker; expected_owner=active_owner;
    checks::check(context.prompt(prompt,buttons[..])!!.state==svc::DialogState.CANCELLED && stats.active_queries==1,"TaskDialog cancellation propagates the borrowed same-thread owner and balances apartment scope"); balanced();
    reset(); checks::check(context.prompt(prompt,buttons[..])!!.state==svc::DialogState.ACCEPTED && !expected_owner && stats.active_queries==1,"A later call with no active window does not retain the previous native owner"); balanced();
    reset(); context.open_url("https://example.invalid")!!; context.open_file(svc::path("C:/selected/a.txt")!!)!!; checks::check(stats.shells==2,"URL/file requests reach fake ShellExecute only"); balanced();
    reset(Failure.SHELL); checks::check(checks::@fault_is(context.open_url("https://example.invalid"),svc::NATIVE_FAILED),"Shell values<=32 are explicit failure"); balanced();
    reset(); context.reveal(svc::path("C:/selected/a.txt")!!)!!; checks::check(stats.parses==2 && stats.selects==1 && !stats.shells,"Reveal parses parent/item and selects using separate owned PIDLs"); balanced();
    reset(Failure.PARSE); checks::check(checks::@fault_is(context.reveal(svc::path("C:/selected/a.txt")!!),svc::NATIVE_FAILED),"Late reveal parse failure frees earlier and failed-returned native allocations"); balanced();
    reset(Failure.SELECT_MISSING); context.reveal(svc::path("C:/selected/a.txt")!!)!!; checks::check(stats.shells==1,"Reveal FILE_NOT_FOUND alone falls back to opening the parent"); balanced();
    context.close()!!;
    io::printn("Desktop services V200 native headless passed: SDK GUID/slot/layout/constants, scoped apartment, fake COM dialogs/prompt/shell/reveal, validated per-call same-thread modal owner/fallback, cancel/error/capacity/UTF8/cleanup; no dialogs or shell launched");
}
