module platform::services::backend @private;
import platform::services @public, platform::windows::services @public;
alias svc=module platform::services;
alias win=module platform::windows::services;
fn void? open_target(String value)
{
    ushort[svc::PATH_LIMIT+1] target; win::wide(value,target[..])!;
    ushort[5] verb={'o','p','e','n',0};
    if ((iptr)win::api.shell(null,&verb[0],&target[0],null,null,10)<=32) return svc::NATIVE_FAILED~;
}
fn void? reveal(String value) @noinline
{
    // Source selects the file in its parent directory and falls back to opening
    // that parent only for ERROR_FILE_NOT_FOUND. Native PIDLs are always freed.
    uint cut=0;
    foreach (i,byte : value) if (byte=='/' || byte=='\\') cut=(uint)i;
    if (!cut) return svc::INVALID_OPTIONS~;
    String parent=value[:cut]; if (cut==2 && value[1]==':') parent=value[:cut+1];
    ushort[svc::PATH_LIMIT+1] directory,target; win::wide(parent,directory[..])!; win::wide(value,target[..])!;
    win::Apartment apartment; apartment.open()!; defer apartment.close();
    void* directory_item; void* target_item;
    defer { if (target_item) win::api.free(target_item); if (directory_item) win::api.free(directory_item); }
    if (win::api.parse(&directory[0],null,&directory_item,0,null)<0 || !directory_item || win::api.parse(&target[0],null,&target_item,0,null)<0 || !target_item) return svc::NATIVE_FAILED~;
    int status=win::api.select(directory_item,1,&target_item,0);
    if (status==-2147024894) { open_target(parent)!; return; }
    if (status<0) return svc::NATIVE_FAILED~;
}
