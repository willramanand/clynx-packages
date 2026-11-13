// Immutable decoded straight-alpha sRGB RGBA8 resources. Main-thread ownership
// with explicit leases; ordinary assignment aliases a lease and never retains.
module image;
import ownership, ownership::lease @public, platform, libc;

excuse { INVALID_IMAGE, INVALID_FRAME, CAPACITY, WRONG_THREAD, REGISTRY_CLOSED, REGISTRY_MOVED, ALREADY_INITIALIZED, IDENTITY_EXHAUSTED, STALE_RUN, ATLAS_MOVED, UNSUPPORTED_FORMAT, DECODE_FAILED, CANCELLED }
const WIDTH = 512;
const HEIGHT = 512;
const CHANNELS = 4;
// Static resource bound is independent of the compact shared glyph/image page.
const MAX_DIMENSION = 4096;
const EXTRA_PAGE_LIMIT = 7;
const EXTRA_PAGE_BYTES = 64 * 1024 * 1024;
struct Size { uint width, height; }
// density = source pixels per logical pixel (1 raster, 2 SVG bytes at 2x).
struct Resource @private { char[] pixels; Size size; uint thread; ulong identity; Delay delay; Frame[] frames; uint density; }
fn void Resource.dispose(&self)
{
    if (self.thread != platform::thread_id()) libc::abort();
    foreach(frame:self.frames)mem::free(frame.pixels);
    mem::free(self.frames);
    mem::free(self.pixels); *self = {};
}
alias Leases = lease::Registry{Resource};
alias RawOwner = lease::Owner{Resource};
alias RawWeak = lease::Weak{Resource};
struct Registry { Registry* anchor; Leases leases; uint thread; bool closed; }
struct Owner { Registry* registry; RawOwner token; }
struct Weak { Registry* registry; RawWeak token; }
ulong next_image_identity = 1;

fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return REGISTRY_MOVED~;
    if (registry.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn Resource*? resource(Owner owner) @private
{
    if (!owner.registry) return ownership::STALE_HANDLE~;
    registry_ok(owner.registry)!;
    if (owner.token.registry != &owner.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{Resource}(owner.token);
}
fn void? Registry.init(&self)
{
    if (self.anchor) return ALREADY_INITIALIZED~;
    self.anchor = self; self.thread = platform::thread_id();
}
fn void? Registry.close(&self)
{
    registry_ok(self)!;
    self.leases.close()!;
    self.closed = true;
}
fn Owner? rgba(Registry* registry, uint width, uint height, char[] pixels)
{
    registry_ok(registry)!;
    if (!width || !height || width > MAX_DIMENSION || height > MAX_DIMENSION || pixels.len != (sz)width * height * CHANNELS) return INVALID_IMAGE~;
    if (next_image_identity == ulong::max) return IDENTITY_EXHAUSTED~;
    Resource candidate = {.pixels = mem::new_array(char, pixels.len), .size = {width, height},
        .thread = registry.thread, .identity = next_image_identity,.delay={100,1},.density=1};
    bool published = false;
    defer { if (!published) candidate.dispose(); }
    foreach (i, byte : pixels) candidate.pixels[i] = byte;
    RawOwner token = registry.leases.new(candidate)!;
    next_image_identity++; published = true;
    return {registry, token};
}
fn Size? Owner.size(self,uint frame=0)
{Resource* source=resource(self)!;if(!frame)return source.size;if(frame>source.frames.len)return INVALID_FRAME~;return source.frames[frame-1].size;}
// Zero (constructors predating density) reads as 1.
fn uint? Owner.density(self) { uint density = resource(self)!.density; return density ? density : 1; }
fn sz? Owner.copy_rgba(self, char[] destination,uint frame=0)
{
    Resource* source = resource(self)!;
    if(frame>source.frames.len)return INVALID_FRAME~;
    char[] pixels=frame?source.frames[frame-1].pixels:source.pixels;
    if (destination.len < pixels.len) return CAPACITY~;
    foreach (i, byte : pixels) destination[i] = byte;
    return pixels.len;
}
fn Owner? Owner.clone(self)
{
    (void)resource(self)!;
    return {self.registry, self.token.clone()!};
}
fn Owner Owner.take(&self)
{
    Owner value = *self; *self = {}; return value;
}
fn void? Owner.release(&self)
{
    (void)resource(*self)!;
    self.token.release()!;
    *self = {};
}
fn Weak? Owner.downgrade(self)
{
    (void)resource(self)!;
    return {self.registry, self.token.downgrade()!};
}
fn Owner? Weak.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry, self.token.upgrade()!};
}
