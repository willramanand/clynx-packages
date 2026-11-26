module platform::clipboard::items;
import platform::windows::clipboard::images @public;
alias clipboard_png=module platform::windows::clipboard::images;
fn char[]? encode_png_owned(uint width,uint height,char[] rgba) @private
{
    if(!clipboard_png::verify_abi())return INVALID_ITEM~;
    clipboard_png::Packet packet;int status=clipboard_png::api.encode(1,width,height,rgba.ptr,(uint)rgba.len,&packet);
    if(status==-2)return BUSY~;if(status!=1)return PLATFORM_FAILED~;
    defer if(packet.bytes)clipboard_png::api.free(packet.bytes);
    if(packet.abi!=1||!packet.bytes||!packet.length||packet.length>IMAGE_LIMIT)return INVALID_ITEM~;
    char[] copied=mem::new_array(char,packet.length);foreach(i,&byte:copied)*byte=packet.bytes[i];return copied;
}
