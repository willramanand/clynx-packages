module clipboard_item_checks;
import platform::clipboard::items @public,ownership,input,platform,image,std::io,libc;
alias items=module platform::clipboard::items;
fn void check(bool yes,String message){if(!yes){io::eprintfn("CLIPBOARD ITEM FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void run() @noinline
{
    items::hash_checks();
    items::Registry registry;registry.init()!!;items::Item value=items::text(&registry,"é😀\0Z",{"{}",true})!!;char[64] copied;
    check(value.count()!!==1&&value.copy_text(0,copied[..])!!==8&&(String)copied[:8]=="é😀\0Z","Copied UTF8 text preserves NUL before native serialization");
    check(value.metadata(copied[..])!!.found&&(String)copied[:2]=="{}","Single string metadata copied explicitly");
    items::WeakItem weak=value.downgrade()!!;items::Item clone=value.clone()!!;value.release()!!;value=weak.upgrade()!!;clone.release()!!;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Registry cannot retire a live item owner");value.release()!!;check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Weak item rejects final release");
    items::EntryDescription[3] entries={{.kind=items::EntryKind.TEXT,.text="one",.metadata={"a",true}},{.kind=items::EntryKind.IMAGE,.image={items::ImageFormat.SVG,"<svg/>"}},{.kind=items::EntryKind.TEXT,.text="two"}};
    value=items::item(&registry,entries[..])!!;check(value.text(copied[..])!!.bytes==6&&(String)copied[:6]=="onetwo"&&!value.metadata(copied[..])!!.found,"Text concatenates source order while metadata requires exactly1text entry");
    foreach(&byte:copied)*byte='x';check(@fault_is(value.text(copied[:5]),items::CAPACITY)&&copied[0]=='x',"Text output admission is atomic");
    check(value.entry(1)!!.image_format==items::ImageFormat.SVG&&value.copy_image_bytes(1,copied[..])!!==6&&(String)copied[:6]=="<svg/>","Opaque encoded payload retains original format/bytes");
    image::Registry pixels;pixels.init()!!;check(@fault_is(value.decode_image(1,&pixels),items::UNSUPPORTED_FORMAT),"Opaque SVG is not silently decoded as renderer bitmap");
    {items::EntryDescription[2] tagged={{.kind=items::EntryKind.IMAGE,.image={items::ImageFormat.PNG,"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"4\" height=\"4\"/>"}},{.kind=items::EntryKind.IMAGE,.image={items::ImageFormat.JPEG,"qoif\x00\x00\x00\x01\x00\x00\x00\x01\x04\x00\xFE\x01\x02\x03\x00\x00\x00\x00\x00\x00\x00\x01"}}};
    items::Item mistagged=items::item(&registry,tagged[..])!!;check(@fault_is(mistagged.decode_image(0,&pixels),items::UNSUPPORTED_FORMAT)&&@fault_is(mistagged.decode_image(1,&pixels),items::UNSUPPORTED_FORMAT),"Declared PNG/JPEG must match magic: SVG/QOI payloads never reach another parser");mistagged.release()!!;}pixels.close()!!;value.release()!!;
    input::FilePaths* paths=mem::new(input::FilePaths);defer mem::free(paths);paths.append("C:/one")!!;paths.append("D:/two")!!;
    entries[0]={.kind=items::EntryKind.TEXT,.text="",.metadata={"",true}};entries[1]={.kind=items::EntryKind.FILES,.files=paths};value=items::item(&registry,entries[:2])!!;*paths={};
    check(value.text(copied[..])!!.bytes==12&&(String)copied[:12]=="C:/oneD:/two","Empty aggregate text falls back to path displays without separators");value.copy_files(1,paths)!!;check(paths.valid()&&paths.count==2&&paths.used==12,"File paths are independent copied payload");value.release()!!;
    value=items::text(&registry,"",{"",true})!!;check(value.metadata(copied[..])!!.found&&!value.text(copied[..])!!.found,"Present empty metadata differs from absent; empty concatenation returns no text");items::Item taken=value.take();check(!value.registry&&taken.entry(0)!!.has_metadata,"take explicitly clears source owner");taken.release()!!;
    items::ItemService service;service.thread++;check(@fault_is(service.write({}),items::UNAVAILABLE),"Unavailable service is explicit before platform work");
    uint thread=registry.thread;registry.thread++;check(@fault_is(items::text(&registry,"bad"),items::WRONG_THREAD),"Registry thread guard remains checked");registry.thread=thread;
    registry.close()!!;registry.dispose();bounds();io::printn("Clipboard item core passed: immutable copied mixed entries/text metadata/opaque images/files, atomic copies, exact source text fallback, exact payload bounds and explicit owner/weak/take/thread lifetime");
}
fn void bounds() @noinline
{
    items::Registry registry;registry.init()!!;char[] text=mem::new_array(char,items::TEXT_LIMIT+1);defer mem::free(text);foreach(&byte:text)*byte='a';
    items::Item value=items::text(&registry,(String)text[:items::TEXT_LIMIT],{(String)text[:items::TEXT_LIMIT],true})!!;
    check(value.entry(0)!!.text_bytes==items::TEXT_LIMIT&&value.entry(0)!!.metadata_bytes==items::TEXT_LIMIT,"Exact64KiB text and metadata bounds are independently retained");
    check(@fault_is(items::text(&registry,(String)text),items::CAPACITY),"Text one byte beyond bound rejected");value.release()!!;
    char[] image=mem::new_array(char,items::IMAGE_LIMIT);defer mem::free(image);image[0]=137;items::EntryDescription[9] entries;
    entries[0]=entries[1]={.kind=items::EntryKind.IMAGE,.image={items::ImageFormat.PNG,image}};value=items::item(&registry,entries[:2])!!;
    check(value.entry(0)!!.image_bytes==items::IMAGE_LIMIT&&value.entry(1)!!.image_bytes==items::IMAGE_LIMIT,"Two full4MiB encoded entries reach exact8MiB aggregate payload");
    entries[2]={.kind=items::EntryKind.TEXT,.text="x"};check(@fault_is(items::item(&registry,entries[:3]),items::CAPACITY),"One extra aggregate byte rejected before owner publication");value.release()!!;
    foreach(&entry:entries)*entry={.kind=items::EntryKind.TEXT};value=items::item(&registry,entries[:8])!!;check(value.count()!!==8&&@fault_is(items::item(&registry,entries[..]),items::CAPACITY),"Exact8entry description supported and ninth rejected");value.release()!!;
    input::FilePaths* paths=mem::new(input::FilePaths);defer mem::free(paths);for(uint i=0;i<32;i++)paths.append((String)text[:2048])!!;value=items::files(&registry,paths)!!;*paths={};value.copy_files(0,paths)!!;check(paths.valid()&&paths.count==32&&paths.used==65536,"Exact32paths and64KiB aggregate copied without truncation");value.release()!!;
    value=items::text(&registry,"lease")!!;items::Item aliased=value;items::Item clone=value.clone()!!;value.release()!!;check(@fault_is(aliased.count(),ownership::STALE_HANDLE)&&clone.count()!!==1,"Assignment aliases a lease; only explicit clone retains independent authority");value=clone.take();
    items::Item[255] clones;foreach(&owner:clones)*owner=value.clone()!!;
    for(uint i=0;i<80;i++)check(@fault_is(items::text(&registry,"rejected"),ownership::CAPACITY),"Late lease admission rolls back private payload Blob on every failure");
    foreach(&owner:clones)owner.release()!!;items::Item restored=items::text(&registry,"after")!!;restored.release()!!;value.release()!!;registry.close()!!;
}

module platform::clipboard::items;
import clipboard_item_checks;
fn void hash_checks()
{
    ulong[17] expected={0x6b42fbfaa766ab0bUL,0x1508de3433703bc0UL,0x7f37b333e40617dbUL,0x2b54399a56b951bcUL,0x35cebe56c888fb1aUL,0x836aaf73daa87071UL,0x06f7e19b4212b42eUL,0x49484b0f257b3431UL,0x89c94eaded14f9b7UL,0x3cb384c50f9c805cUL,0x5830921afcfe29ccUL,0x8301333436daf117UL,0x5ad208fcad9dfee3UL,0x71980e7cbb84a997UL,0xe0299d1236b9de7eUL,0x26f22bb45173f06eUL,0x9f9b6556d2669d76UL};
    String[4] short_cases={"","a","é😀\0Z","GPUI clipboard metadata"};foreach(i,value:short_cases)clipboard_item_checks::check(text_hash(value)==expected[i],"Exact independently pinned Rust SeaHasher str Hash vector");
    uint[13] lengths={7,8,15,16,23,24,31,32,33,63,64,65,65536};char[] bytes=mem::new_array(char,65536);defer mem::free(bytes);foreach(i,&byte:bytes)*byte=(char)('a'+i%26);
    foreach(i,length:lengths)clipboard_item_checks::check(text_hash((String)bytes[:length])==expected[i+4],"SeaHasher block/tail/framing boundaries match independent Rust oracle");
}
