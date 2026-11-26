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

Each unwrapped or wrapped frame map holds up to 32 distinct entries; each kind
has independent current/previous maps. The parent TextSystem still has 64 line resources and 256 leases,
shared with uncached lines and other caches. External owners may exhaust those
bounds earlier. Entry/usage/native/lease failures return explicit faults. Current
hits remain available when map or usage capacity is full, subject to a spare
caller lease. No mid-frame eviction is performed.

`finish_frame` retires unused previous entries, transfers the current map/log to
previous and starts an empty current frame. `layout_index` returns a copied value
with cache identity, parent font epoch, frame serial and current unwrapped/wrapped usage positions.
Each kind has a usage log of up to 128 entries. Indices do not own or pin native layouts.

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
faults replace growing maps, Arc ownership and generation-mismatch no-ops. Both unwrapped and wrapped entries are now cached. Force-width glyph adjustment,
retained-line painting, full row geometry and Window/TextStyle integration remain.
No measured performance or broad typography/platform qualification is claimed.
See [T126 evidence](validation-history.md#validation-t126).

## Wrapped entries and cross-layer transactions

`layout_wrapped_line(text,size,FontId,wrap={},options={})` and
`layout_wrapped_line_runs(text,size,FontIdRun[],wrap={},options={},empty_font={})`
return independent WrappedLine owners. Canonical wrap keys include enabled/absent
width, width value and max_lines, in addition to original source/font/line options.
Different clamp requests therefore keep separate row plans over a shared original.
The pinned source CacheKey omits max_lines; including it is a deliberate C3 policy.

A current wrapped hit clones its wrapper without usage append. A previous wrapped
hit moves only its wrapper pin and records wrapped usage. It does not automatically
promote the unwrapped map entry. A wrapped miss prepares the base cache operation,
original-cluster plan, wrapper owner and caller clone before publishing either
layer. If any step fails, a prepared previous base remains previous and a newly
shaped staged base closes. Both maps/logs remain unchanged, apart from required
font-epoch invalidation. Width/clamp variants reuse a current original layout.

LineLayoutIndex now records `position` and `wrapped_position`. Reuse and truncation
preflight both ranges and both capacity budgets before changing either map/log.
Repeated reuse appends both usage ranges as in source; current hits append neither.
Finish and epoch refresh release wrapped pins before unwrapped pins. External
wrapped owners preserve their independent original shaping when cache pins retire.
Per-kind map/log limits also share the parent's 64 original-line and 64 wrapper
resource limits, with 256 leases per registry. Capacity can fail earlier when
independent callers or other caches retain resources.

See [T128 evidence](validation-history.md#validation-t128). This adds no row painting or force-width
mutation of original shaped glyphs, and makes no measured-performance claim.

[Retained atlas painting](retained-text-paint.md) now accepts independently returned
line/wrapper owners directly. Cache reuse can feed full/crop/wrapped monochrome
paint without reopening the native layout or recomputing its row plan.

Retained layout methods accept [fractional font sizes](fractional-text.md), with
exact float identity in both current and previous frame keys. Wrapped metadata
returns the same float size; adjacent representable sizes remain separate keys.
