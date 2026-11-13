// Private, versioned codec ABI. No decoder pointers survive this synchronous
// copy into checked C3 image ownership; assignment does not retain frames.
module image::codec @private;
import image @public;
struct Info { uint width,height,frames; }
struct FrameInfo { ulong bytes;uint numerator_ms,denominator; }
extern fn uint abi(uint field) @cname("gpui_c3_image_abi");
extern fn int open(uint version,char* bytes,ulong length,void** output,Info* info) @cname("gpui_c3_image_decode");
extern fn int copy(uint version,void* decoder,uint frame,FrameInfo* info,char* output,ulong capacity) @cname("gpui_c3_image_frame");
extern fn void close(void* decoder) @cname("gpui_c3_image_close");
fn image::Owner? decode(image::Registry* registry,char[] bytes)
{
    image::registry_ok(registry)!;
    FrameInfo probe;
    if(abi(0)!=1 || abi(1)!=Info::size || abi(2)!=FrameInfo::size || abi(3)!=FrameInfo::alignment || abi(4)!=(uptr)&probe.numerator_ms-(uptr)&probe)return image::DECODE_FAILED~;
    if(!bytes.len || bytes.len>image::MAX_ENCODED)return image::INVALID_IMAGE~;
    void* decoder;Info info;
    int code=open(1,bytes.ptr,(ulong)bytes.len,&decoder,&info);defer {if(decoder)close(decoder);}
    if(code==4)return image::CAPACITY~;
    if(code==5)return image::UNSUPPORTED_FORMAT~;
    if(code || !decoder || !info.frames || info.frames>image::FRAME_LIMIT || !info.width || !info.height ||
        info.width>image::MAX_DIMENSION || info.height>image::MAX_DIMENSION)return image::DECODE_FAILED~;
    sz size=(sz)info.width*info.height*image::CHANNELS;
    if(size>image::MAX_FRAME_BYTES/info.frames)return image::CAPACITY~;
    image::Frame[] frames=mem::new_array(image::Frame,info.frames);
    defer {foreach(frame:frames)mem::free(frame.pixels);mem::free(frames);}
    foreach(i,&frame:frames)
    {
        FrameInfo details;
        if(copy(1,decoder,(uint)i,&details,null,0) || details.bytes!=(ulong)size || !details.denominator)return image::DECODE_FAILED~;
        frame.size={info.width,info.height};frame.delay={details.numerator_ms,details.denominator};frame.pixels=mem::new_array(char,size);
        if(copy(1,decoder,(uint)i,&details,frame.pixels.ptr,(ulong)size))return image::DECODE_FAILED~;
    }
    return image::from_frames(registry,frames);
}
