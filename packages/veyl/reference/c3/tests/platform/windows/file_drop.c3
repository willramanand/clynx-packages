// Private packet/status boundary only. No HWND, OLE registration or file reads.
module native_file_drop_checks;
import platform,platform::window @public,platform::windows::raw @public,platform::windowing,gpu @public,input,ownership,file_drop_checks @public,std::io;
alias checks=module file_drop_checks;alias raw=module platform::windows::raw;alias window=module platform::window;alias controls=module platform::windowing;
char marker;uint enables,queries;bool bad_abi,bad_status,revoke_error;int failure;
fn uint fact(uint field)=>bad_abi ? 999U : raw::file_drop_fact(field);
fn int query(raw::NativeWindow* value,raw::FileDropStatus* output)
{queries++;checks::check((void*)value==&marker,"Native status uses correct checked Window");if(failure)return failure;*output={1,revoke_error?0U:1U,7,3,revoke_error?4U:2U,bad_status?1U:0U};return 1;}
fn int enable(raw::NativeWindow* value,uint enabled,raw::FileDropStatus* output)
{enables++;checks::check(enabled<=1,"Only copied boolean crosses native opt-in boundary");return query(value,output);}
fn void run() @noinline
{
    checks::check(raw::verify_input_abi()&&raw::verify_file_drop_abi(),"C/C3 complete extended Input and file-drop version/size/offset facts agree");
    input::FilePaths* paths=mem::new(input::FilePaths);defer mem::free(paths);paths.append("C:/a.txt")!!;paths.append("D:/folder/é")!!;
    raw::Input* packet=mem::new(raw::Input);defer mem::free(packet);input::Batch* output=mem::new(input::Batch);defer mem::free(output);
    packet.width=150;packet.height=120;packet.count=3;packet.file_count=paths.count;packet.file_used=paths.used;packet.file_spans=paths.spans;packet.file_bytes=paths.bytes;
    packet.events[0]={.kind=22,.x=45,.y=60,.file_window=7,.file_session=1,.file_count=2};packet.events[1]={.kind=7,.key=(uint)input::Key.F5};packet.events[2]={.kind=24,.x=45,.y=60,.file_window=7,.file_session=1};
    raw::normalize(packet,output)!!;checks::check(output.count==3&&output.storage[0].kind==input::Kind.FILE_ENTER&&output.storage[2].file_session==1&&output.files.count==2,"Copied path sidecar normalizes with exact ordered event metadata");
    uint used=output.files.used;packet.file_bytes[0]=0;
    checks::check(checks::@fault_is(raw::normalize(packet,output),input::INVALID_EVENT)&&output.files.used==used&&output.files.bytes[0]=='C',"Malformed native UTF8/NUL sidecar rejects before caller output changes");packet.file_bytes[0]='C';
    packet.events[0].file_count=3;checks::check(checks::@fault_is(raw::normalize(packet,output),input::INVALID_EVENT)&&output.storage[0].file_count==2,"Late Enter range validation is atomic");packet.events[0].file_count=2;
    packet.count=128;for(uint i=0;i<128;i++)packet.events[i]={.kind=23,.file_window=7,.file_session=1};
    raw::normalize(packet,output)!!;checks::check(output.count==128&&output.files.count==2,"Full enlarged rich batch normalizes using heap/output buffers under default stack policy");
    raw::FileDropApi previous=raw::file_drop_api;defer raw::file_drop_api=previous;raw::file_drop_api={&enable,&query,&fact};
    gpu::RendererRegistry registry;gpu::State* state=mem::new(gpu::State);state.thread=platform::thread_id();state.window={&marker,state.thread};gpu::RendererOwner owner=registry.new({state})!!;
    controls::FileDropStatus result=gpu::enable_file_drops(owner,true)!!;checks::check(result.enabled&&result.window==7&&result.session==3&&result.error==controls::FileDropError.CAPACITY&&enables==1,"Public renderer returns checked copied status, never COM/HWND");
    revoke_error=true;result=gpu::file_drop_status(owner)!!;checks::check(!result.enabled&&result.error==controls::FileDropError.REVOKE_FAILED,"Detached local delivery plus failed OS revoke is copied truthfully without rollback claim");revoke_error=false;
    failure=-2;checks::check(checks::@fault_is(gpu::enable_file_drops(owner,true),controls::DROP_APARTMENT_MISMATCH),"Embedding MTA mismatch remains explicit and cannot change thread apartment");failure=-1;
    checks::check(checks::@fault_is(gpu::file_drop_status(owner),controls::DROP_FAILED),"Native status failure remains checked");failure=0;bad_status=true;
    checks::check(checks::@fault_is(gpu::file_drop_status(owner),controls::INVALID_STATE),"Malformed private status cannot escape typed facade");bad_status=false;bad_abi=true;uint calls=queries;
    checks::check(checks::@fault_is(gpu::file_drop_status(owner),window::WINDOW_FAILED)&&queries==calls,"Wrong private packet ABI rejects before native call");bad_abi=false;
    state.thread++;checks::check(checks::@fault_is(gpu::file_drop_status(owner),gpu::WRONG_THREAD),"Renderer owning-thread guard stays active under optimization");state.thread--;
    gpu::RendererOwner stale=owner;state.window={};owner.release()!!;checks::check(checks::@fault_is(gpu::file_drop_status(stale),ownership::STALE_HANDLE),"Released renderer lease cannot enable a native target");registry.close()!!;
    io::printn("File-drop native C3 boundary passed: full packet facts, ordered copied sidecar, atomic malformed rejection, full128event stack, copied status/ABI/apartment/thread/stale guards; no native drop/window");
}
