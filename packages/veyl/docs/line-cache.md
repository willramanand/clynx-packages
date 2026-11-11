# Explicit current/previous-frame line cache

`LineCache` is an address-stable main-thread owner over an existing TextSystem.
Initialize it after the service and explicitly close it before closing the parent:

```c3
text::TextSystem system; system.init()!;
defer system.close()!!;
text::LineCache cache; cache.init(&system)!;
defer cache.close()!!;
text::FontId font=system.resolve_font(selector)!;
text::TextLine line=cache.layout_line("Hello",20,font)!;
defer line.release()!!;
```

The cache owns one line lease per entry and returns independent TextLine clones.
Releasing a returned owner keeps the cache entry alive. Closing or retiring cache
entries does not retire independently owned returned lines. TextSystem.close
still rejects any outstanding lines, including cache pins. Parent header storage
must outlive cache operations. An empty cache can close after parent closure;
other cache methods reject a closed parent before touching its freed state.
Copying an initialized cache does not clone/move ownership; anchor checks reject
operations on the copy. Explicit disposal conventions do not establish memory
safety, Arc/shared-thread ownership or compiler-enforced moves.

`layout_line` and `layout_line_runs` match the retained service admission APIs.
Keys include exact source bytes, integer size, canonical full font selectors/run
lengths, empty primary font and C3 line options. Font IDs are checked before hits.
Repeated current-frame hits return clones without appending usage records.
Previous-frame hits transfer the cache's owner into the current map and record
usage. A miss stages original shaping and a caller clone before publishing an
entry. Native or clone failure leaves maps and usage unchanged. A required lazy
font-epoch refresh is separate from that request transaction.

Each frame map holds up to 32 distinct lines; current and previous maps together
can hold 64. The parent TextSystem still has 64 line resources and 256 leases,
shared with uncached lines and other caches. External owners may exhaust those
bounds earlier. Entry/usage/native/lease failures return explicit faults. Current
hits remain available when map or usage capacity is full, subject to a spare
caller lease. No mid-frame eviction is performed.

`finish_frame` retires unused previous entries, transfers the current map/log to
previous and starts an empty current frame. `layout_index` returns a copied value
with cache identity, parent font epoch, frame serial and current usage position.
The usage log holds up to 128 entries. Indices do not own or pin native layouts.

`reuse_layouts(start,end)` accepts a range recorded in the immediately previous
frame. It preflights identity/generation/frame/range and every required move/log
slot before mutation. Entries already promoted remain current; the range is
appended to current usage, including repeated uses. `truncate_layouts(index)`
accepts a current-frame index and truncates only usage records, retaining map
entries. This follows the source's distinction between map contents and usage.

A parent font-cache clear changes its epoch. The next cache operation drops both
frame maps/logs and updates the epoch. Old font IDs and layout indices reject;
external old TextLine owners remain usable through their independent native and
source pins. Closing the cache also drops its pins without a parent refresh.

The previous/current promotion and usage policy follow pinned GPUI. Fixed bounds,
explicit leases, canonical C3 keys, cache/frame-tagged indices and stale-index
faults replace growing maps, Arc ownership and generation-mismatch no-ops. This
increment caches unwrapped lines only. Wrapped cache entries, force-width glyph
adjustment, retained-line painting and Window/TextStyle integration remain.
No measured performance or broad typography/platform qualification is claimed.
See [T126 evidence](validation-t126.md).
