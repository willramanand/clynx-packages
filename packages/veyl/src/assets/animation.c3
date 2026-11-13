// Owned C3 adaptation of pinned GPUI RenderImage frame/delay contracts.
// GPUI f0d896f2c18a543335eb155f729d36b624695591 assets.rs and elements/img.rs,
// Copyright Zed Industries, Apache-2.0; see third_party/gpui/LICENSE-APACHE.txt.
module image;
const FRAME_LIMIT=256;
const MAX_FRAME_BYTES=64*1024*1024;
struct Delay { uint numerator_ms,denominator; }
// Constructor input borrows bytes only until from_frames returns. No borrowed
// frame pixels are exposed from an owned resource; copy_rgba is explicit.
struct Frame { Size size; Delay delay; char[] pixels; }
fn bool Delay.valid(self)=>self.denominator!=0;
fn ulong? Delay.nanoseconds(self)
{if(!self.valid())return INVALID_FRAME~;return (ulong)self.numerator_ms*1_000_000/self.denominator;}
fn uint? Owner.frame_count(self)=>1+(uint)resource(self)!.frames.len;
fn Delay? Owner.delay(self,uint frame=0)
{Resource* value=resource(self)!;if(frame>value.frames.len)return INVALID_FRAME~;return frame?value.frames[frame-1].delay:value.delay;}
fn Owner? from_frames(Registry* registry,Frame[] frames)
{
    registry_ok(registry)!;
    if(!frames.len || frames.len>FRAME_LIMIT)return INVALID_FRAME~;
    sz bytes=0;
    foreach(frame:frames)
    {
        if(!frame.size.width || !frame.size.height || frame.size.width>MAX_DIMENSION || frame.size.height>MAX_DIMENSION ||
            !frame.delay.valid() || frame.pixels.len!=(sz)frame.size.width*frame.size.height*CHANNELS)return INVALID_FRAME~;
        if(frame.pixels.len>MAX_FRAME_BYTES-bytes)return CAPACITY~;bytes+=frame.pixels.len;
    }
    // Reserve one contiguous cache identity per frame without growing every
    // inline Atlas cache entry. The resource owner still has one checked lease.
    if((ulong)frames.len>ulong::max-next_image_identity)return IDENTITY_EXHAUSTED~;
    Resource candidate={.size=frames[0].size,.delay=frames[0].delay,.thread=registry.thread,.identity=next_image_identity,.density=1};
    bool published=false;defer {if(!published)candidate.dispose();}
    if(frames.len>1)candidate.frames=mem::new_array(Frame,frames.len-1);
    foreach(i,frame:frames)
    {
        char[] pixels=mem::new_array(char,frame.pixels.len);
        foreach(j,value:frame.pixels)pixels[j]=value;
        if(!i){candidate.pixels=pixels;}else{candidate.frames[i-1]={frame.size,frame.delay,pixels};}
    }
    RawOwner token=registry.leases.new(candidate)!;next_image_identity+=(ulong)frames.len;published=true;return {registry,token};
}
// Value-only playback state; it does not retain an image owner. Sample during an
// accepted presentation and request the next frame only when Step.active is true.
struct Player { ulong identity,last_ns;uint frame;bool has_last; }
struct PlaybackStep { uint frame,wait_ms;bool changed,active; }
fn PlaybackStep? Player.sample(&self,Owner owner,ulong now_ms,bool reduced=false,bool paused=false)
{
    Resource* source=resource(owner)!;
    if(now_ms>ulong::max/1_000_000)return INVALID_FRAME~;
    ulong now=now_ms*1_000_000;
    Player next=*self;bool changed=next.identity!=source.identity;
    uint count=1+(uint)source.frames.len;
    if(changed){next.identity=source.identity;next.has_last=false;if(next.frame>=count)next.frame=count-1;}
    if(next.frame>=count)return INVALID_FRAME~;
    if(count==1 || reduced || paused){next.has_last=false;*self=next;return {next.frame,uint::max,changed,false};}
    if(next.has_last && now<next.last_ns)return INVALID_FRAME~;
    if(!next.has_last){next.last_ns=now;next.has_last=true;}
    else
    {
        ulong duration=owner.delay(next.frame)!.nanoseconds()!;if(!duration)duration=1_000_000;
        if(now-next.last_ns>=duration){next.frame=(next.frame+1)%count;next.last_ns+=duration;changed=true;}
    }
    ulong duration=owner.delay(next.frame)!.nanoseconds()!;if(!duration)duration=1_000_000;
    ulong elapsed=now-next.last_ns;
    ulong remaining=elapsed>=duration?1_000_000:duration-elapsed;
    uint wait=(uint)((remaining+999_999)/1_000_000);
    *self=next;return {next.frame,wait,changed,true};
}
