// Private Win32 Credential Manager ABI. Pinned GPUI gpui_windows/platform.rs
// 1037-1130 and 1895-1915, Zed Industries, Apache-2.0. No store access at init.
module platform::windows::credentials @private;
import platform::credentials @public;
alias values=module platform::credentials;
struct FileTime { uint low,high; }
struct Credential
{
    uint flags,type; ushort* target; ushort* comment; FileTime written;
    uint blob_size; char* blob; uint persist,attribute_count; void* attributes;
    ushort* alias_name; ushort* username;
}
alias WriteFn=fn int(Credential*,uint);
alias ReadFn=fn int(ushort*,uint,uint,Credential**);
alias DeleteFn=fn int(ushort*,uint,uint);
alias FreeFn=fn void(void*);
alias ErrorFn=fn uint();
alias To16Fn=fn int(uint,uint,char*,int,ushort*,int);
alias To8Fn=fn int(uint,uint,ushort*,int,char*,int,void*,void*);
extern fn int native_write(Credential* value,uint flags) @cname("CredWriteW");
extern fn int native_read(ushort* target,uint type,uint flags,Credential** output) @cname("CredReadW");
extern fn int native_delete(ushort* target,uint type,uint flags) @cname("CredDeleteW");
extern fn void native_free(void* value) @cname("CredFree");
extern fn uint native_error() @cname("GetLastError");
extern fn int native_to16(uint page,uint flags,char* value,int length,ushort* output,int capacity) @cname("MultiByteToWideChar");
extern fn int native_to8(uint page,uint flags,ushort* value,int length,char* output,int capacity,void* unused,void* used) @cname("WideCharToMultiByte");
struct NativeApi { WriteFn write; ReadFn read; DeleteFn delete; FreeFn free; ErrorFn error; To16Fn to16; To8Fn to8; }
NativeApi api={&native_write,&native_read,&native_delete,&native_free,&native_error,&native_to16,&native_to8};
const GENERIC=1;
const LOCAL_MACHINE=2;
const NOT_FOUND=1168;
const USERNAME_UNITS=513;
fn void? wide(String source,ushort[] output)
{
    int count=source.len ? api.to16(65001,8,source.ptr,(int)source.len,null,0) : 0;
    if(count<0 || (source.len && !count))return values::NATIVE_FAILED~;
    if((sz)count>=output.len)return values::CAPACITY~;
    if(count && api.to16(65001,8,source.ptr,(int)source.len,output.ptr,count)!=count)return values::NATIVE_FAILED~;
    output[count]=0;
}

module platform::credentials::backend @private;
import platform::credentials @public, platform::windows::credentials @public;
alias values=module platform::credentials;
alias win=module platform::windows::credentials;
fn void? write(values::Target target,values::Username username,values::Password password)
{
    ushort[values::TARGET_LIMIT+1] target16; ushort[win::USERNAME_UNITS+1] username16;
    win::wide(target.value()!,target16[..])!; win::wide(username.value()!,username16[..])!;
    char[] bytes=password.value()!;
    win::Credential credential={.type=win::GENERIC,.target=&target16[0],.blob_size=(uint)bytes.len,.blob=bytes.ptr,.persist=win::LOCAL_MACHINE,.username=&username16[0]};
    if(!win::api.write(&credential,0))return values::NATIVE_FAILED~;
}
fn values::ReadResult? read(values::Target target)
{
    ushort[values::TARGET_LIMIT+1] target16; win::wide(target.value()!,target16[..])!;
    win::Credential* credential;
    int success=win::api.read(&target16[0],win::GENERIC,0,&credential);
    uint error=success ? 0 : win::api.error();
    defer if(credential)win::api.free(credential);
    if(!success) { if(error==win::NOT_FOUND)return {}; return values::NATIVE_FAILED~; }
    if(!credential)return {};
    values::ReadResult result={.found=true};
    if(credential.username)
    {
        uint units; while(units<=win::USERNAME_UNITS && credential.username[units])units++;
        if(units>win::USERNAME_UNITS)return values::CAPACITY~;
        int count=units ? win::api.to8(65001,0x80,credential.username,(int)units,null,0,null,null) : 0;
        if(count<0 || (units && !count))return values::NATIVE_FAILED~;
        if(count>values::USERNAME_LIMIT)return values::CAPACITY~;
        if(count && win::api.to8(65001,0x80,credential.username,(int)units,&result.username.bytes[0],count,null,null)!=count)return values::NATIVE_FAILED~;
        result.username.length=(uint)count; (void)result.username.value()!;
    }
    if(credential.blob)
    {
        if(credential.blob_size>values::PASSWORD_LIMIT)return values::CAPACITY~;
        result.password.length=credential.blob_size;
        for(uint i=0;i<credential.blob_size;i++)result.password.bytes[i]=credential.blob[i];
    }
    return result;
}
fn void? delete(values::Target target)
{
    ushort[values::TARGET_LIMIT+1] target16; win::wide(target.value()!,target16[..])!;
    if(!win::api.delete(&target16[0],win::GENERIC,0))return values::NATIVE_FAILED~;
}
