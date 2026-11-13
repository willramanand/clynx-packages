// Frame-owned pixel copies. Page zero remains the compact inline shared atlas.
// Additional static pages are allocated on admission, bounded, and explicitly
// retired by reset/close. Assignment never clones an Atlas or owns a Page borrow.
module image;
import platform;

struct Run { uint x, y, width, height; ulong atlas, epoch; uint page; }
// Borrowed values: pixels expire at owning Atlas reset/close. Copying a Page
// descriptor does not retain storage. Raw graphics handles stay renderer-private.
struct Page { uint width, height; char[] pixels; }
struct CachedImage @private { ulong identity; Run run; }
struct Atlas
{
    Atlas* anchor;
    ulong identity, epoch;
    uint thread, x, y, shelf;
    char[WIDTH * HEIGHT * CHANNELS] pixels;
    CachedImage[64] cache;
    uint count;
    Page[EXTRA_PAGE_LIMIT] extra;
    uint extra_count;
    sz extra_bytes;
    bool closed;
}
ulong next_atlas_identity = 1;
fn void? atlas_ok(Atlas* atlas) @private
{
    if (!atlas || !atlas.anchor || !atlas.epoch || atlas.closed) return STALE_RUN~;
    if (atlas.anchor != atlas) return ATLAS_MOVED~;
    if (atlas.thread != platform::thread_id()) return WRONG_THREAD~;
}
fn void retire_pages(Atlas* atlas) @private
{
    foreach (&page : atlas.extra[:atlas.extra_count]) { mem::free(page.pixels); *page={}; }
    atlas.extra_count=0; atlas.extra_bytes=0;
}
fn void? Atlas.close(&self)
{
    if (!self.anchor) return;
    if (self.anchor != self) return ATLAS_MOVED~;
    if (self.thread != platform::thread_id()) return WRONG_THREAD~;
    if (self.closed) return;
    retire_pages(self); self.closed=true;
}
fn void? Atlas.reset(&self)
{
    if (self.anchor) { atlas_ok(self)!; }
    else
    {
        if (next_atlas_identity == ulong::max) return IDENTITY_EXHAUSTED~;
        self.anchor = self; self.identity = next_atlas_identity++; self.thread = platform::thread_id();
    }
    if (self.epoch == ulong::max) return IDENTITY_EXHAUSTED~;
    retire_pages(self);
    self.epoch++; self.x = 0; self.y = 0; self.shelf = 0; self.count = 0;
    self.pixels = {};
}
fn Run? Atlas.prepare(&self, Owner owner,uint frame=0)
{
    atlas_ok(self)!;
    Resource* source = resource(owner)!;
    if(frame>source.frames.len)return INVALID_FRAME~;
    ulong identity=source.identity+frame;
    foreach (entry : self.cache[:self.count]) if (entry.identity == identity) return entry.run;
    if (self.count == self.cache.len) return CAPACITY~;
    Size size=frame?source.frames[frame-1].size:source.size;
    char[] pixels=frame?source.frames[frame-1].pixels:source.pixels;
    uint width = size.width;
    uint height = size.height;
    uint x = self.x;
    uint y = self.y;
    uint shelf = self.shelf;
    if (x + width > WIDTH) { x = 0; y += shelf; shelf = 0; }
    bool shared=width<=WIDTH && height<=HEIGHT && y+height<=HEIGHT;
    uint page=0;
    char[] target=self.pixels[..];
    uint stride=WIDTH;
    if (!shared)
    {
        sz bytes=(sz)width*height*CHANNELS;
        if (self.extra_count==EXTRA_PAGE_LIMIT || bytes>EXTRA_PAGE_BYTES-self.extra_bytes) return CAPACITY~;
        // Allocate/copy before publishing page metadata or image-cache entries.
        target=mem::new_array(char,bytes); stride=width; x=0; y=0;
        page=self.extra_count+1;
    }
    for (uint row = 0; row < height; row++)
    {
        sz offset = ((sz)(y + row) * stride + x) * CHANNELS;
        sz start = (sz)row * width * CHANNELS;
        for (uint col = 0; col < width * CHANNELS; col++) target[offset + col] = pixels[start + col];
    }
    Run run = {x, y, width, height, self.identity, self.epoch,page};
    if (shared) { self.x = x + width; self.y = y; self.shelf = height > shelf ? height : shelf; }
    else { self.extra[self.extra_count++]={width,height,target}; self.extra_bytes+=target.len; }
    self.cache[self.count++] = {identity, run};
    return run;
}
fn void? Atlas.validate(&self, Run run)
{
    atlas_ok(self)!;
    if (run.atlas != self.identity || run.epoch != self.epoch || run.page>self.extra_count) return STALE_RUN~;
    foreach (entry : self.cache[:self.count])
    {
        Run actual = entry.run;
        if (actual.page==run.page && actual.x == run.x && actual.y == run.y && actual.width == run.width && actual.height == run.height) return;
    }
    return STALE_RUN~;
}
fn char[]? Atlas.data(&self) { atlas_ok(self)!; return self.pixels[..]; }
fn Page[]? Atlas.pages(&self) { atlas_ok(self)!; return self.extra[:self.extra_count]; }
fn Page? Atlas.page(&self,uint index)
{
    atlas_ok(self)!;
    if (!index) return {WIDTH,HEIGHT,self.pixels[..]};
    if (index>self.extra_count) return STALE_RUN~;
    return self.extra[index-1];
}
