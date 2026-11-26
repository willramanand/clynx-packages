// Selected ClipboardItem/ClipboardEntry behavior from GPUI platform.rs and
// gpui_windows/clipboard.rs f0d896f2 (Zed Industries, Apache-2.0).
// Bounds, checked C3 owners and explicit native write facts are adaptations.
module platform::clipboard::items;
import image,input,platform;
excuse {UNAVAILABLE,INVALID_ITEM,INVALID_TEXT,CAPACITY,WRONG_THREAD,REGISTRY_CLOSED,REGISTRY_MOVED,ALREADY_INITIALIZED,OUTPUT_OCCUPIED,BUSY,PLATFORM_FAILED,UNSUPPORTED_FORMAT}
const ENTRY_LIMIT=8;
const TEXT_LIMIT=65536;
const IMAGE_LIMIT=4*1024*1024;
const ITEM_LIMIT=8*1024*1024;
const FORMAT_LIMIT=256;
enum EntryKind : uint {TEXT,IMAGE,FILES}
enum ImageFormat : uint {PNG,JPEG,WEBP,GIF,SVG,BMP,TIFF,ICO,PNM}
// Description slices/pointers are borrowed for item() only, then copied. These
// plain values own no allocation, native handle or implicit retain operation.
struct Metadata {String value;bool present;}
struct EncodedImage {ImageFormat format;char[] bytes;}
struct EntryDescription {EntryKind kind;String text;Metadata metadata;EncodedImage image;input::FilePaths* files;}
struct EntryInfo {EntryKind kind;uint text_bytes,metadata_bytes;bool has_metadata;ImageFormat image_format;uint image_bytes,path_count;}
struct CopyResult {uint bytes;bool found;}
enum WriteError : uint {NONE,NO_WINDOW,OPEN,EMPTY,SET,CLOSE}
// Facts about successful native calls, rather than an OS rollback promise.
// A late failure can leave an emptied clipboard or a published format prefix.
struct WriteResult {bool opened,emptied,closed;uint formats_published,entries_skipped,compatibility_omitted;WriteError error;uint failed_entry;bool has_failed_entry;}
alias ReadFn=fn bool?(Registry* registry,Item* output);
alias WriteFn=fn WriteResult?(Item item);
struct ItemService {ReadFn reader;WriteFn writer;uint thread;}
fn bool? ItemService.read(self,Registry* registry,Item* output)
{
    if(!self.reader)return UNAVAILABLE~;if(self.thread!=platform::thread_id())return WRONG_THREAD~;
    registry_ok(registry)!;if(!output)return INVALID_ITEM~;if(output.registry)return OUTPUT_OCCUPIED~;
    return self.reader(registry,output);
}
fn WriteResult? ItemService.write(self,Item value)
{
    if(!self.writer)return UNAVAILABLE~;if(self.thread!=platform::thread_id())return WRONG_THREAD~;
    Item pin=value.clone()!;defer pin.release()!!;return self.writer(pin);
}
