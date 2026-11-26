module platform::services::backend @private;
import platform::services @public, platform::windows::services @public;
alias svc=module platform::services;
alias win=module platform::windows::services;
struct PathsWork @private { svc::Path[svc::PATH_COUNT_LIMIT] paths; }
fn svc::PathSelection? choose_paths(svc::OpenOptions options,svc::Path[] output) @noinline
{
    ushort[svc::LABEL_LIMIT+1] prompt; win::wide(options.prompt.value()!,prompt[..])!;
    win::Apartment apartment; apartment.open()!; defer apartment.close();
    win::Object* dialog; win::Object* results; defer { win::release(&results); win::release(&dialog); }
    if (win::api.create(&win::open_class,null,23,&win::open_iid,&dialog)<0 || !dialog) return svc::NATIVE_FAILED~;
    uint flags=win::FILE_MUST_EXIST;
    if (options.multiple) flags|=win::MULTI_SELECT;
    if (options.kind==svc::OpenKind.FOLDERS) flags|=win::PICK_FOLDERS;
    if (((win::SetFlags)dialog.table[9])(dialog,flags)<0) return svc::NATIVE_FAILED~;
    if (options.prompt.length && ((win::SetText)dialog.table[18])(dialog,&prompt[0])<0) return svc::NATIVE_FAILED~;
    int shown=((win::Show)dialog.table[3])(dialog,win::modal_owner());
    if (shown==win::CANCELLED) return {svc::DialogState.CANCELLED,0};
    if (shown<0 || ((win::GetObject)dialog.table[27])(dialog,&results)<0 || !results) return svc::NATIVE_FAILED~;
    uint count; if (((win::GetCount)results.table[7])(results,&count)<0) return svc::NATIVE_FAILED~;
    if (!count) return {svc::DialogState.CANCELLED,0};
    if (count>svc::PATH_COUNT_LIMIT || count>output.len) return svc::CAPACITY~;
    PathsWork* staged=mem::new(PathsWork); defer mem::free(staged);
    for (uint i=0;i<count;i++)
    {
        win::Object* item; ushort* name; defer { if (name) win::api.free(name); win::release(&item); }
        if (((win::GetItem)results.table[8])(results,i,&item)<0 || !item || ((win::GetName)item.table[5])(item,win::FILE_SYSTEM_PATH,&name)<0) return svc::NATIVE_FAILED~;
        win::copy_path(name,&staged.paths[i])!;
    }
    foreach (i,value : staged.paths[:count]) output[i]=value;
    return {svc::DialogState.ACCEPTED,count};
}
fn svc::DialogState? save_path(svc::SaveOptions options,svc::Path* output) @noinline
{
    ushort[svc::PATH_LIMIT+1] directory,full; ushort[svc::LABEL_LIMIT+1] suggested;
    win::wide(options.directory.value()!,directory[..])!; win::wide(options.suggested_name.value()!,suggested[..])!;
    win::Apartment apartment; apartment.open()!; defer apartment.close();
    win::Object* dialog; win::Object* folder; win::Object* result; ushort* name;
    defer { if (name) win::api.free(name); win::release(&result); win::release(&folder); win::release(&dialog); }
    if (win::api.create(&win::save_class,null,23,&win::save_iid,&dialog)<0 || !dialog) return svc::NATIVE_FAILED~;
    if (options.directory.length)
    {
        uint length=win::api.full(&directory[0],(uint)full.len,&full[0],null);
        // Source treats canonicalizing/SetFolder failure as a best-effort hint.
        uint attributes=length && length<full.len ? win::api.attributes(&full[0]) : uint::max;
        if (length && length<full.len && attributes!=uint::max && (attributes&0x10)!=0)
        {
            if (win::api.item(&full[0],null,&win::item_iid,&folder)<0 || !folder) return svc::NATIVE_FAILED~;
            (void)((win::SetFolder)dialog.table[12])(dialog,folder);
        }
    }
    if (options.suggested_name.length) (void)((win::SetText)dialog.table[15])(dialog,&suggested[0]);
    ushort[10] all={'A','l','l',' ','f','i','l','e','s',0}; ushort[4] pattern={'*','.','*',0};
    win::Filter filter={&all[0],&pattern[0]};
    if (((win::SetTypes)dialog.table[4])(dialog,1,&filter)<0) return svc::NATIVE_FAILED~;
    int shown=((win::Show)dialog.table[3])(dialog,win::modal_owner());
    if (shown==win::CANCELLED) return svc::DialogState.CANCELLED;
    if (shown<0 || ((win::GetObject)dialog.table[20])(dialog,&result)<0 || !result || ((win::GetName)result.table[5])(result,win::FILE_SYSTEM_PATH,&name)<0) return svc::NATIVE_FAILED~;
    svc::Path staged; win::copy_path(name,&staged)!; *output=staged;
    return svc::DialogState.ACCEPTED;
}
fn svc::PromptSelection? prompt(svc::PromptOptions options,svc::PromptButton[] buttons) @noinline
{
    ushort[svc::MESSAGE_LIMIT+1] message,detail; ushort[svc::BUTTON_LIMIT][svc::LABEL_LIMIT+1] labels;
    win::NativeButton[svc::BUTTON_LIMIT] native;
    win::wide(options.message.value()!,message[..])!; win::wide(options.detail.value()!,detail[..])!;
    foreach (i,button : buttons) { win::wide(button.label.value()!,labels[i][..])!; native[i]={(uint)button.kind,&labels[i][0]}; }
    win::NativePrompt request={(uint)options.level,(uint)buttons.len,&message[0],options.detail.length ? &detail[0] : null,&native[0],null};
    win::Apartment apartment; apartment.open()!; defer apartment.close();
    request.owner=win::modal_owner();
    int result; int status=win::api.prompt(&request,&result);
    if (status==win::CANCELLED) return {svc::DialogState.CANCELLED,0};
    if (status<0) return svc::NATIVE_FAILED~;
    foreach (i,button : buttons)
    {
        int id=button.kind==svc::ButtonKind.OK ? 1 : button.kind==svc::ButtonKind.CANCEL ? 2 : -(int)i-1;
        if (id==result) return {svc::DialogState.ACCEPTED,(uint)i};
    }
    return svc::NATIVE_FAILED~;
}
