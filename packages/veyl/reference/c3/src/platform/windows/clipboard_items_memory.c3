module platform::clipboard::items;
import platform::windows::clipboard @public,platform::windows::clipboard::items @public,input,text::unicode;
alias item_memory=module platform::windows::clipboard;
alias item_native=module platform::windows::clipboard::items;
fn uint word(char[] bytes,uint offset) @private=>((uint)bytes[offset])|((uint)bytes[offset+1]<<8);
fn uint little32(char[] bytes,uint offset) @private=>word(bytes,offset)|(word(bytes,offset+2)<<16);
fn char[]? copy_memory(void* handle,uint limit) @private
{
    usz length=item_memory::api.size(handle);if(length>limit)return CAPACITY~;
    char* source=item_memory::api.lock(handle);if(!source)return PLATFORM_FAILED~;defer(void)item_memory::api.unlock(handle);
    char[] copied=mem::new_array(char,(sz)length);foreach(i,&byte:copied)*byte=source[i];return copied;
}
fn char[]? read_format(uint format,uint limit) @private
{void* handle=item_memory::api.get(format);if(!handle)return PLATFORM_FAILED~;return copy_memory(handle,limit);}
// Rich source text is UTF16-lossy, unlike the unchanged strict plain service.
fn char[]? lossy_utf16(char[] bytes) @private
{
    uint units=(uint)bytes.len/2;uint length=0;while(length<units&&word(bytes,length*2))length++;
    uint needed=0;
    for(uint i=0;i<length;i++){
        uint scalar=word(bytes,i*2);
        if(scalar>=0xd800&&scalar<=0xdbff&&i+1<length){uint low=word(bytes,(i+1)*2);if(low>=0xdc00&&low<=0xdfff){scalar=0x10000+((scalar-0xd800)<<10)+(low-0xdc00);i++;}else{scalar=0xfffd;}}
        else if(scalar>=0xd800&&scalar<=0xdfff){scalar=0xfffd;}
        needed+=scalar<0x80?1:scalar<0x800?2:scalar<0x10000?3:4;if(needed>TEXT_LIMIT)return CAPACITY~;
    }
    char[] copied=mem::new_array(char,needed);uint offset=0;
    for(uint i=0;i<length;i++){
        uint scalar=word(bytes,i*2);
        if(scalar>=0xd800&&scalar<=0xdbff&&i+1<length){uint low=word(bytes,(i+1)*2);if(low>=0xdc00&&low<=0xdfff){scalar=0x10000+((scalar-0xd800)<<10)+(low-0xdc00);i++;}else{scalar=0xfffd;}}
        else if(scalar>=0xd800&&scalar<=0xdfff){scalar=0xfffd;}
        String encoded=input::encode((input::Scalar)scalar,copied[offset:copied.len-offset])!!;offset+=(uint)encoded.len;
    }
    return copied;
}
fn char[]? read_text(uint format) @private
{char[] bytes=read_format(format,IMAGE_LIMIT)!;defer mem::free(bytes);return lossy_utf16(bytes);}
fn char[]? utf16_bytes(String text,bool replace_nul=false) @private
{
    char[] normalized;
    defer if(normalized.len)mem::free(normalized);
    if(replace_nul){normalized=mem::new_array(char,text.len);foreach(i,byte:text)normalized[i]=byte?byte:' ';text=(String)normalized;}
    int units=text.len?item_memory::api.to_utf16(item_memory::UTF8,item_memory::UTF8_STRICT,text.ptr,(int)text.len,null,0):0;
    if(text.len&&units<=0)return INVALID_TEXT~;
    char[] copied=mem::new_array(char,((sz)units+1)*2);defer catch mem::free(copied);
    if(units&&item_memory::api.to_utf16(item_memory::UTF8,item_memory::UTF8_STRICT,text.ptr,(int)text.len,(ushort*)copied.ptr,units)!=units)return PLATFORM_FAILED~;
    copied[units*2]=copied[units*2+1]=0;return copied;
}
struct FormatIds @private {uint hash,metadata,svg,gif,png,jpeg;}
fn uint? register_name(String name) @private
{char[] bytes=utf16_bytes(name)!;defer mem::free(bytes);uint result=item_native::api.register_format((ushort*)bytes.ptr);if(!result)return PLATFORM_FAILED~;return result;}
fn FormatIds? format_ids() @private
{return{register_name("GPUI internal text hash")!,register_name("GPUI internal metadata")!,register_name("image/svg+xml")!,register_name("GIF")!,register_name("PNG")!,register_name("JFIF")!};}
fn bool? read_metadata(FormatIds formats,String text,char[]* output) @private
{
    void* handle=item_memory::api.get(formats.hash);if(!handle)return false;
    usz size=item_memory::api.size(handle);if(size<8)return false;
    char* bytes=item_memory::api.lock(handle);if(!bytes)return false;ulong hash=0;for(uint i=0;i<8;i++)hash|=(ulong)bytes[i]<<(i*8);(void)item_memory::api.unlock(handle);
    if(hash!=text_hash(text)||!item_memory::api.available(formats.metadata))return false;
    *output=read_text(formats.metadata)!;return true;
}
// Pinned conversion arithmetic is retained (including BI_BITFIELDS +12), with
// explicit size/overflow/offset admission before allocating an encoded BMP.
fn char[]? dib_to_bmp(char[] dib) @private
{
    if(dib.len<40)return INVALID_ITEM~;uint header=little32(dib,0);uint bits=word(dib,14);uint compression=little32(dib,16);uint table=0;
    if(header<40||header>dib.len)return INVALID_ITEM~;
    if(bits<=8){uint count=little32(dib,32);if(!count)count=1U<<bits;if(count>(uint::max-14-header)/4)return INVALID_ITEM~;table=count*4;}
    else if(compression==3){table=12;}
    if(dib.len>IMAGE_LIMIT-14||header>uint::max-14-table||(ulong)14+header+table>(ulong)14+(ulong)dib.len)return INVALID_ITEM~;
    char[] bmp=mem::new_array(char,dib.len+14);bmp[0]='B';bmp[1]='M';uint length=(uint)bmp.len;uint offset=14+header+table;
    for(uint i=0;i<4;i++){bmp[2+i]=(char)((length>>(i*8))&255);bmp[10+i]=(char)((offset>>(i*8))&255);}
    foreach(i,byte:dib)bmp[i+14]=byte;return bmp;
}
fn void? read_files(void* handle,input::FilePaths* output) @private
{
    uint count=item_native::api.query_file(handle,uint::max,null,0);if(count>input::FILE_PATH_COUNT)return CAPACITY~;
    for(uint i=0;i<count;i++){
        uint length=item_native::api.query_file(handle,i,null,0);if(!length||length>input::FILE_PATH_LIMIT)return CAPACITY~;
        ushort[] wide=mem::new_array(ushort,(sz)length+1);defer mem::free(wide);
        if(item_native::api.query_file(handle,i,wide.ptr,length+1)!=length||wide[length])return INVALID_ITEM~;
        int bytes=item_memory::api.to_utf8(item_memory::UTF8,item_memory::UTF16_STRICT,wide.ptr,(int)length,null,0,null,null);
        if(bytes<=0)return INVALID_TEXT~;if(bytes>input::FILE_PATH_LIMIT||(uint)bytes>input::FILE_BYTES-output.used)return CAPACITY~;char[] encoded=mem::new_array(char,bytes);defer mem::free(encoded);
        if(item_memory::api.to_utf8(item_memory::UTF8,item_memory::UTF16_STRICT,wide.ptr,(int)length,encoded.ptr,bytes,null,null)!=bytes)return PLATFORM_FAILED~;
        output.append((String)encoded)!;
    }
}
