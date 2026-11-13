// Actual private Windows path against injected credential API functions only.
// The only real SDK calls used are pure UTF8/UTF16 conversions.
module credential_backend_probe;
import credential_checks,platform::credentials @public,platform::credentials::backend @public,platform::windows::credentials @public,std::io;
alias checks=module credential_checks;alias values=module platform::credentials;
alias backend=module platform::credentials::backend;alias win=module platform::windows::credentials;
extern fn uint credentials_c_fact(uint index);
win::Credential stored;ushort[win::USERNAME_UNITS+2] name;
char[values::PASSWORD_LIMIT+1] blob;
bool exists,fail_write,fail_delete,fail_read,return_null,fail_conversion;
uint reads,writes,deletes,frees,last_error;
fn int write(win::Credential* value,uint flags)
{
    writes++;checks::check(!flags && value.type==win::GENERIC && value.persist==win::LOCAL_MACHINE,"Write uses generic local-machine persistence and zero flags");
    checks::check(value.target[0]=='g',"Explicit application target crosses private UTF16 boundary");
    if(fail_write)return 0;
    stored=*value;uint i;while(value.username[i]){name[i]=value.username[i];i++;}name[i]=0;
    for(i=0;i<value.blob_size;i++)blob[i]=value.blob[i];
    stored.username=&name[0];stored.blob=&blob[0];stored.target=null;exists=true;return 1;
}
fn int read(ushort* target,uint type,uint flags,win::Credential** output)
{
    reads++;checks::check(type==win::GENERIC && !flags,"Read requests generic credentials with zero flags");
    if(fail_read){last_error=5;return 0;}
    if(!exists){last_error=win::NOT_FOUND;return 0;}
    *output=return_null ? null : &stored;return 1;
}
fn int delete(ushort* target,uint type,uint flags)
{deletes++;checks::check(type==win::GENERIC && !flags,"Delete requests generic credentials with zero flags");if(fail_delete || !exists)return 0;exists=false;return 1;}
fn void free(void* value){checks::check(value==&stored,"Only injected credential allocation is freed");frees++;}
fn uint error()=>last_error;
fn int to8(uint page,uint flags,ushort* value,int length,char* output,int capacity,void* unused,void* used)
{if(fail_conversion)return 0;return win::native_to8(page,flags,value,length,output,capacity,unused,used);}
fn void run()
{
    win::Credential probe;
    uint[19] expected={win::Credential::size,win::Credential::alignment,
        (uint)((uptr)&probe.flags-(uptr)&probe),(uint)((uptr)&probe.type-(uptr)&probe),
        (uint)((uptr)&probe.target-(uptr)&probe),(uint)((uptr)&probe.comment-(uptr)&probe),
        (uint)((uptr)&probe.written-(uptr)&probe),(uint)((uptr)&probe.blob_size-(uptr)&probe),
        (uint)((uptr)&probe.blob-(uptr)&probe),(uint)((uptr)&probe.persist-(uptr)&probe),
        (uint)((uptr)&probe.attribute_count-(uptr)&probe),(uint)((uptr)&probe.attributes-(uptr)&probe),
        (uint)((uptr)&probe.alias_name-(uptr)&probe),(uint)((uptr)&probe.username-(uptr)&probe),
        win::GENERIC,win::LOCAL_MACHINE,values::PASSWORD_LIMIT,win::USERNAME_UNITS,win::NOT_FOUND};
    foreach(i,value:expected)checks::check(credentials_c_fact((uint)i)==value,"Private credential layout and constants match independent actual Windows SDK");
    win::NativeApi real=win::api;defer win::api=real;
    win::api={&write,&read,&delete,&free,&error,&win::native_to16,&to8};
    checks::round_trip();checks::check(frees==1,"Successful Task read copies and frees once");
    values::Target target=values::target("gpui-c3.fixture:test")!!;
    char[win::USERNAME_UNITS+1] too_long;foreach(&byte:too_long)*byte='a';
    uint before=writes;
    checks::check(checks::@fault_is(backend::write(target,values::username((String)too_long[..])!!,values::password(blob[:0])!!),values::CAPACITY) && writes==before,"Windows username unit limit rejects before native write");
    exists=true;stored={.username=null,.blob=null,.blob_size=99};
    values::ReadResult result=backend::read(target)!!;
    checks::check(result.found && !result.username.length && !result.password.length && frees==2,"Null optional username/blob map to empty copied values and free once");
    return_null=true;checks::check(!backend::read(target)!!.found && frees==2,"Successful null credential maps to missing without a free");return_null=false;
    stored.username=&name[0];name[0]=0xd800;name[1]=0;
    checks::check(checks::@fault_is(backend::read(target),values::NATIVE_FAILED) && frees==3,"Invalid UTF16 faults and frees native allocation once");
    name[0]='a';name[1]=0;fail_conversion=true;
    checks::check(checks::@fault_is(backend::read(target),values::NATIVE_FAILED) && frees==4,"Conversion failure frees allocation once");fail_conversion=false;
    stored.blob=&blob[0];stored.blob_size=values::PASSWORD_LIMIT+1;
    checks::check(checks::@fault_is(backend::read(target),values::CAPACITY) && frees==5,"Oversize native password is rejected and freed once");
    fail_read=true;checks::check(checks::@fault_is(backend::read(target),values::NATIVE_FAILED) && frees==5,"Read errors stay distinct from missing");fail_read=false;
    fail_write=true;checks::check(checks::@fault_is(backend::write(target,values::username("")!!,values::password(blob[:0])!!),values::NATIVE_FAILED),"Write native failure is explicit");fail_write=false;
    fail_delete=true;checks::check(checks::@fault_is(backend::delete(target),values::NATIVE_FAILED),"Delete native failure is explicit");fail_delete=false;exists=false;
    checks::check(checks::@fault_is(backend::delete(target),values::NATIVE_FAILED),"Delete of missing key remains an error like pinned Windows source");
    exists=true;stored={.username=&name[0],.blob=&blob[0],.blob_size=values::PASSWORD_LIMIT};name[0]=0x00e9;name[1]=0;
    result=backend::read(target)!!;blob[0]=99;name[0]='z';
    checks::check(result.username.value()!!=="\xC3\xA9" && result.password.length==values::PASSWORD_LIMIT && result.password.bytes[0]!=99,"UTF16 name and maximum blob are independently copied before native release");
    io::printn("Windows credential SDK/fake API checks passed: independent ABI, copied Task handoff, optional bytes, errors and one-time frees; no real store calls");
}
