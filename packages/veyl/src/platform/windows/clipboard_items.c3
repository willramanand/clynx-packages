// Windows encoded clipboard entries: gpui_windows/clipboard.rs f0d896f2,
// Zed Industries Apache-2.0. Read/write are synchronous main-thread operations;
// plain clipboard::Service remains independent and unchanged.
module platform::clipboard::items;
import platform::windows::clipboard @public,platform::windows::clipboard::items @public,platform,image,input;
alias clip=module platform::windows::clipboard;
alias clip_items=module platform::windows::clipboard::items;
bool native_busy @private;
alias OwnedBytes @private=char[];
fn bool? read_native(Registry* registry,Item* output) @private
{
    if(native_busy)return BUSY~;native_busy=true;defer native_busy=false;
    FormatIds ids=format_ids()!;if(!clip::api.open(null))return UNAVAILABLE~;bool opened=true;defer if(opened)(void)clip::api.close();
    int formats=clip_items::api.count_formats();if(formats<0)return PLATFORM_FAILED~;if(formats>FORMAT_LIMIT)return CAPACITY~;
    EntryDescription[3] entries;uint count=0;OwnedBytes[5] owned;uint allocations=0;defer foreach(bytes:owned[:allocations])mem::free(bytes);
    input::FilePaths* paths;defer if(paths)mem::free(paths);bool have_text,have_image,have_files;uint format=0;
    for(int i=0;i<formats;i++){
        format=clip_items::api.enumerate(format);if(!format)break;
        if(format==clip::UNICODE_TEXT&&!have_text){
            char[] text=read_text(format)!;owned[allocations++]=text;char[] metadata;bool present=read_metadata(ids,(String)text,&metadata)!;if(present)owned[allocations++]=metadata;
            entries[count++]={.kind=EntryKind.TEXT,.text=(String)text,.metadata={(String)metadata,present}};have_text=true;
        }
        else if(!have_image&&(format==ids.png||format==ids.gif||format==ids.jpeg||format==ids.svg||format==8)){
            char[] bytes=read_format(format,IMAGE_LIMIT)!;
            if(format==8){if(bytes.len<40){mem::free(bytes);continue;}char[] original=bytes;defer mem::free(original);bytes=dib_to_bmp(original)!;}
            owned[allocations++]=bytes;ImageFormat image_format=format==ids.png?ImageFormat.PNG:format==ids.gif?ImageFormat.GIF:format==ids.jpeg?ImageFormat.JPEG:format==ids.svg?ImageFormat.SVG:ImageFormat.BMP;
            entries[count++]={.kind=EntryKind.IMAGE,.image={image_format,bytes}};have_image=true;
        }
        else if(format==15&&!have_files){
            void* handle=clip::api.get(format);if(!handle)return PLATFORM_FAILED~;paths=mem::new(input::FilePaths);read_files(handle,paths)!;
            entries[count++]={.kind=EntryKind.FILES,.files=paths};have_files=true;
        }
    }
    if(!count)return false;Item result=item(registry,entries[:count])!;
    // Own the candidate through native cleanup. A synchronous cleanup callback
    // sees the caller output unchanged and cannot retire its candidate registry.
    (void)clip::api.close();opened=false;*output=result;return true;
}
struct Transfer @private {uint format;void* memory;uint entry;}
fn void? stage(Transfer[] transfers,uint* count,uint format,char[] bytes,uint entry) @private
{
    if(*count>=transfers.len||!format||!bytes.len)return INVALID_ITEM~;
    void* memory=clip::api.allocate(clip::MOVEABLE,(usz)bytes.len);if(!memory)return PLATFORM_FAILED~;
    bool published=false;defer if(!published)(void)clip::api.free(memory);
    char* destination=clip::api.lock(memory);if(!destination)return PLATFORM_FAILED~;
    foreach(i,byte:bytes)destination[i]=byte;(void)clip::api.unlock(memory);
    transfers[(*count)++]={format,memory,entry};published=true;
}
fn char[]? jpeg_png(Item source,uint index) @private
{
    image::Registry images;images.init()!;defer images.close()!!;image::Owner decoded=source.decode_image(index,&images)!;defer decoded.release()!!;
    image::Size size=decoded.size()!;char[] rgba=mem::new_array(char,(sz)size.width*size.height*4);defer mem::free(rgba);(void)decoded.copy_rgba(rgba)!;
    return encode_png_owned(size.width,size.height,rgba);
}
fn WriteResult? write_native(Item source) @private
{
    if(native_busy)return BUSY~;native_busy=true;defer native_busy=false;
    Resource* value=resource(source)!;FormatIds ids=format_ids()!;Transfer[ENTRY_LIMIT*3] transfers;uint count=0;
    defer foreach(transfer:transfers[:count])if(transfer.memory)(void)clip::api.free(transfer.memory);
    WriteResult result;
    foreach(index,entry:value.entries[:value.count]){
        switch(entry.kind){
            case EntryKind.TEXT:
                char[] original=payload(source)![entry.offset:entry.length];char[] text=mem::new_array(char,original.len);defer mem::free(text);foreach(i,byte:original)text[i]=byte?byte:' ';
                char[] wide=utf16_bytes((String)text)!;defer mem::free(wide);stage(transfers[..],&count,clip::UNICODE_TEXT,wide,(uint)index)!;
                if(entry.has_metadata){
                    ulong hash=text_hash((String)text);char[8] bytes;for(uint i=0;i<8;i++)bytes[i]=(char)((hash>>(i*8))&255);stage(transfers[..],&count,ids.hash,bytes[..],(uint)index)!;
                    char[] metadata=utf16_bytes((String)payload(source)![entry.metadata_offset:entry.metadata_length])!;defer mem::free(metadata);stage(transfers[..],&count,ids.metadata,metadata,(uint)index)!;
                }
            case EntryKind.IMAGE:
                uint format=entry.format==ImageFormat.PNG?ids.png:entry.format==ImageFormat.GIF?ids.gif:entry.format==ImageFormat.JPEG?ids.jpeg:entry.format==ImageFormat.SVG?ids.svg:0;
                if(format)stage(transfers[..],&count,format,payload(source)![entry.offset:entry.length],(uint)index)!;
                if(entry.format==ImageFormat.JPEG){
                    if(try bytes=jpeg_png(source,(uint)index)){defer mem::free(bytes);stage(transfers[..],&count,ids.png,bytes,(uint)index)!;}
                    else {result.compatibility_omitted++;}
                }
                else if(entry.format!=ImageFormat.PNG&&entry.format!=ImageFormat.SVG){result.compatibility_omitted++;}
                if(!format)result.entries_skipped++;
            case EntryKind.FILES:result.entries_skipped++;
        }
    }
    void* owner=clip::api.active_window();if(!owner){result.error=WriteError.NO_WINDOW;return result;}
    if(!clip::api.open(owner)){result.error=WriteError.OPEN;return result;}result.opened=true;
    if(!clip::api.empty()){result.error=WriteError.EMPTY;}
    else {
        result.emptied=true;
        foreach(&transfer:transfers[:count]){
            if(!clip::api.set(transfer.format,transfer.memory)){result.error=WriteError.SET;result.failed_entry=transfer.entry;result.has_failed_entry=true;break;}
            transfer.memory=null;result.formats_published++;
        }
    }
    result.closed=(bool)clip::api.close();if(!result.closed&&result.error==WriteError.NONE)result.error=WriteError.CLOSE;return result;
}
fn ItemService system()=>{&read_native,&write_native,platform::thread_id()};
