// Frame-owned pixel copies. Cache keys are immutable image identities, not
// borrowed owner tokens; releasing the source cannot invalidate admitted pixels.
module image;
import platform;

struct Run { uint x, y, width, height; ulong atlas, epoch; }
struct CachedImage @private { ulong identity; Run run; }
struct Atlas
{
    Atlas* anchor;
    ulong identity, epoch;
    uint thread, x, y, shelf;
    char[WIDTH * HEIGHT * CHANNELS] pixels;
    CachedImage[64] cache;
    uint count;
}
ulong next_atlas_identity = 1;
fn void? atlas_ok(Atlas* atlas) @private
{
    if (!atlas.anchor || !atlas.epoch) return STALE_RUN~;
    if (atlas.anchor != atlas) return ATLAS_MOVED~;
    if (atlas.thread != platform::thread_id()) return WRONG_THREAD~;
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
    self.epoch++; self.x = 0; self.y = 0; self.shelf = 0; self.count = 0;
    self.pixels = {};
}
fn Run? Atlas.prepare(&self, Owner owner)
{
    atlas_ok(self)!;
    Resource* source = resource(owner)!;
    foreach (entry : self.cache[:self.count]) if (entry.identity == source.identity) return entry.run;
    if (self.count == self.cache.len) return CAPACITY~;
    uint width = source.size.width;
    uint height = source.size.height;
    uint x = self.x;
    uint y = self.y;
    uint shelf = self.shelf;
    if (x + width > WIDTH) { x = 0; y += shelf; shelf = 0; }
    if (y + height > HEIGHT) return CAPACITY~;
    // Every validation/capacity check precedes the first publication write.
    for (uint row = 0; row < height; row++)
    {
        sz target = ((sz)(y + row) * WIDTH + x) * CHANNELS;
        sz start = (sz)row * width * CHANNELS;
        for (uint col = 0; col < width * CHANNELS; col++) self.pixels[target + col] = source.pixels[start + col];
    }
    Run run = {x, y, width, height, self.identity, self.epoch};
    self.cache[self.count++] = {source.identity, run};
    self.x = x + width; self.y = y; self.shelf = height > shelf ? height : shelf;
    return run;
}
fn void? Atlas.validate(&self, Run run)
{
    atlas_ok(self)!;
    if (run.atlas != self.identity || run.epoch != self.epoch) return STALE_RUN~;
    foreach (entry : self.cache[:self.count])
    {
        Run actual = entry.run;
        if (actual.x == run.x && actual.y == run.y && actual.width == run.width && actual.height == run.height) return;
    }
    return STALE_RUN~;
}
fn char[]? Atlas.data(&self) { atlas_ok(self)!; return self.pixels[..]; }
