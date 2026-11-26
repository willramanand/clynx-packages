// Synthetic clipboard tables only. Real SDK calls below are limited to UTF
// conversion and scoped WIC pixel encoding/decoding of app-owned fixture data.
module native_clipboard_item_checks;
import platform::clipboard::items @public,platform::windows::clipboard @public,platform::windows::clipboard::items @public,platform::windows::clipboard::images @public;
import clipboard_item_checks,ownership,input,image,image_fixtures,platform,std::io;
alias items=module platform::clipboard::items;alias raw=module platform::windows::clipboard;alias native=module platform::windows::clipboard::items;alias codec=module platform::windows::clipboard::images;alias checks=module clipboard_item_checks;
struct Block {char[] bytes;bool locked,transferred;}
struct Slot {uint format;Block* block;}
struct Stats {uint opens,closes,empties,sets,allocations,frees,os_frees,locks,unlocks,registrations;}
struct Fake {Slot[32] slots;uint count;Stats stats;bool opened,no_window,fail_open,fail_empty,fail_close,reenter,release_caller,check_read_close;uint fail_allocate,fail_lock,fail_set,file_mode;int count_override;input::FilePaths paths;items::ItemService service;items::Registry* registry;items::Item* caller;items::Item* read_output;}
Fake* current;
fn void destroy(Block* block){if(!block)return;checks::check(!block.locked,"No clipboard memory destroyed while locked");mem::free(block.bytes);mem::free(block);}
fn void clear(){foreach(slot:current.slots[:current.count]){destroy(slot.block);current.stats.os_frees++;}current.slots={};current.count=0;}
fn Block* lookup(uint format){foreach(slot:current.slots[:current.count])if(slot.format==format)return slot.block;return null;}
fn void reset(){clear();current.stats={};current.opened=current.no_window=current.fail_open=current.fail_empty=current.fail_close=current.reenter=current.release_caller=false;current.fail_allocate=current.fail_lock=current.fail_set=current.file_mode=0;current.count_override=-1;}
fn void* active()=>current.no_window?null:current;
fn int open(void* owner){current.stats.opens++;if(current.fail_open||current.opened)return 0;current.opened=true;
    if(current.release_caller){current.release_caller=false;current.caller.release()!!;checks::check(checks::@fault_is(current.registry.close(),ownership::OWNERS_REMAIN),"Explicit write pin survives callback releasing caller item lease");}
    return 1;}
fn int close(){current.stats.closes++;if(current.check_read_close){current.check_read_close=false;checks::check(!current.read_output.registry,"Read output must remain unpublished during external CloseClipboard cleanup");}if(current.fail_close)return 0;current.opened=false;return 1;}
fn int available(uint format)=>(int)(bool)lookup(format);
fn void* get(uint format)=>lookup(format);
fn int empty(){current.stats.empties++;if(current.fail_empty)return 0;clear();return 1;}
fn void* set(uint format,void* memory)
{
    current.stats.sets++;if(current.reenter){current.reenter=false;checks::check(checks::@fault_is(current.service.write(*current.caller),items::BUSY),"Nested write cannot disturb live native clipboard transaction");}
    if(current.fail_set==current.stats.sets)return null;Block* block=memory;checks::check(!block.locked&&!block.transferred,"Only staged unlocked allocation transfers");block.transferred=true;
    foreach(&slot:current.slots[:current.count])if(slot.format==format){destroy(slot.block);current.stats.os_frees++;slot.block=block;return block;}
    current.slots[current.count++]={format,block};return block;
}
fn void* allocate(uint flags,usz size){current.stats.allocations++;if(current.fail_allocate==current.stats.allocations)return null;checks::check(flags==raw::MOVEABLE&&size>0,"Only bounded movable global-memory allocation");Block* block=mem::new(Block);block.bytes=mem::new_array(char,(sz)size);return block;}
fn void* lock(void* memory){current.stats.locks++;if(current.fail_lock==current.stats.locks)return null;Block* block=memory;checks::check(!block.locked,"Balanced individual global-memory lock");block.locked=true;return block.bytes.ptr;}
fn int unlock(void* memory){Block* block=memory;checks::check(block.locked,"Unlock balances successful lock");block.locked=false;current.stats.unlocks++;return 0;}
fn void* free(void* memory){Block* block=memory;checks::check(!block.transferred&&!block.locked,"Caller never frees transferred/locked memory");current.stats.frees++;destroy(block);return null;}
fn usz size(void* memory){Block* block=memory;return(usz)block.bytes.len;}
fn uint register_format(ushort* name)
{
    String[6] names={"GPUI internal text hash","GPUI internal metadata","image/svg+xml","GIF","PNG","JFIF"};current.stats.registrations++;
    foreach(i,value:names){bool matches=true;foreach(j,byte:value)if(name[j]!=(ushort)byte)matches=false;if(matches&&!name[value.len])return 0xc001+(uint)i;}
    checks::check(false,"Only source exact registered format names");return 0;
}
fn int count_formats()=>current.count_override>=0?current.count_override:(int)current.count;
fn uint enumerate(uint previous){if(!previous)return current.count?current.slots[0].format:0;foreach(i,slot:current.slots[:current.count])if(slot.format==previous)return i+1<current.count?current.slots[i+1].format:0;return 0;}
fn uint query_file(void* handle,uint index,ushort* output,uint capacity)
{
    if(current.file_mode){
        if(index==uint::max)return current.file_mode==1?33:current.file_mode==4?1:32;
        uint units=current.file_mode==2?4096:current.file_mode==4?1:2048;if(!output)return units;
        if(capacity<=units)return 0;for(uint i=0;i<units;i++)output[i]=current.file_mode==4?0xd800:'a';output[units]=0;return units;
    }
    if(index==uint::max)return current.paths.count;if(index>=current.paths.count)return 0;input::FilePathSpan span=current.paths.spans[index];
    String value=(String)current.paths.bytes[span.offset:span.length];int units=raw::to_utf16(raw::UTF8,raw::UTF8_STRICT,value.ptr,(int)value.len,null,0);
    if(!output)return(uint)units;if(capacity<=(uint)units)return 0;(void)raw::to_utf16(raw::UTF8,raw::UTF8_STRICT,value.ptr,(int)value.len,output,units);output[units]=0;return(uint)units;
}
fn void install(uint format,char[] bytes)
{Block* block=mem::new(Block);block.bytes=mem::new_array(char,bytes.len);foreach(i,byte:bytes)block.bytes[i]=byte;block.transferred=true;current.slots[current.count++]={format,block};}
fn void install_wide(String text)
{int units=raw::to_utf16(raw::UTF8,raw::UTF8_STRICT,text.ptr,(int)text.len,null,0);char[] bytes=mem::new_array(char,((sz)units+1)*2);defer mem::free(bytes);(void)raw::to_utf16(raw::UTF8,raw::UTF8_STRICT,text.ptr,(int)text.len,(ushort*)bytes.ptr,units);install(13,bytes);}
fn void run() @noinline
{
    Fake* f=mem::new(Fake);current=f;defer{reset();current=null;mem::free(f);}raw::NativeApi original=raw::api;defer raw::api=original;native::Api old=native::api;defer native::api=old;
    raw::api={&active,&open,&close,&empty,&available,&get,&set,&allocate,&lock,&free,&unlock,&size,&raw::to_utf16,&raw::to_utf8};native::api={&register_format,&count_formats,&enumerate,&query_file};
    f.count_override=-1;items::Registry registry;registry.init()!!;f.registry=&registry;items::ItemService service=items::system();f.service=service;items::Item source=items::text(&registry,"A\0é",{"one\0two",true})!!;f.caller=&source;
    items::WriteResult result=service.write(source)!!;checks::check(result.error==items::WriteError.NONE&&result.emptied&&result.closed&&result.formats_published==3&&f.stats.opens==1&&f.stats.locks==f.stats.unlocks,"All resources stage before native mutation; successful writes transfer3formats and balance scopes");
    items::Item read;f.read_output=&read;f.check_read_close=true;checks::check(service.read(&registry,&read)!!,"Rich text read publishes owned item");char[128] output;uint bytes=read.copy_text(0,output[..])!!;checks::check((String)output[:bytes]=="A é","Only native text serialization replaces embedded NUL with spaces");items::CopyResult metadata=read.metadata(output[..])!!;checks::check(metadata.found&&(String)output[:metadata.bytes]=="one","Metadata remains source terminated UTF16 and text hash associates sanitized string");read.release()!!;
    items::EntryDescription[3] entries={{.kind=items::EntryKind.TEXT,.text="same",.metadata={"prior",true}},{.kind=items::EntryKind.TEXT,.text="same"},{.kind=items::EntryKind.IMAGE,.image={items::ImageFormat.SVG,"<svg/>"}}};source.release()!!;source=items::item(&registry,entries[..])!!;reset();result=service.write(source)!!;
    checks::check(result.formats_published==5&&!result.compatibility_omitted&&f.count==4,"Ordered repeated format writes preserve native last-text semantics and SVG skips PNG conversion");checks::check(service.read(&registry,&read)!!&&read.count()!!==2&&read.entry(0)!!.kind==items::EntryKind.TEXT&&read.entry(1)!!.kind==items::EntryKind.IMAGE,"Read returns at most1per kind in actual native enumeration order");metadata=read.copy_metadata(0,output[..])!!;checks::check(metadata.found&&(String)output[:metadata.bytes]=="prior","Later same text with absent metadata retains earlier matching metadata as pinned source");read.release()!!;
    entries[1].text="different";source.release()!!;source=items::item(&registry,entries[:2])!!;reset();(void)service.write(source)!!;checks::check(service.read(&registry,&read)!!&&!read.entry(0)!!.has_metadata,"Later changed text rejects stale earlier metadata hash");read.release()!!;source.release()!!;
    reset();char[8] malformed={0x00,0xd8,'A',0,0,0,0,0};install(13,malformed[..]);checks::check(service.read(&registry,&read)!!,"Lossy UTF16 source text is readable");bytes=read.copy_text(0,output[..])!!;checks::check((String)output[:bytes]=="�A","Rich text uses source UTF16 lossiness while plain service stays strict");read.release()!!;
    reset();install(0xc005,"opaque PNG");install(0xc004,"opaque GIF");install(15,"fake HDROP");f.paths={};f.paths.append("C:/é.txt")!!;install_wide("last text");checks::check(service.read(&registry,&read)!!&&read.count()!!==3&&read.entry(0)!!.image_format==items::ImageFormat.PNG&&read.entry(1)!!.kind==items::EntryKind.FILES&&read.entry(2)!!.kind==items::EntryKind.TEXT,"Actual format ordering selects first image and independently coexists with copied file paths/text");input::FilePaths* paths=mem::new(input::FilePaths);defer mem::free(paths);read.copy_files(1,paths)!!;checks::check(paths.count==1&&paths.valid()&&(String)paths.bytes[:paths.used]=="C:/é.txt","External paths copied while native global remains borrowed");read.release()!!;
    reset();char[44] dib;dib[0]=40;dib[4]=dib[8]=dib[12]=1;dib[14]=24;install(8,dib[..]);checks::check(service.read(&registry,&read)!!&&read.entry(0)!!.image_format==items::ImageFormat.BMP,"CF_DIB becomes source encoded BMP");bytes=read.copy_image_bytes(0,output[..])!!;checks::check(bytes==58&&output[0]=='B'&&output[1]=='M'&&output[10]==54,"Source BMP header arithmetic retains14byte prefix and pixel offset");read.release()!!;
    reset();dib[0]=255;install(8,dib[..]);checks::check(checks::@fault_is(service.read(&registry,&read),items::INVALID_ITEM)&&!read.registry&&!f.opened,"Malformed DIB admission publishes no owner and closes borrowed scope");
    reset();f.count_override=257;checks::check(checks::@fault_is(service.read(&registry,&read),items::CAPACITY)&&!read.registry&&!f.opened,"Native format count bounded before caller publication");reset();install(0xbeef,"unknown");checks::check(!service.read(&registry,&read)!!&&!read.registry,"Unsupported native content returns no item without fake successful content");
    reset();install(15,"fake HDROP");f.file_mode=3;checks::check(service.read(&registry,&read)!!,"Native exact32path64KiB boundary admitted");read.copy_files(0,paths)!!;checks::check(paths.count==32&&paths.used==65536&&paths.valid(),"Native full path set copied without large stack packet or truncation");uint calls=f.stats.registrations;checks::check(checks::@fault_is(service.read(&registry,&read),items::OUTPUT_OCCUPIED)&&f.stats.registrations==calls,"Occupied output lease rejects before touching native table");read.release()!!;
    for(uint mode=1;mode<=4;mode++){if(mode==3)continue;reset();install(15,"fake HDROP");f.file_mode=mode;checks::check(checks::@fault_is(service.read(&registry,&read),mode==4?items::INVALID_TEXT:items::CAPACITY)&&!read.registry&&!f.opened,"Oversized count/aggregate or malformed file UTF16 rejects entire item without partial publication");}
    reset();source=items::text(&registry,"preserve",{"m",true})!!;f.caller=&source;uint starts=f.stats.opens;service.thread++;checks::check(checks::@fault_is(service.write(source),items::WRONG_THREAD)&&f.stats.opens==starts,"Typed service thread guard precedes lease/native work");service.thread--;f.service=service;
    for(uint point=1;point<=3;point++){reset();install_wide("before");f.fail_allocate=point;checks::check(checks::@fault_is(service.write(source),items::PLATFORM_FAILED)&&!f.stats.opens&&!f.stats.empties&&f.count==1,"Each native allocation failure rolls back staged ownership before EmptyClipboard");}
    for(uint point=1;point<=3;point++){reset();install_wide("before");f.fail_lock=point;checks::check(checks::@fault_is(service.write(source),items::PLATFORM_FAILED)&&!f.stats.opens&&!f.stats.empties&&f.count==1,"Each staged lock failure leaves clipboard unchanged");}
    reset();f.no_window=true;result=service.write(source)!!;checks::check(result.error==items::WriteError.NO_WINDOW&&!result.opened&&!result.emptied&&f.stats.allocations==f.stats.frees,"Stronger active-owned-window write precondition is explicit and cannot empty clipboard");
    reset();f.fail_open=true;result=service.write(source)!!;checks::check(result.error==items::WriteError.OPEN&&!result.emptied&&f.stats.allocations==f.stats.frees,"Open rejection owns no transferred memory");
    reset();install_wide("before");f.fail_empty=true;result=service.write(source)!!;checks::check(result.error==items::WriteError.EMPTY&&result.opened&&!result.emptied&&result.closed&&!result.formats_published&&f.count==1,"Failed EmptyClipboard reports native failure without claiming OS rollback");
    for(uint point=1;point<=3;point++){reset();f.fail_set=point;result=service.write(source)!!;checks::check(result.error==items::WriteError.SET&&result.emptied&&result.closed&&result.formats_published==point-1&&result.has_failed_entry&&f.count==point-1&&f.stats.frees==4-point,"Late native Set failure truthfully preserves published prefix; only untransferred allocations freed");}
    reset();f.fail_close=true;result=service.write(source)!!;checks::check(result.error==items::WriteError.CLOSE&&!result.closed&&result.emptied&&result.formats_published==3,"Close failure remains explicit even after accepted formats; no cleanup-success fabrication");
    reset();f.reenter=true;(void)service.write(source)!!;checks::check(!f.reenter,"Native callback reentry exercised under busy guard");
    reset();items::WeakItem weak=source.downgrade()!!;f.release_caller=true;(void)service.write(source)!!;checks::check(!source.registry&&checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Writer's explicit cloned lease survives caller release and cleans up after native close");
    reset();source=items::encoded_image(&registry,items::ImageFormat.GIF,"GIF89a")!!;f.caller=&source;result=service.write(source)!!;checks::check(result.formats_published==1&&result.compatibility_omitted==1&&!result.entries_skipped,"Encoded GIF passes through exactly; unsupported compatibility conversion is explicit");source.release()!!;
    source=items::encoded_image(&registry,items::ImageFormat.BMP,"BMP opaque")!!;result=service.write(source)!!;checks::check(!result.formats_published&&result.entries_skipped==1&&result.compatibility_omitted==1,"Opaque unsupported BMP conversion is reported rather than fabricated");source.release()!!;
    image::Registry images;images.init()!!;char[8] rgba={255,0,0,255,0,255,128,128};image::Owner pixels=image::rgba(&images,2,1,rgba[..])!!;
    checks::check(codec::verify_abi(),"Real private PNG encoder C/C3 sizes/version/bounds match");source=items::png(&registry,pixels)!!;image::Owner decoded=source.decode_image(0,&images)!!;char[8] actual;(void)decoded.copy_rgba(actual[..])!!;checks::check(actual==rgba&&decoded.size()!!.width==2,"Real scoped WIC PNG encoder preserves straight RGBA pixels through independent existing decode");decoded.release()!!;pixels.release()!!;source.release()!!;
    image_fixtures::Case jpeg=image_fixtures::CASES[image_fixtures::CASES.len-2];source=items::encoded_image(&registry,items::ImageFormat.JPEG,jpeg.encoded)!!;reset();f.caller=&source;result=service.write(source)!!;checks::check(result.formats_published==2&&!result.compatibility_omitted&&lookup(0xc006)&&lookup(0xc005),"Bounded existing JPEG decoder supplies real PNG compatibility alongside original JFIF bytes");source.release()!!;images.close()!!;
    registry.close()!!;io::printn("Native clipboard items passed: exact metadata/hash/NUL/order, mixed encoded image/files/text, malformed/capacity read admission, staged ownership, truthful partial/close facts, reentry/pins and real WIC PNG/JPEG conversion; fake clipboard only");
}
