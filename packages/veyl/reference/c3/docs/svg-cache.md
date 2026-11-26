# Named SVG cache

`svg::Cache` connects a checked named Source to parsed documents and immutable
color/alpha raster images. Initialize it once at a stable address on the UI thread.
It explicitly clones the source and owns its cached document/image leases.
The supplied SVG and image registries remain caller-owned and must outlive cache
and returned-handle access. Cache assignment does not retain anything; copied or
moved cache storage rejects. There is no cache clone/take operation.

```c3
svg::Cache cache;
cache.init(source,&vectors,&images)!!;
image::Owner icon=cache.rasterize("icons/play.svg",{24,24},svg::Mode.ALPHA)!!;
// Use icon with picture/sprite; its lease is independent of the cache's lease.
cache.invalidate("icons/play.svg")!!;
cache.close()!!;
icon.release()!!; // image registry/storage must still be alive here
```

Keys contain the canonical source name, exact output width/height and COLOR/ALPHA
mode. Repeated exact requests clone an existing image owner with the same resource
identity, without source loading, parsing or rasterization. Size/mode variants
share the parsed document. Tint and clipping stay in existing image paint APIs,
so different tint colors need no new raster variant.

Default limits retain 16 parsed documents and 32 raster images; each limit may be
1–32. Least-recently-used entries are evicted on successful admission. A document
eviction drops all of its raster variants; a raster eviction may keep the parsed
document for another size. Hits refresh both image and document recency.
Raster sizes share the static image bound of 4096 per dimension. Large cached
rasters use existing lazy atlas pages only when painted; cache close does not
retire copied frame pages. Entry limits do not impose an aggregate raster byte
budget across retained images.
Returned image snapshots remain valid after eviction, invalidate, clear or close,
until their own leases retire. Closing their image registry with live owners still
rejects. A frame that already admitted an image can finish after cache retirement.

`invalidate(name)` drops that document and every cached variant, returning whether
it existed. `clear()` drops all entries. Source changes are observed on the next
request after explicit invalidation; a hit does not call a potentially changed
provider. Cache invalidation does not itself request a window redraw. Generic
asset-task/view dependency integration remains separate.

Cold acquisition stages the source blob, parsed document, raster image and caller
image lease before replacing any valid entry. On failure, staged owners retire and
entries/recency remain unchanged. Provider side effects and attempt statistics
are not rolled back. The shared registries need temporary admission headroom;
when external owners exhaust them, a miss can fail even though the cache has an
eviction candidate. Releasing unneeded owners or explicitly clearing entries
allows retry. No valid entry is discarded to make an unproven allocation succeed.
Missing/invalid/faulted loads are not cached by this synchronous SVG service.

Provider callbacks cannot reenter cache lookup, invalidation, stats or lifecycle
operations. A closed tombstone is visible before final provider disposal. Runtime
address/thread/closed/busy/clock guards remain enabled in unchecked builds.
`close` is idempotent while storage remains alive; the explicit `dispose` helper
calls it for an open cache. No implicit destructor is implied.

`stats()` returns copied hit/load-attempt/parse-attempt/raster-attempt/eviction
counters. Attempts include failures; hit counts advance only after a caller lease
is admitted. Diagnostic counters saturate rather than wrap. These are behavior
counters, not timing, memory, frame-rate or idle-performance measurements.

See [source ownership](asset-sources.md), [static SVG subset](svg-assets.md) and
[T106 evidence](validation-history.md#validation-t106). Automatic DPI/supersampling, SVG text/filters/
embedded rasters, generic asynchronous Asset/CachedLoad, source hot-reload/watch
services, App integration and broader qualification remain open.
